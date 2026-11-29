// Behavioural models of the 74HCT parts and the SRAM used by rampac74_board.v.
//
// Delays are conservative estimates for 74HCT at 4.5 V over temperature, NOT copied from a
// datasheet: check the chosen vendor's maximum figures before relying on the margins.
// Each model takes its delays as parameters so the bench can run slower or faster corners.
`timescale 1ns/1ps
`default_nettype none

// 74HCT138: 3-to-8 decoder, outputs active low
module m74hct138 #(parameter real TPD = 35) (
    input wire a, b, c, g1, g2a_n, g2b_n, output wire [7:0] y_n);
    wire [7:0] v = (g1 && !g2a_n && !g2b_n) ? ~(8'b1 << {c, b, a}) : 8'hFF;
    assign #(TPD) y_n = v;
endmodule

// 74HCT688: 8-bit identity comparator, /P=Q low when P == Q and /G low
module m74hct688 #(parameter real TPD = 35) (
    input wire [7:0] p, q, input wire g_n, output wire eq_n);
    assign #(TPD) eq_n = !((p == q) && !g_n);
endmodule

// 74HCT173: 4-bit D register, clocked on CP rising when /IE1 and /IE2 are low,
// asynchronous master reset (MR high), 3-state outputs enabled when M and N are low
module m74hct173 #(parameter real TPD = 35) (
    input wire [3:0] d, input wire cp, ie1_n, ie2_n, mr, m, n, output wire [3:0] q);
    reg [3:0] r = 4'bxxxx;
    // MR is level-sensitive: the register stays clear while MR is high
    always @(posedge cp or posedge mr)
        if (mr) r <= 4'b0000;
        else if (!ie1_n && !ie2_n) r <= d;
    always @(mr) if (mr === 1'b1) r <= 4'b0000;
    assign #(TPD) q = (!m && !n) ? r : 4'bzzzz;
endmodule

// 74HCT157: quad 2-to-1 multiplexer, Y = S ? B : A, outputs low when /G high
module m74hct157 #(parameter real TPD = 30) (
    input wire s, g_n, input wire [3:0] a, b, output wire [3:0] y);
    assign #(TPD) y = g_n ? 4'b0000 : (s ? b : a);
endmodule

// 74HCT245: octal bus transceiver, DIR high = A -> B, DIR low = B -> A, /G high = off
module m74hct245 #(parameter real TPD = 25, parameter real TEN = 35) (
    input wire dir, g_n, inout wire [7:0] a, b);
    wire en_d, dir_d;
    assign #(TEN) en_d = !g_n;
    assign #(TPD) dir_d = dir;
    wire [7:0] a_in = a, b_in = b;
    assign #(TPD) b = (en_d &&  dir_d) ? a_in : 8'hzz;
    assign #(TPD) a = (en_d && !dir_d) ? b_in : 8'hzz;
endmodule

// 74HCT20: dual 4-input NAND
module m74hct20 #(parameter real TPD = 25) (
    input wire a1, b1, c1, d1, a2, b2, c2, d2, output wire y1, y2);
    assign #(TPD) y1 = !(a1 && b1 && c1 && d1);
    assign #(TPD) y2 = !(a2 && b2 && c2 && d2);
endmodule

// 74HCT32: quad 2-input OR
module m74hct32 #(parameter real TPD = 25) (
    input wire [3:0] a, b, output wire [3:0] y);
    assign #(TPD) y = a | b;
endmodule

// 74HCT08: quad 2-input AND
module m74hct08 #(parameter real TPD = 25) (
    input wire [3:0] a, b, output wire [3:0] y);
    assign #(TPD) y = a & b;
endmodule

// AS6C4008-55: 512K x 8 asynchronous SRAM.
// Read: data valid only once the address has been stable for tAA, /CE low for tACE and
// /OE low for tOE; before that the outputs are X (so timing errors show up as bad data).
// Write: data latched at the end of the write (/WE or /CE rising); it must have been
// stable for tDW, otherwise X is stored and wr_errors counts it.
module as6c4008 #(parameter real TAA = 55, TACE = 55, TOE = 30, TDW = 25) (
    input wire [18:0] a, input wire ce_n, oe_n, we_n, inout wire [7:0] dq);
    reg [7:0] mem [0:524287];
    realtime t_a = 0, t_ce = 0, t_oe = 0, t_d = 0;
    integer wr_errors = 0;
    always @(a)          t_a  = $realtime;
    always @(negedge ce_n) t_ce = $realtime;
    always @(negedge oe_n) t_oe = $realtime;
    always @(dq)         t_d  = $realtime;
    wire reading = !ce_n && !oe_n && we_n;
    reg [7:0] q = 8'hzz;
    always #1 begin
        if (!reading) q = 8'hzz;
        else if ($realtime - t_a >= TAA && $realtime - t_ce >= TACE && $realtime - t_oe >= TOE)
            q = mem[a];
        else q = 8'hxx;
    end
    assign dq = q;
    wire wr_active = !ce_n && !we_n;
    always @(negedge wr_active) begin
        if ($realtime - t_d >= TDW && ^dq !== 1'bx) mem[a] = dq;
        else begin mem[a] = 8'hxx; wr_errors = wr_errors + 1; end
    end
endmodule

`default_nettype wire
