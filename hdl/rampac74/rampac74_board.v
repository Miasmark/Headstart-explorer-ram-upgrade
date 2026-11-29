// HeadStart Explorer RAM Pac clone, 74HCT + SRAM version (compatible functions only, no EMS).
// Chip-level netlist: every instance is one package; pin names follow the datasheets.
// Design notes: docs/rampac74-design.md.
//
//   80000-9FFFF  conventional (SRAM 00000-1FFFF)
//   DC000-DFFFF  RAM Pac window, bank from port 208h bits 2-0, enabled by bit 7
//                (SRAM 20000-3FFFF, 8 x 16K banks)
//
// All inputs come straight from the 5 V edge connector. The SRAM's upper half (A18) is
// unused. Negative-control defines (bench run.sh): MUT_688_NOAEN, MUT_157_ALIAS, MUT_CONV_Y5.
`timescale 1ns/1ps
`default_nettype none

module rampac74_board (
    input  wire [19:0] A,
    input  wire        AEN, MEMR_n, MEMW_n, IOW_n, RESET,
    inout  wire [7:0]  D
);
    wire [7:0] y138;      // U1 outputs
    wire x_n, x2_unused;  // U2
    wire pb_n, g245_n, a21, g688;   // U3
    wire ce_n, idle, and3_unused, and4_unused;   // U4
    wire sel208_n;        // U6
    wire [3:0] q173;      // U7: {EN, B2, B1, B0}
    wire [3:0] y157;      // U8: {SA17, SA16, SA15, SA14}
    wire [7:0] SD;        // SRAM data (B side of U5)

    // U1 74HCT138: A19-A17 -> /Y4 = 80000-9FFFF, /Y6 = C0000-DFFFF
    m74hct138 U1 (.a(A[17]), .b(A[18]), .c(A[19]), .g1(1'b1), .g2a_n(1'b0), .g2b_n(1'b0), .y_n(y138));
`ifdef MUT_CONV_Y5
    wire conv_n = y138[5];      // negative control: A0000-BFFFF instead
`else
    wire conv_n = y138[4];
`endif
    wire c0df_n = y138[6];

    // U2 74HCT20: /X = NAND(A16, A15, A14, EN) -> low inside DC000-DFFFF of C0000-DFFFF when enabled
    m74hct20 U2 (.a1(A[16]), .b1(A[15]), .c1(A[14]), .d1(q173[3]), .y1(x_n),
                 .a2(1'b1), .b2(1'b1), .c2(1'b1), .d2(1'b1), .y2(x2_unused));

    // U3 74HCT32: /PB = /Y6 | /X ; /G245 = /CE | idle ; A2|A1 ; (A2|A1)|A0 -> /G of U6
    m74hct32 U3 (.a({a21,   ce_n,   c0df_n, A[2]}),
                 .b({A[0],  idle,   x_n,    A[1]}),
                 .y({g688,  g245_n, pb_n,   a21}));

    // U4 74HCT08: /CE = /CONV & /PB (active-low OR) ; idle = /MEMR & /MEMW
    m74hct08 U4 (.a({1'b0, 1'b0, MEMR_n, conv_n}),
                 .b({1'b0, 1'b0, MEMW_n, pb_n}),
                 .y({and4_unused, and3_unused, idle, ce_n}));

    // U5 74HCT245: A = edge-connector D, B = SRAM data; DIR = /MEMR (low = SRAM -> bus)
    m74hct245 U5 (.dir(MEMR_n), .g_n(g245_n), .a(D), .b(SD));

    // U6 74HCT688: P = {A9..A3, AEN} == 1000001,0 -> 208h-20Fh with AEN low; /G = A2|A1|A0
`ifdef MUT_688_NOAEN
    m74hct688 U6 (.p({A[9], A[8], A[7], A[6], A[5], A[4], A[3], 1'b0}), .q(8'b1000_0010),
                  .g_n(g688), .eq_n(sel208_n));   // negative control: AEN ignored
`else
    m74hct688 U6 (.p({A[9], A[8], A[7], A[6], A[5], A[4], A[3], AEN}), .q(8'b1000_0010),
                  .g_n(g688), .eq_n(sel208_n));
`endif

    // U7 74HCT173: bank register; D = {D7, D2, D1, D0}, clocked by the rising edge of /IOW
    // while port 208h is selected; cleared by RESET DRV; outputs always on
    m74hct173 U7 (.d({D[7], D[2], D[1], D[0]}), .cp(IOW_n), .ie1_n(sel208_n), .ie2_n(1'b0),
                  .mr(RESET), .m(1'b0), .n(1'b0), .q(q173));

    // U8 74HCT157: S = /PB. Window (S low): A inputs = {1, B2, B1, B0};
    // otherwise (S high): B inputs = {0, A16, A15, A14}. Y = SRAM A17..A14.
`ifdef MUT_157_ALIAS
    m74hct157 U8 (.s(pb_n), .g_n(1'b0), .a({1'b1, q173[2], q173[0], q173[0]}),   // negative control: B1 shorted to B0
                  .b({1'b0, A[16], A[15], A[14]}), .y(y157));
`else
    m74hct157 U8 (.s(pb_n), .g_n(1'b0), .a({1'b1, q173[2], q173[1], q173[0]}),
                  .b({1'b0, A[16], A[15], A[14]}), .y(y157));
`endif

    // U9 AS6C4008-55: A0-A13 from the bus, A14-A17 from U8, A18 tied low
    as6c4008 U9 (.a({1'b0, y157, A[13:0]}), .ce_n(ce_n), .oe_n(MEMR_n), .we_n(MEMW_n), .dq(SD));
endmodule

`default_nettype wire
