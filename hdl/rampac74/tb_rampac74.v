// Bench for rampac74_board (74HCT + SRAM, compatible functions only).
// 8088-style bus master on the edge connector, bus-contention monitor, read-timing margin.
//
//   T1 reset state        DC000 does not answer after reset; 80000 does
//   T2 GUI detection      OUT 208h,80h; save/1234h/read back/restore at DC00:0000
//   T3 print-buffer banks 8 banks x 16K at DC000 are separate; conventional untouched
//   T4 conventional       80000-9FFFF read/write
//   T6 DMA                memory cycles with AEN high reach the SRAM
//   T7 I/O decode         all 1024 ports x AEN: only 208h with AEN low loads the register
//   T8 no response        outside 80000-9FFFF and DC000-DFFFF nothing answers (incl. C0000,
//                         E0000 ROMDOS window, F8000 BIOS, A0000 video)
//   T9 fast bus           T2 and T3 again at 10 MHz
// Every read checks that the data is neither X nor floating; the smallest margin between
// the data settling on the connector and the CPU sampling it is reported per bus speed.
// Last line: "RESULT PASS" or "RESULT FAIL n".
`timescale 1ns/1ps
`default_nettype none

module tb_rampac74;
    reg  [19:0] A = 0;
    reg         AEN = 0, MEMR_n = 1, MEMW_n = 1, IOW_n = 1, RESET = 0;
    reg  [7:0]  dm = 0;
    reg         dm_en = 0;
    wire [7:0]  D;
    assign D = dm_en ? dm : 8'hzz;
    pullup pu[7:0] (D);

`ifdef SLOW_SRAM
    defparam dut.U9.TAA = 250; defparam dut.U9.TACE = 250;   // negative control (timing)
`endif
    rampac74_board dut (.A(A), .AEN(AEN), .MEMR_n(MEMR_n), .MEMW_n(MEMW_n), .IOW_n(IOW_n),
                        .RESET(RESET), .D(D));

    // ---------------------------------------------------------------- monitors
    integer errors = 0, contention = 0, buf_on = 0, ce_on = 0;
    always @* if (dut.U5.en_d && !dut.U5.dir_d && dm_en) begin
        contention = contention + 1;
        if (contention < 5) $display("  CONTENTION at %0t", $time);
    end
    always @(negedge dut.g245_n) buf_on = buf_on + 1;
    always @(negedge dut.ce_n)   ce_on  = ce_on + 1;
    realtime t_dchg = 0;
    always @(D) t_dchg = $realtime;
    real min_margin = 1e9;

    // ---------------------------------------------------------------- bus master
    real T = 209.5;
    task mem_read(input [19:0] addr, input aen_v, output [7:0] q);
        realtime t0;
        begin
            A = addr; AEN = aen_v; #(T);
            MEMR_n = 0; t0 = $realtime; #(2*T);
            q = D;
            if ($realtime - t_dchg < min_margin && ($realtime - t_dchg) < 2*T) min_margin = $realtime - t_dchg;
            #(T/2); MEMR_n = 1; #(T/2);
            AEN = 0;
        end
    endtask
    task mem_write(input [19:0] addr, input aen_v, input [7:0] v);
        begin
            A = addr; AEN = aen_v; #(T);
            dm = v; dm_en = 1; MEMW_n = 0; #(2*T);
            #(T/2); MEMW_n = 1; #(T/4); dm_en = 0; #(T/4);
            AEN = 0;
        end
    endtask
    task io_write(input [9:0] port, input aen_v, input [7:0] v);
        begin
            A = {10'h000, port}; AEN = aen_v; #(T);
            dm = v; dm_en = 1; IOW_n = 0; #(3*T);
            #(T/2); IOW_n = 1; #(T/4); dm_en = 0; #(T/4);
            AEN = 0;
        end
    endtask

    // ---------------------------------------------------------------- helpers
    reg [7:0] q;
    integer i, b, fb;
    task expect8(input [7:0] got, input [7:0] want, input [255:0] what);
        if (got !== want) begin
            errors = errors + 1;
            if (errors < 40) $display("  FAIL %0s: got %02h want %02h", what, got, want);
        end
    endtask
    task test_start; fb = errors; endtask
    task test_end(input [63:0] name); $display("%0s %0s", name, (errors == fb) ? "PASS" : "FAIL"); endtask
    task no_answer(input [19:0] addr, input [255:0] what);
        integer b0, c0;
        begin
            b0 = buf_on; c0 = ce_on; mem_read(addr, 0, q);
            if (buf_on != b0 || ce_on != c0) begin
                errors = errors + 1;
                if (errors < 40) $display("  FAIL %0s: answered at %05h", what, addr);
            end
        end
    endtask
    task answers(input [19:0] addr, input [255:0] what);
        integer c0;
        begin
            c0 = ce_on; mem_read(addr, 0, q);
            if (ce_on == c0) begin
                errors = errors + 1;
                if (errors < 40) $display("  FAIL %0s: no answer at %05h", what, addr);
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
                mem_write(20'hDC000, 0, 8'hA0 + b); mem_write(20'hDFFFF, 0, 8'hB0 + b);
            end
            for (b = 0; b < 8; b = b + 1) begin
                io_write(10'h208, 0, 8'h80 | b);
                mem_read(20'hDC000, 0, q); expect8(q, 8'hA0 + b, "T3 bank start");
                mem_read(20'hDFFFF, 0, q); expect8(q, 8'hB0 + b, "T3 bank end");
            end
        end
    endtask

    initial begin
        for (i = 0; i < 524288; i = i + 1) dut.U9.mem[i] = $random;
        #20; RESET = 1;          // RESET DRV rises after power-on; the register is random until then
        #300; RESET = 0; #500;

        test_start;
        no_answer(20'hDC000, "T1 DC000 after reset");
        answers(20'h80000, "T1 conventional after reset");
        test_end("T1");

        test_start; t2_detect; test_end("T2");

        test_start;
        mem_write(20'h80000, 0, 8'h11); mem_write(20'h9FFFF, 0, 8'h22);
        t3_banks;
        mem_read(20'h80000, 0, q); expect8(q, 8'h11, "T3 conventional untouched (80000)");
        mem_read(20'h9FFFF, 0, q); expect8(q, 8'h22, "T3 conventional untouched (9FFFF)");
        test_end("T3");

        test_start;
        for (i = 0; i < 32; i = i + 1) mem_write(20'h80000 + i*20'h1000 + i, 0, 8'h40 ^ i);
        for (i = 0; i < 32; i = i + 1) begin
            mem_read(20'h80000 + i*20'h1000 + i, 0, q); expect8(q, 8'h40 ^ i, "T4 conventional");
        end
        io_write(10'h208, 0, 8'h80);
        mem_read(20'hDC000, 0, q); expect8(q, 8'hA0, "T4 bank 0 untouched");
        test_end("T4");

        test_start;
        mem_write(20'h85555, 1, 8'h5A);
        mem_read(20'h85555, 0, q); expect8(q, 8'h5A, "T6 DMA write seen by CPU");
        mem_write(20'h86666, 0, 8'hA5);
        mem_read(20'h86666, 1, q); expect8(q, 8'hA5, "T6 DMA read");
        test_end("T6");

        test_start;
        io_write(10'h208, 0, 8'h80);
        begin : t7
            reg [3:0] r0; integer p, ae; reg [7:0] v;
            for (ae = 0; ae < 2; ae = ae + 1)
            for (p = 0; p < 1024; p = p + 1) begin
                r0 = dut.q173;
                v = (p[7:0] ^ 8'h5A ^ (ae ? 8'h07 : 8'h00)) | 8'h80;   // differs with AEN so a wrong load shows
                io_write(p[9:0], ae[0], v);
                if (ae == 0 && p == 10'h208) expect8({4'b0, dut.q173}, {4'b0, v[7], v[2:0]}, "T7 208h written");
                else expect8({4'b0, dut.q173}, {4'b0, r0}, "T7 register unchanged");
            end
        end
        test_end("T7");

        test_start;
        io_write(10'h208, 0, 8'h80);
        for (i = 0; i < 512; i = i + 1) begin : t8
            reg [19:0] ad;
            ad = i * 20'h800 + 20'h7FF;
            if (!((ad >= 20'h80000 && ad <= 20'h9FFFF) || (ad >= 20'hDC000 && ad <= 20'hDFFFF)))
                no_answer(ad, "T8 outside windows");
        end
        no_answer(20'h7FFFF, "T8 7FFFF"); no_answer(20'hA0000, "T8 A0000");
        no_answer(20'hC0000, "T8 C0000"); no_answer(20'hDBFFF, "T8 DBFFF");
        no_answer(20'hE0000, "T8 E0000 (ROMDOS)"); no_answer(20'hF8000, "T8 F8000 (BIOS)");
        test_end("T8");

        $display("min read margin at 4.77 MHz: %0.1f ns", min_margin);
        min_margin = 1e9; T = 100.0;
        test_start; t2_detect; t3_banks; test_end("T9");
        $display("min read margin at 10 MHz: %0.1f ns", min_margin);

        if (contention) begin $display("CONTENTION events: %0d", contention); errors = errors + 1; end
        if (dut.U9.wr_errors) begin $display("SRAM write-timing errors: %0d", dut.U9.wr_errors); errors = errors + 1; end
        if (errors == 0) $display("RESULT PASS"); else $display("RESULT FAIL %0d", errors);
        $finish;
    end
endmodule

`default_nettype wire
