`timescale 1ns/1ps
`default_nettype none

module zq_add14(input wire [13:0] a, b, output wire [13:0] y);
    wire [14:0] s = {1'b0, a} + {1'b0, b};
    wire [14:0] r = (s >= 15'd12289) ? (s - 15'd12289) : s;
    assign y = r[13:0];
endmodule

module zq_sub14(input wire [13:0] a, b, output wire [13:0] y);
    assign y = (a >= b) ? (a - b) : (a + 14'd12289 - b);
endmodule

// Exact Barrett reduction mod 12289 for any 28-bit unsigned input x < 2^28
module zq_barrett28(input wire [27:0] x, output wire [13:0] y);
    wire [42:0] prod = x * 15'd21843;      // floor(2^28 / 12289) = 21843
    wire [14:0] qhat = prod[42:28];
    wire [27:0] qm   = qhat * 14'd12289;
    wire [14:0] r0   = x[14:0] - qm[14:0]; // Guaranteed in [0, 2*12289 - 1]
    wire [14:0] r1   = (r0 >= 15'd12289) ? (r0 - 15'd12289) : r0;
    assign y = r1[13:0];
endmodule

module zq_mul14(input wire [13:0] a, b, output wire [13:0] y);
    wire [27:0] p = a * b;
    zq_barrett28 u_red(.x(p), .y(y));
endmodule

module zq_dom_mul(
    input  wire        clk,
    input  wire        rst,
    input  wire        en,
    input  wire [13:0] a0, a1,
    input  wire [13:0] b0, b1,
    input  wire [13:0] z,
    output wire [13:0] c0, c1
);
    wire [13:0] p00, p01, p10, p11;
    wire [13:0] neg_z, p01_z, p10_z;

    zq_mul14 u_m00(.a(a0), .b(b0), .y(p00));
    zq_mul14 u_m01(.a(a0), .b(b1), .y(p01));
    zq_mul14 u_m10(.a(a1), .b(b0), .y(p10));
    zq_mul14 u_m11(.a(a1), .b(b1), .y(p11));

    assign neg_z = (z == 14'd0) ? 14'd0 : (14'd12289 - z);
    zq_add14 u_blind01(.a(p01), .b(z),     .y(p01_z));
    zq_add14 u_blind10(.a(p10), .b(neg_z), .y(p10_z));

    (* DONT_TOUCH = "TRUE" *) reg [13:0] r_p00, r_p01_z, r_p10_z, r_p11;
    always @(posedge clk) begin
        if (rst) begin
            r_p00 <= 14'd0; r_p01_z <= 14'd0; r_p10_z <= 14'd0; r_p11 <= 14'd0;
        end else if (en) begin
            r_p00 <= p00; r_p01_z <= p01_z; r_p10_z <= p10_z; r_p11 <= p11;
        end
    end

    zq_add14 u_comp0(.a(r_p00), .b(r_p01_z), .y(c0));
    zq_add14 u_comp1(.a(r_p11), .b(r_p10_z), .y(c1));
endmodule

module zq_mask_prng #(parameter [31:0] SEED = 32'h1357_9BDF)(
    input  wire        clk,
    input  wire        rst,
    output wire [13:0] mask_q
);
    reg  [31:0] s;
    wire [31:0] x1 = s  ^ (s  << 13);
    wire [31:0] x2 = x1 ^ (x1 >> 17);
    wire [31:0] x3 = x2 ^ (x2 << 5);
    zq_barrett28 u_red(.x(s[27:0]), .y(mask_q));

    always @(posedge clk) begin
        if (rst) s <= SEED;
        else     s <= (x3 == 32'd0) ? SEED : x3;
    end
endmodule
`default_nettype wire
