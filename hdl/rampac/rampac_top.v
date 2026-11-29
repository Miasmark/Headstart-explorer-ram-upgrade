// HeadStart Explorer RAM Pac clone: glue logic for LCMXO2-2000HC-4TG100C.
//
// Design: docs/sram-ems-design.md. All bus signals reach this chip through 74LVC244
// buffers (5 V -> 3.3 V); the data bus passes a 74LVC245 whose A side is the card
// (SRAM + this chip) and B side the edge connector. This chip never drives D0-D7:
// every register is write-only, as on the original pack and the Lo-tech EMS board.
//
// Memory map (2 MB SRAM = 128 pages of 16K, P[6:0]):
//   80000-9FFFF  conventional          pages 0-7     (fixed)
//   DC000-DFFFF  RAM Pac window        pages 8-15    (bank = port 208h bits 2-0, bit 7 = enable)
//   EMS frame    4 x 16K at FRAME<<16  pages 16-127  (EMS register value V -> page V+16, V < 112)
//
// Memory decode is combinational and ignores AEN (DMA cycles must reach the SRAM).
// I/O writes are taken synchronously: /IOW, A9-A0, AEN and D are sampled on the
// internal oscillator and a register is written when the synchronised /IOW rises.
`default_nettype none

module rampac_top #(
    parameter [3:0] FRAME   = 4'hC,      // EMS frame segment C000 (C0000-CFFFF); E0000-FFFFF is the
                                         // Explorer's banked ROM window (ROMDOS), so E000 is not free.
                                         // Final value after the owner's upper-memory survey.
    parameter [9:0] EMSBASE = 10'h260,   // EMS page registers at 260h-263h
    parameter [9:0] PBPORT  = 10'h208,   // original RAM Pac bank register
    parameter [6:0] EMS_PAGES = 7'd112   // EMS pages available (2 MB build)
) (
`ifdef SIM
    input  wire        clk,              // internal oscillator in hardware
`endif
    // bus inputs (through 74LVC244)
    input  wire [19:0] a,
    input  wire        aen,
    input  wire        memr_n,
    input  wire        memw_n,
    input  wire        iow_n,
    input  wire        resetdrv,         // ISA RESET DRV, active high
    // data, card side of the 74LVC245 (input only for this chip)
    input  wire [7:0]  d,
    // SRAM (CY62167EV30 in x8 mode); A0-A13 come straight from the buffered bus
    output wire [6:0]  sa,               // SRAM A14-A20 = physical page
    output wire        sram_ce_n,
    output wire        sram_oe_n,
    output wire        sram_we_n,
    // 74LVC245 control (A = card side, B = bus side; DIR high = A -> B)
    output wire        buf_oe_n,         // pulled up on the board: off until configured
    output wire        buf_dir
);

`ifndef SIM
    // MachXO2 internal oscillator, about 53 MHz.
    wire clk;
    OSCH #(.NOM_FREQ("53.20")) u_osc (.STDBY(1'b0), .OSC(clk), .SEDSTDBY());
`endif

    // ---------------------------------------------------------------- registers
    reg [7:0] r208;                      // bit 7 = window enable, bits 2-0 = bank
    reg [6:0] ems0, ems1, ems2, ems3;    // EMS page registers, 7Fh = unmapped

    // ---------------------------------------------------------------- memory decode
`ifdef MUT_CONV_WIDE
    wire conv = a[19] & ~a[18];                                   // negative control (80000-BFFFF)
`else
    wire conv = a[19] & ~a[18] & ~a[17];                         // 80000-9FFFF
`endif
`ifdef MUT_PB_NOEN
    wire pb   = (a[19:14] == 6'b110111);                          // negative control
`else
    wire pb   = (a[19:14] == 6'b110111) & r208[7];                // DC000-DFFFF
`endif
    wire ef   = (a[19:16] == FRAME);                              // EMS frame
    reg  [6:0] v;
    always @* begin
        case (a[15:14])
            2'd0: v = ems0;
            2'd1: v = ems1;
            2'd2: v = ems2;
            default: v = ems3;
        endcase
    end
    wire ems_ok = ef & (v < EMS_PAGES);

    wire [6:0] page = conv ? {4'b0000, a[16:14]}
                    : pb   ? {4'b0001, r208[2:0]}
                    :        (v + 7'd16);

    wire mem_rd = ~memr_n;
    wire mem_wr = ~memw_n;
`ifdef MUT_AEN_MEM
    wire hit    = (conv | pb | ems_ok) & ~aen;                    // negative control
`else
    wire hit    = conv | pb | ems_ok;
`endif
    wire mem_sel = hit & (mem_rd | mem_wr);

    assign sa        = page;
    assign sram_ce_n = ~mem_sel;
    assign sram_oe_n = memr_n;
    assign sram_we_n = memw_n;

    // ---------------------------------------------------------------- I/O decode
    // Combinational select, used only to open the data buffer (bus -> card) so the
    // register sees D during the write. The register itself is written from the
    // synchronised samples below.
    wire io_pb   = (a[9:0] == PBPORT);
    wire io_ems  = (a[9:2] == EMSBASE[9:2]);
    wire io_sel  = ~aen & ~iow_n & (io_pb | io_ems);

    assign buf_oe_n = ~(mem_sel | io_sel);
    assign buf_dir  = mem_rd & hit;      // card -> bus only for our memory reads

    // ---------------------------------------------------------------- I/O write capture
    // /IOW goes through a three-stage shift register; address, AEN and data go
    // through three matching stages, so stage k of each was sampled on the same clock.
    // A rising edge is seen when stage 2 is high and stage 3 low; the stage-3 samples
    // of address, AEN and data were then taken while /IOW was still low (stable on
    // the 8088 bus). Stage 1 absorbs metastability.
    reg [2:0]  iow_s;
    reg [9:0]  a_s1, a_s2, a_s3;
    reg        aen_s1, aen_s2, aen_s3;
    reg [7:0]  d_s1, d_s2, d_s3;
    always @(posedge clk) begin
        iow_s  <= {iow_s[1:0], iow_n};
        a_s1   <= a[9:0];  a_s2   <= a_s1;   a_s3   <= a_s2;
        aen_s1 <= aen;     aen_s2 <= aen_s1; aen_s3 <= aen_s2;
        d_s1   <= d;       d_s2   <= d_s1;   d_s3   <= d_s2;
    end
    wire iow_rise = iow_s[1] & ~iow_s[2];
    wire wr_pb    = iow_rise & ~aen_s3 & (a_s3 == PBPORT);
    wire wr_ems   = iow_rise & ~aen_s3 & (a_s3[9:2] == EMSBASE[9:2]);

    always @(posedge clk or posedge resetdrv) begin
        if (resetdrv) begin
            r208 <= 8'h00;
            ems0 <= 7'h7F; ems1 <= 7'h7F; ems2 <= 7'h7F; ems3 <= 7'h7F;
        end else begin
            if (wr_pb) r208 <= d_s3;
            if (wr_ems) begin
                case (a_s3[1:0])
                    2'd0: ems0 <= d_s3[6:0];
                    2'd1: ems1 <= d_s3[6:0];
                    2'd2: ems2 <= d_s3[6:0];
                    default: ems3 <= d_s3[6:0];
                endcase
            end
        end
    end
endmodule

`default_nettype wire
