// Bench for rampac_top: an 8088-style bus master, the 74LVC244/245 buffers, a 2 MB
// async SRAM, and a monitor that flags bus contention. Run with run.sh.
//
// Tests (each prints PASS/FAIL; the last line is "RESULT PASS" or "RESULT FAIL n"):
//   T1 reset state        DC000 and the EMS frame do not answer after reset
//   T2 GUI detection      OUT 208h,80h; save/1234h/read back/restore at DC00:0000 (TOOLKIT.CMD)
//   T3 print-buffer banks 8 banks x 16K at DC000 are separate (PBUFFER.SYS)
//   T4 conventional       80000-9FFFF read/write, separate from the banks
//   T5 EMS                page registers 260h-263h, frame at FB (default C0000), unmapped and out-of-range pages
//   T6 DMA                memory cycles with AEN high still reach the SRAM
//   T7 I/O decode         all 1024 ports x AEN: only 208h and 260h-263h with AEN low write a register
//   T8 no response        reads outside the windows (incl. the ROMDOS window E0000-FFFFF) never answer
//   T9 fast bus           T2, T3 and T5 again with a 10 MHz bus clock
// Negative controls (must FAIL): -DMUT_AEN_MEM (T6), -DMUT_PB_NOEN (T1),
// -DMUT_CONV_WIDE (T8: conventional decode without A17 also answers at A0000-BFFFF),
// -DTB_FRAME=4'hE (T8: an EMS frame at E000 collides with the Explorer's ROMDOS window).
`timescale 1ns/1ps
`default_nettype none

module tb_rampac;
`ifndef TB_FRAME
`define TB_FRAME 4'hC
`endif
    localparam [3:0]  FRAME = `TB_FRAME;               // EMS frame segment (A19-A16)
    localparam [19:0] FB    = {FRAME, 16'h0000};       // frame base address
    // ---------------------------------------------------------------- bus (5 V side)
    reg  [19:0] A = 0;
    reg         AEN = 0, MEMR_n = 1, MEMW_n = 1, IOW_n = 1, RESET = 1;
    reg  [7:0]  dmaster = 8'h00;
    reg         dmaster_en = 0;
    wire [7:0]  DB;                                  // edge-connector data bus
    assign DB = dmaster_en ? dmaster : 8'hzz;
    pullup pu[7:0] (DB);

    // ---------------------------------------------------------------- 74LVC244 x4 (tpd ~4 ns)
    wire [19:0] a_c;  wire aen_c, memr_c, memw_c, iow_c, rst_c;
    assign #4 a_c = A;
    assign #4 aen_c = AEN;  assign #4 memr_c = MEMR_n;  assign #4 memw_c = MEMW_n;
    assign #4 iow_c = IOW_n; assign #4 rst_c = RESET;

    // ---------------------------------------------------------------- FPGA
    reg clk = 0;
    always #9.398 clk = ~clk;                        // 53.2 MHz OSCH
    wire [7:0] DC;                                   // card side of the '245
    wire [6:0] sa; wire ce_n, oe_n, we_n, boe_n, bdir;
    rampac_top #(.FRAME(FRAME)) dut (.clk(clk), .a(a_c), .aen(aen_c), .memr_n(memr_c), .memw_n(memw_c),
                    .iow_n(iow_c), .resetdrv(rst_c), .d(DC), .sa(sa), .sram_ce_n(ce_n),
                    .sram_oe_n(oe_n), .sram_we_n(we_n), .buf_oe_n(boe_n), .buf_dir(bdir));

    // ---------------------------------------------------------------- 74LVC245 (tpd ~5 ns)
    wire boe_d, bdir_d;
    assign #5 boe_d = boe_n;  assign #5 bdir_d = bdir;
    wire [7:0] DB_buf = DB;  wire [7:0] DC_buf = DC;
    assign #5 DB = (!boe_d &&  bdir_d) ? DC_buf : 8'hzz;  // card -> bus
    assign #5 DC = (!boe_d && !bdir_d) ? DB_buf : 8'hzz;  // bus -> card

    // ---------------------------------------------------------------- SRAM 2M x 8 (tAA 45 ns)
    reg  [7:0] mem [0:2097151];
    wire [20:0] sram_a = {sa, a_c[13:0]};
    wire sram_rd = !ce_n && !oe_n && we_n;
    wire [7:0] sram_q = mem[sram_a];
    wire [7:0] sram_q_d;  wire sram_rd_d;
    assign #45 sram_q_d = sram_q;
    assign #10 sram_rd_d = sram_rd;
    assign DC = (sram_rd && sram_rd_d) ? sram_q_d : 8'hzz;
    reg we_act = 0;
    always @* we_act = !ce_n && !we_n;
    always @(negedge we_act) mem[sram_a] = DC;        // DC still holds the write data

    // ---------------------------------------------------------------- monitor
    integer errors = 0, contention = 0;
    always @* begin
        if (!boe_d && bdir_d && dmaster_en) begin
            contention = contention + 1;
            if (contention < 5) $display("  CONTENTION at %0t: card and master both drive D", $time);
        end
    end
    // count buffer / SRAM activity for the no-response checks
    integer buf_on = 0, ce_on = 0;
    always @(negedge boe_n) buf_on = buf_on + 1;
    always @(negedge ce_n)  ce_on  = ce_on + 1;

    // ---------------------------------------------------------------- bus master
    real T = 209.5;                                   // bus clock period (4.77 MHz)
    task mem_read(input [19:0] addr, input aen_v, output [7:0] q);
        begin
            A = addr; AEN = aen_v; #(T);              // T1: address
            MEMR_n = 0; #(2*T);                       // T2, T3 (no wait states)
            q = DB;                                   // sampled at the start of T4
            #(T/2); MEMR_n = 1; #(T/2);
            AEN = 0;
        end
    endtask
    task mem_write(input [19:0] addr, input aen_v, input [7:0] v);
        begin
            A = addr; AEN = aen_v; #(T);
            dmaster = v; dmaster_en = 1; MEMW_n = 0; #(2*T);
            #(T/2); MEMW_n = 1; #(T/4); dmaster_en = 0; #(T/4);
            AEN = 0;
        end
    endtask
    task io_write(input [9:0] port, input aen_v, input [7:0] v);
        begin
            A = {10'h000, port}; AEN = aen_v; #(T);
            dmaster = v; dmaster_en = 1; IOW_n = 0; #(3*T);   // I/O cycles have one wait state
            #(T/2); IOW_n = 1; #(T/4); dmaster_en = 0; #(T/4);
            AEN = 0;
        end
    endtask

    // ---------------------------------------------------------------- helpers
    reg [7:0] q;
    integer i, b, fails_before;
    task expect8(input [7:0] got, input [7:0] want, input [255:0] what);
        if (got !== want) begin
            errors = errors + 1;
            if (errors < 40) $display("  FAIL %0s: got %02h want %02h", what, got, want);
        end
    endtask
    task test_start; fails_before = errors; endtask
    task test_end(input [63:0] name);
        $display("%0s %0s", name, (errors == fails_before) ? "PASS" : "FAIL");
    endtask
    task no_answer(input [19:0] addr, input [255:0] what);
        integer b0, c0;
        begin
            b0 = buf_on; c0 = ce_on;
            mem_read(addr, 0, q);
            if (buf_on != b0 || ce_on != c0) begin
                errors = errors + 1;
                if (errors < 40) $display("  FAIL %0s: card answered at %05h", what, addr);
            end
        end
    endtask
    task answers(input [19:0] addr, input [255:0] what);
        integer c0;
        begin
            c0 = ce_on;
            mem_read(addr, 0, q);
            if (ce_on == c0) begin
                errors = errors + 1;
                if (errors < 40) $display("  FAIL %0s: card did not answer at %05h", what, addr);
            end
        end
    endtask

    task t2_detect;
        reg [7:0] s0, s1;
        begin
            io_write(10'h208, 0, 8'h80);
            mem_read(20'hDC000, 0, s0); mem_read(20'hDC001, 0, s1);
            mem_write(20'hDC000, 0, 8'h34); mem_write(20'hDC001, 0, 8'h12);
            mem_read(20'hDC000, 0, q); expect8(q, 8'h34, "T2 low byte");
            mem_read(20'hDC001, 0, q); expect8(q, 8'h12, "T2 high byte");
            mem_write(20'hDC000, 0, s0); mem_write(20'hDC001, 0, s1);
            mem_read(20'hDC000, 0, q); expect8(q, s0, "T2 restore");
        end
    endtask
    task t3_banks;
        begin
            for (b = 0; b < 8; b = b + 1) begin
                io_write(10'h208, 0, 8'h80 | b);
                mem_write(20'hDC000, 0, 8'hA0 + b);
                mem_write(20'hDFFFF, 0, 8'hB0 + b);
            end
            for (b = 0; b < 8; b = b + 1) begin
                io_write(10'h208, 0, 8'h80 | b);
                mem_read(20'hDC000, 0, q); expect8(q, 8'hA0 + b, "T3 bank start");
                mem_read(20'hDFFFF, 0, q); expect8(q, 8'hB0 + b, "T3 bank end");
            end
        end
    endtask
    task t5_ems;
        begin
            io_write(10'h260, 0, 8'd0);  io_write(10'h261, 0, 8'd1);
            io_write(10'h262, 0, 8'd2);  io_write(10'h263, 0, 8'd111);
            for (b = 0; b < 4; b = b + 1) begin
                mem_write(FB + b*20'h4000, 0, 8'hC0 + b);
                mem_write(FB + 20'h3FFF + b*20'h4000, 0, 8'hD0 + b);
            end
            for (b = 0; b < 4; b = b + 1) begin
                mem_read(FB + b*20'h4000, 0, q); expect8(q, 8'hC0 + b, "T5 frame page start");
                mem_read(FB + 20'h3FFF + b*20'h4000, 0, q); expect8(q, 8'hD0 + b, "T5 frame page end");
            end
            io_write(10'h260, 0, 8'd1);                    // page 0 now shows EMS page 1
            mem_read(FB, 0, q); expect8(q, 8'hC1, "T5 remap");
            io_write(10'h260, 0, 8'd112);                  // beyond the pool
            no_answer(FB, "T5 page 112");
            io_write(10'h260, 0, 8'h7F);                   // unmapped
            no_answer(FB + 20'h2000, "T5 unmapped");
            answers(FB + 20'h4000, "T5 page 1 still mapped");
        end
    endtask

    initial begin
        for (i = 0; i < 2097152; i = i + 1) mem[i] = $random;
        #200; RESET = 0; #500;

        // T1
        test_start;
        no_answer(20'hDC000, "T1 DC000 after reset");
        no_answer(FB, "T1 EMS frame after reset");
        answers(20'h80000, "T1 conventional after reset");
        test_end("T1");

        // T2
        test_start; t2_detect; test_end("T2");

        // T3 (conventional tags first, to show the banks do not touch them)
        test_start;
        mem_write(20'h80000, 0, 8'h11); mem_write(20'h9FFFF, 0, 8'h22);
        t3_banks;
        mem_read(20'h80000, 0, q); expect8(q, 8'h11, "T3 conventional untouched (80000)");
        mem_read(20'h9FFFF, 0, q); expect8(q, 8'h22, "T3 conventional untouched (9FFFF)");
        test_end("T3");

        // T4
        test_start;
        for (i = 0; i < 32; i = i + 1) mem_write(20'h80000 + i*20'h1000 + i, 0, 8'h40 ^ i);
        for (i = 0; i < 32; i = i + 1) begin
            mem_read(20'h80000 + i*20'h1000 + i, 0, q); expect8(q, 8'h40 ^ i, "T4 conventional");
        end
        io_write(10'h208, 0, 8'h80);
        mem_read(20'hDC000, 0, q); expect8(q, 8'hA0, "T4 bank 0 untouched");
        test_end("T4");

        // T5 (then check conventional and banks survived)
        test_start; t5_ems;
        mem_read(20'h80000, 0, q); expect8(q, 8'h40, "T5 conventional untouched");
        io_write(10'h208, 0, 8'h87);
        mem_read(20'hDFFFF, 0, q); expect8(q, 8'hB7, "T5 bank 7 untouched");
        test_end("T5");

        // T6
        test_start;
        mem_write(20'h85555, 1, 8'h5A);                     // DMA write (AEN high)
        mem_read(20'h85555, 0, q); expect8(q, 8'h5A, "T6 DMA write seen by CPU");
        mem_write(20'h86666, 0, 8'hA5);
        mem_read(20'h86666, 1, q); expect8(q, 8'hA5, "T6 DMA read");
        test_end("T6");

        // T7: every port, AEN low and high; registers must change only for ours
        test_start;
        io_write(10'h208, 0, 8'h80);
        io_write(10'h260, 0, 8'd3); io_write(10'h261, 0, 8'd4);
        io_write(10'h262, 0, 8'd5); io_write(10'h263, 0, 8'd6);
        begin : t7
            reg [7:0] r208_0; reg [6:0] e0, e1, e2, e3; integer p, ae; reg [7:0] v;
            for (ae = 0; ae < 2; ae = ae + 1)
            for (p = 0; p < 1024; p = p + 1) begin
                r208_0 = dut.r208; e0 = dut.ems0; e1 = dut.ems1; e2 = dut.ems2; e3 = dut.ems3;
                v = (p[7:0] ^ 8'h5A) | 8'h80;
                io_write(p[9:0], ae[0], v);
                if (ae == 0 && p == 10'h208) expect8(dut.r208, v, "T7 208h written");
                else expect8(dut.r208, r208_0, "T7 208h unchanged");
                if (ae == 0 && p == 10'h260) expect8({1'b0, dut.ems0}, {1'b0, v[6:0]}, "T7 260h written");
                else expect8({1'b0, dut.ems0}, {1'b0, e0}, "T7 260h unchanged");
                if (ae == 0 && p == 10'h261) expect8({1'b0, dut.ems1}, {1'b0, v[6:0]}, "T7 261h written");
                else expect8({1'b0, dut.ems1}, {1'b0, e1}, "T7 261h unchanged");
                if (ae == 0 && p == 10'h262) expect8({1'b0, dut.ems2}, {1'b0, v[6:0]}, "T7 262h written");
                else expect8({1'b0, dut.ems2}, {1'b0, e2}, "T7 262h unchanged");
                if (ae == 0 && p == 10'h263) expect8({1'b0, dut.ems3}, {1'b0, v[6:0]}, "T7 263h written");
                else expect8({1'b0, dut.ems3}, {1'b0, e3}, "T7 263h unchanged");
            end
        end
        test_end("T7");

        // T8: every 2K outside the windows, with the window and all EMS pages enabled
        test_start;
        io_write(10'h208, 0, 8'h80);
        io_write(10'h260, 0, 8'd0); io_write(10'h261, 0, 8'd1);
        io_write(10'h262, 0, 8'd2); io_write(10'h263, 0, 8'd3);
        for (i = 0; i < 512; i = i + 1) begin : t8
            reg [19:0] ad;
            ad = i * 20'h800 + 20'h7FF;                     // last byte of each 2K block
            if (!((ad >= 20'h80000 && ad <= 20'h9FFFF) || (ad >= 20'hDC000 && ad <= 20'hDFFFF) ||
                  (ad >= FB && ad <= FB + 20'hFFFF)))
                no_answer(ad, "T8 outside windows");
        end
        no_answer(20'h7FFFF, "T8 7FFFF"); no_answer(20'hA0000, "T8 A0000");
        no_answer(20'hDBFFF, "T8 DBFFF"); no_answer(20'hF0000, "T8 F0000");
        no_answer(20'hE0000, "T8 E0000 (ROMDOS window)"); no_answer(20'hF8000, "T8 F8000 (BIOS)");
        test_end("T8");

        // T9: 10 MHz bus
        T = 100.0;
        test_start; t2_detect; t3_banks; t5_ems; test_end("T9");

        if (contention != 0) begin
            $display("CONTENTION events: %0d", contention); errors = errors + 1;
        end
        if (errors == 0) $display("RESULT PASS");
        else $display("RESULT FAIL %0d", errors);
        $finish;
    end
endmodule

`default_nettype wire
