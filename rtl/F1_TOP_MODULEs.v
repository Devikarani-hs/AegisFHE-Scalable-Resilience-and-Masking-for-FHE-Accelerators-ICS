`timescale 1ns/1ps
`default_nettype none
// =============================================================================
// F1-INSPIRED FPGA PROTOTYPE (Verilog-2001, NOT the full MICRO'21 F1 ASIC)
// Target device: XCKU5P-FFVB676-2-E (KCU116); Vivado top f1_kcu116_demo.
//
// PHYSICAL / LOGICAL SPECIFICATIONS:
//  - Single synchronous clock domain; no generated clocks; active-high reset.
//  - 1 command sequencer, 32-bit instruction bus, one outstanding instruction.
//  - 2 *LOGICAL* host-stream memory channels: 32 bits each, ready/valid.
//    These are NOT HBM2 PHYs, DDR4 controllers, AXI4, nor 512 GB/s ports.
//  - 16 scratchpad banks x 16 coefficients x 32 bits = 8192 bits (1 KiB).
//    One read and one write request per system cycle, synchronous read.
//  - 1 compute engine: 1 modular adder, 1 modular multiplier,
//    1 sequential radix-2 16-point negacyclic NTT/INTT, 1 automorphism.
//  - 32-bit bus coefficients, canonical values 0..12288; prime q=12289.
//    Internal multiplications use 14-bit operands, 28-bit product, mod q.
//  - Polynomial degree N=16; supported automorphism k is odd 1..31.
//  - NO cryptographic key switching, rescaling, encryption/decryption,
//    noise management, RNS basis conversion, full FHE applications, or HBM2.
//  - Operates on polynomial *primitives* only. NOT encrypted ciphertexts.
//
// INSTRUCTION [31:28] opcode, [27:24] dst bank, [23:20] src0 bank,
//             [19:16] src1 bank, [15:11] automorphism k, [10:0] reserved.
//   1 LOAD_CH0  (dst <- 16 words from channel 0)
//   2 LOAD_CH1  (dst <- 16 words from channel 1)
//   3 STORE_CH0 (src0 -> 16 words to channel 0)
//   4 STORE_CH1 (src0 -> 16 words to channel 1)
//   5 MOD_ADD   (dst[i] = src0[i]+src1[i] mod q)
//   6 MOD_MUL   (dst[i] = src0[i]*src1[i] mod q)
//   7 FWD_NTT   (dst = negacyclic forward NTT(src0))
//   8 INV_NTT   (dst = negacyclic inverse NTT(src0))
//   9 AUTO      (dst = sigma_k(src0))
// Only issue the next command after done (except cmd_ready may return high
// in that same cycle). src/dst overlap works for ADD/MUL only if it does not
// clobber yet-unread source elements; identical-position in-place is safe.
// All vector operations require inputs canonical modulo q. No input checks.
//
// Timing: LOAD = 16 accepted beats; STORE = 16 request/output handshakes;
// ADD/MUL = about 4 clocks per coefficient; NTT = 16 input transfers +
// 4 x 8 butterfly cycles + 16 output transfers (+ scratchpad overhead).
// Not 128 elements/clock; achievable FPGA frequency is *not* asserted.
// =============================================================================
// PER-MODULE INTERCONNECT AND IMPLEMENTED DIMENSIONS (ALL AT clk):
//  01 f1_mod_add:            1 x (32+32 -> 32), combinational, modulo 12289.
//  02 f1_mod_sub:            1 x (32+32 -> 32), combinational, modulo 12289.
//  03 f1_mod_mul:            1 x (32+32 -> 32), combinational, 14x14 core.
//  04 f1_scratchpad_bank:    16 x 16 words x 32b; 4b word address;
//                             one sync read + one sync write per bank.
//  05 f1_scratchpad_16x16:  1 x 16-bank array, 8b internal address;
//                             read and write data ports 32b each.
//  06 f1_dma_mux:           1 x 2-channel stream selector, each 32b;
//                             each channel uses valid/ready, no real PHY.
//  07 f1_operand_register:  1 x 32b operand latch (source-A for add/mul).
//  08 f1_automorphism16:    1 x 16 coefficients x 32b scratch registers;
//                             input/output 32b, 16 load + 16 drain beats.
//  09 f1_negacyclic_ntt16:  1 x 16 coefficients x 32b work registers;
//                             16 load + 32 butterfly + 16 drain beats.
//  10 f1_result_mux:        1 x 4-to-1 mux, 32b per input and output;
//                             scaled stand-in for F1 crossbar NoC.
//  11 f1_static_controller: 1 sequencer; orchestrates scratchpad reads,
//                             streams into NTT/auto, 32b FU output to SP.
//  12 f1_kintex_top:        1 top-level integration, 32b host commands,
//                             two 32b input/output stream pairs.
//
// DATA PATH (32-bit except command and addresses):
// logical memory streams -> f1_dma_mux -> 16-bank scratchpad
// -> operand register / NTT / automorphism / modular ADD or MUL
// -> f1_result_mux -> 16-bank scratchpad -> f1_dma_mux -> output streams.
// Controller issues fixed-cycle scratchpad accesses; streams honor ready.
// The DSP/BRAM utilization and fmax require a Vivado post-route report.
// =============================================================================

module f1_mod_add(input wire [31:0] a, b, output wire [31:0] y);
    wire [32:0] s = {1'b0,a} + {1'b0,b};
    assign y = (s >= 33'd12289) ? (s - 33'd12289) : s[31:0];
endmodule

module f1_mod_sub(input wire [31:0] a, b, output wire [31:0] y);
    assign y = (a >= b) ? (a - b) : (a + 32'd12289 - b);
endmodule

// Constant-prime reduction is synthesizable; check its mapped path in Vivado.
module f1_mod_mul(input wire [31:0] a, b, output wire [31:0] y);
    wire [27:0] p = a[13:0] * b[13:0];
    wire [27:0] r = p % 28'd12289;
    assign y = {4'b0000,r};
endmodule

// Each small bank has one synchronous read and one synchronous write port.
module f1_scratchpad_bank(
    input wire clk,
    input wire rd_en, input wire [3:0] rd_addr, output reg [31:0] rd_data,
    input wire wr_en, input wire [3:0] wr_addr, input wire [31:0] wr_data
);
    reg [31:0] mem [0:15];
    always @(posedge clk) begin
        if (rd_en) rd_data <= mem[rd_addr];
        if (wr_en) mem[wr_addr] <= wr_data;
    end
endmodule

// 16 independently instantiated banks. Access selection is a simple 16:1 mux.
// Data appears after the rising edge that accepts rd_en (synchronous read).
module f1_scratchpad_16x16(
    input wire clk,
    input wire rd_en, input wire [7:0] rd_addr, output wire [31:0] rd_data,
    input wire wr_en, input wire [7:0] wr_addr, input wire [31:0] wr_data
);
    wire [31:0] rdata [0:15];
    reg [3:0] selected_rd_bank;
    genvar g;
    generate for (g=0; g<16; g=g+1) begin: BANK
        (* DONT_TOUCH = "TRUE" *) f1_scratchpad_bank u_bank (
            .clk(clk),
            .rd_en(rd_en && rd_addr[7:4] == g),
            .rd_addr(rd_addr[3:0]), .rd_data(rdata[g]),
            .wr_en(wr_en && wr_addr[7:4] == g),
            .wr_addr(wr_addr[3:0]), .wr_data(wr_data)
        );
    end endgenerate
    always @(posedge clk)
        if (rd_en) selected_rd_bank <= rd_addr[7:4];
    assign rd_data = rdata[selected_rd_bank];
endmodule

// 2-channel logical DMA stream selector, no physical memory controller.
module f1_dma_mux(
    input wire load_active, store_active, select_ch1,
    input wire ch0_in_valid, output wire ch0_in_ready, input wire [31:0] ch0_in_data,
    input wire ch1_in_valid, output wire ch1_in_ready, input wire [31:0] ch1_in_data,
    output wire ch0_out_valid, input wire ch0_out_ready, output wire [31:0] ch0_out_data,
    output wire ch1_out_valid, input wire ch1_out_ready, output wire [31:0] ch1_out_data,
    output wire dma_in_valid, input wire dma_in_ready, output wire [31:0] dma_in_data,
    input wire dma_out_valid, output wire dma_out_ready, input wire [31:0] dma_out_data
);
    assign dma_in_valid = load_active && (select_ch1 ? ch1_in_valid : ch0_in_valid);
    assign dma_in_data  = select_ch1 ? ch1_in_data : ch0_in_data;
    assign ch0_in_ready = load_active && !select_ch1 && dma_in_ready;
    assign ch1_in_ready = load_active &&  select_ch1 && dma_in_ready;
    assign ch0_out_valid = store_active && !select_ch1 && dma_out_valid;
    assign ch1_out_valid = store_active &&  select_ch1 && dma_out_valid;
    assign dma_out_ready = store_active && (select_ch1 ? ch1_out_ready : ch0_out_ready);
    assign ch0_out_data = dma_out_data;
    assign ch1_out_data = dma_out_data;
endmodule

// One-word operand register: intentionally smaller than F1's 512 KB RF.
module f1_operand_register(
    input wire clk, input wire load, input wire [31:0] d, output reg [31:0] q
);
    always @(posedge clk) if (load) q <= d;
endmodule

// Structured automorphism on R_q[x]/(x^16+1), odd k in [1,31].
// Scatter 16 coefficients (one accepted per cycle), then drain 16.
module f1_automorphism16(
    input wire clk, rst, start, input wire [4:0] k,
    input wire in_valid, output wire in_ready, input wire [31:0] in_data,
    output wire out_valid, input wire out_ready, output wire [31:0] out_data,
    output reg done
);
    localparam IDLE=2'd0, LOAD=2'd1, DRAIN=2'd2;
    reg [1:0] state;
    reg [3:0] index;
    reg [4:0] k_q;
    reg [31:0] coef [0:15];
    wire [8:0] full_target = {5'd0,index} * {4'd0,k_q};
    wire [4:0] target = full_target[4:0];
    wire [31:0] signed_data = target[4] && (in_data != 32'd0)
                             ? (32'd12289-in_data) : in_data;
    assign in_ready = (state == LOAD);
    assign out_valid = (state == DRAIN);
    assign out_data = coef[index];
    always @(posedge clk) begin
        if (rst) begin state<=IDLE; index<=0; k_q<=0; done<=0; end
        else begin
            done <= 0;
            case (state)
            IDLE: if (start) begin
                k_q<=k; index<=0; state<=LOAD;
            end
            LOAD: if (in_valid) begin
                coef[target[3:0]] <= signed_data;
                if (index == 4'd15) begin index<=0; state<=DRAIN; end
                else index<=index+1'b1;
            end
            DRAIN: if (out_ready) begin
                if (index == 4'd15) begin index<=0; state<=IDLE; done<=1; end
                else index<=index+1'b1;
            end
            default: state<=IDLE;
            endcase
        end
    end
endmodule

// N=16 twisted / negacyclic NTT over q=12289.
// psi=5860 is primitive 32nd root; omega=psi^2=4134 primitive 16th root.
// FWD[k] = sum_j (a[j]*psi^j)*omega^(jk) mod q.
// INV[j] = (psi^-j /16) * sum_k A[k]*omega^(-jk) mod q.
// Input bit-reversal + 4 in-place Cooley-Tukey stages, 8 butterflies/stage.
// Uses constant LUT functions (logic ROM), not a dynamic exponentiator.
module f1_negacyclic_ntt16(
    input wire clk, rst, start, inverse,
    input wire in_valid, output wire in_ready, input wire [31:0] in_data,
    output wire out_valid, input wire out_ready, output wire [31:0] out_data,
    output reg done
);
    localparam IDLE=2'd0, LOAD=2'd1, BFLY=2'd2, DRAIN=2'd3;
    reg [1:0] state;
    reg inv_q;
    reg [3:0] index;
    reg [1:0] stage;
    reg [2:0] butterfly;
    reg [31:0] coef [0:15];
    function [3:0] reverse_bits4;
      input [3:0] v;
      begin reverse_bits4={v[0],v[1],v[2],v[3]}; end
    endfunction
    function [31:0] forward_twist;
      input [3:0] i;
      begin case (i)
        4'd0: forward_twist = 32'd1;
        4'd1: forward_twist = 32'd5860;
        4'd2: forward_twist = 32'd4134;
        4'd3: forward_twist = 32'd3621;
        4'd4: forward_twist = 32'd8246;
        4'd5: forward_twist = 32'd1212;
        4'd6: forward_twist = 32'd11567;
        4'd7: forward_twist = 32'd8785;
        4'd8: forward_twist = 32'd1479;
        4'd9: forward_twist = 32'd3195;
        4'd10: forward_twist = 32'd6553;
        4'd11: forward_twist = 32'd9744;
        4'd12: forward_twist = 32'd5146;
        4'd13: forward_twist = 32'd10643;
        4'd14: forward_twist = 32'd1305;
        4'd15: forward_twist = 32'd3542;
        default: forward_twist = 32'd0;
      endcase end
    endfunction
    function [31:0] inverse_untwist;
      input [3:0] i;
      begin case (i)
        4'd0: inverse_untwist = 32'd11521;
        4'd1: inverse_untwist = 32'd4387;
        4'd2: inverse_untwist = 32'd6831;
        4'd3: inverse_untwist = 32'd1639;
        4'd4: inverse_untwist = 32'd7359;
        4'd5: inverse_untwist = 32'd11680;
        4'd6: inverse_untwist = 32'd6503;
        4'd7: inverse_untwist = 32'd8249;
        4'd8: inverse_untwist = 32'd5284;
        4'd9: inverse_untwist = 32'd219;
        4'd10: inverse_untwist = 32'd10798;
        4'd11: inverse_untwist = 32'd9141;
        4'd12: inverse_untwist = 32'd4093;
        4'd13: inverse_untwist = 32'd3614;
        4'd14: inverse_untwist = 32'd4350;
        4'd15: inverse_untwist = 32'd2706;
        default: inverse_untwist = 32'd0;
      endcase end
    endfunction
    function [31:0] forward_root;
      input [3:0] i;
      begin case (i)
        4'd0: forward_root = 32'd1;
        4'd1: forward_root = 32'd4134;
        4'd2: forward_root = 32'd8246;
        4'd3: forward_root = 32'd11567;
        4'd4: forward_root = 32'd1479;
        4'd5: forward_root = 32'd6553;
        4'd6: forward_root = 32'd5146;
        4'd7: forward_root = 32'd1305;
        default: forward_root = 32'd0;
      endcase end
    endfunction
    function [31:0] inverse_root;
      input [3:0] i;
      begin case (i)
        4'd0: inverse_root = 32'd1;
        4'd1: inverse_root = 32'd10984;
        4'd2: inverse_root = 32'd7143;
        4'd3: inverse_root = 32'd5736;
        4'd4: inverse_root = 32'd10810;
        4'd5: inverse_root = 32'd722;
        4'd6: inverse_root = 32'd4043;
        4'd7: inverse_root = 32'd8155;
        default: inverse_root = 32'd0;
      endcase end
    endfunction

    // stage s: groups of length 2^(s+1), 8 butterflies per stage.
    wire [3:0] half_len = (4'd1 << stage);
    wire [3:0] local_j = {1'b0,butterfly} & (half_len - 1'b1);
    wire [3:0] group_start = ({1'b0,butterfly} >> stage) << ({1'b0,stage}+3'd1);
    wire [3:0] ia = group_start + local_j;
    wire [3:0] ib = ia + half_len;
    wire [3:0] root_exp = local_j << (3-stage);
    wire [31:0] root = inv_q ? inverse_root(root_exp) : forward_root(root_exp);
    wire [31:0] twist = forward_twist(index);
    wire [31:0] untwist = inverse_untwist(index);
    wire [31:0] loaded;
    wire [31:0] t;
    wire [31:0] bf_add, bf_sub;
    wire [31:0] drained;
    f1_mod_mul u_input_twist(.a(in_data), .b(twist), .y(loaded));
    f1_mod_mul u_bfly_mul(.a(coef[ib]), .b(root), .y(t));
    f1_mod_add u_bfly_add(.a(coef[ia]), .b(t), .y(bf_add));
    f1_mod_sub u_bfly_sub(.a(coef[ia]), .b(t), .y(bf_sub));
    f1_mod_mul u_output_untwist(.a(coef[index]), .b(untwist), .y(drained));
    assign in_ready = (state == LOAD);
    assign out_valid = (state == DRAIN);
    assign out_data = inv_q ? drained : coef[index];
    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; index<=0; stage<=0; butterfly<=0; inv_q<=0; done<=0;
        end else begin
            done<=0;
            case (state)
            IDLE: if (start) begin
                inv_q<=inverse; index<=0; state<=LOAD;
            end
            LOAD: if (in_valid) begin
                coef[reverse_bits4(index)] <= inv_q ? in_data : loaded;
                if (index == 4'd15) begin
                    index<=0; stage<=0; butterfly<=0; state<=BFLY;
                end else index<=index+1'b1;
            end
            BFLY: begin
                coef[ia] <= bf_add;
                coef[ib] <= bf_sub;
                if (butterfly == 3'd7) begin
                    butterfly<=0;
                    if (stage == 2'd3) begin index<=0; state<=DRAIN; end
                    else stage<=stage+1'b1;
                end else butterfly<=butterfly+1'b1;
            end
            DRAIN: if (out_ready) begin
                if (index == 4'd15) begin index<=0; state<=IDLE; done<=1; end
                else index<=index+1'b1;
            end
            default: state<=IDLE;
            endcase
        end
    end
endmodule

// Registerless scaled NoC result switch (not the paper's 3 x 16x16 crossbars).
module f1_result_mux(
    input wire [1:0] sel,
    input wire [31:0] add_result, mul_result, ntt_result, auto_result,
    output reg [31:0] result
);
    always @* begin
        case (sel)
        2'd0: result=add_result;
        2'd1: result=mul_result;
        2'd2: result=ntt_result;
        2'd3: result=auto_result;
        default: result=32'd0;
        endcase
    end
endmodule

// Global controller: fully serialized, issue one command when cmd_ready.
// No stalls in arithmetic; stream output respects ready/valid backpressure.
module f1_static_controller(
    input wire clk, rst, cmd_valid, output wire cmd_ready,
    input wire [31:0] cmd,
    input wire ch0_in_valid, output wire ch0_in_ready, input wire [31:0] ch0_in_data,
    input wire ch1_in_valid, output wire ch1_in_ready, input wire [31:0] ch1_in_data,
    output wire ch0_out_valid, input wire ch0_out_ready, output wire [31:0] ch0_out_data,
    output wire ch1_out_valid, input wire ch1_out_ready, output wire [31:0] ch1_out_data,
    output wire busy, output reg done, error
);
    localparam IDLE=4'd0, DMA_LOAD=4'd1, DMA_RD=4'd2,
        DMA_OUT=4'd3, GET_A=4'd4, LATCH_A=4'd5,
        GET_B=4'd6, ARITH_WRITE=4'd7, UNIT_START=4'd8,
        UNIT_READ=4'd9, UNIT_IN=4'd10, UNIT_OUT=4'd11;
    localparam LOAD0=4'd1, LOAD1=4'd2, STORE0=4'd3, STORE1=4'd4,
        VADD=4'd5, VMUL=4'd6, NTT=4'd7, INTT=4'd8, AUTO=4'd9;
    reg [3:0] state, op_q, dst_q, src0_q, src1_q, idx;
    reg [4:0] k_q;
    wire [31:0] sp_rd_data;
    wire [31:0] a_buf;
    wire [31:0] vadd_out, vmul_out;
    wire [31:0] ntt_out_data, auto_out_data, selected_unit_out;
    wire ntt_in_ready,ntt_out_valid,auto_in_ready,auto_out_valid;
    wire ntt_done,auto_done;
    wire unit_is_ntt = (op_q==NTT || op_q==INTT);
    wire unit_in_ready = unit_is_ntt ? ntt_in_ready : auto_in_ready;
    wire unit_out_valid = unit_is_ntt ? ntt_out_valid : auto_out_valid;
    wire dma_in_valid, dma_in_ready, dma_out_valid, dma_out_ready;
    wire [31:0] dma_in_data;
    wire [31:0] fu_data;
    wire ch_sel1 = (op_q==LOAD1 || op_q==STORE1);
    wire [1:0] result_sel = (op_q==VADD) ? 2'd0 :
                      (op_q==VMUL) ? 2'd1 : (unit_is_ntt ? 2'd2 : 2'd3);
    wire sp_rd_en = (state==DMA_RD || state==GET_A || state==GET_B || state==UNIT_READ);
    wire [3:0] rd_bank = (state==GET_B) ? src1_q : src0_q;
    wire [7:0] sp_rd_addr = {rd_bank,idx};
    wire sp_wr_en = ((state==DMA_LOAD) && dma_in_valid && dma_in_ready) ||
                    (state==ARITH_WRITE) ||
                    ((state==UNIT_OUT) && unit_out_valid);
    wire [7:0] sp_wr_addr = {dst_q,idx};
    wire [31:0] sp_wr_data = (state==DMA_LOAD) ? dma_in_data : fu_data;
    assign cmd_ready = (state==IDLE);
    assign busy = (state!=IDLE);
    assign dma_in_ready = (state==DMA_LOAD);
    assign dma_out_valid = (state==DMA_OUT);
    assign selected_unit_out = unit_is_ntt ? ntt_out_data : auto_out_data;

    f1_scratchpad_16x16 u_spad(
        .clk(clk), .rd_en(sp_rd_en), .rd_addr(sp_rd_addr), .rd_data(sp_rd_data),
        .wr_en(sp_wr_en), .wr_addr(sp_wr_addr), .wr_data(sp_wr_data));
    f1_dma_mux u_dma(
        .load_active(state==DMA_LOAD), .store_active(state==DMA_OUT), .select_ch1(ch_sel1),
        .ch0_in_valid(ch0_in_valid), .ch0_in_ready(ch0_in_ready), .ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid), .ch1_in_ready(ch1_in_ready), .ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_valid), .ch0_out_ready(ch0_out_ready), .ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_valid), .ch1_out_ready(ch1_out_ready), .ch1_out_data(ch1_out_data),
        .dma_in_valid(dma_in_valid), .dma_in_ready(dma_in_ready), .dma_in_data(dma_in_data),
        .dma_out_valid(dma_out_valid), .dma_out_ready(dma_out_ready), .dma_out_data(sp_rd_data));
    f1_operand_register u_operand(.clk(clk), .load(state==LATCH_A), .d(sp_rd_data), .q(a_buf));
    f1_mod_add u_add(.a(a_buf), .b(sp_rd_data), .y(vadd_out));
    f1_mod_mul u_mul(.a(a_buf), .b(sp_rd_data), .y(vmul_out));
    f1_negacyclic_ntt16 u_ntt(
        .clk(clk), .rst(rst),
        .start(state==UNIT_START && unit_is_ntt), .inverse(op_q==INTT),
        .in_valid(state==UNIT_IN && unit_is_ntt), .in_ready(ntt_in_ready), .in_data(sp_rd_data),
        .out_valid(ntt_out_valid), .out_ready(state==UNIT_OUT && unit_is_ntt),
        .out_data(ntt_out_data), .done(ntt_done));
    f1_automorphism16 u_auto(
        .clk(clk), .rst(rst), .start(state==UNIT_START && op_q==AUTO), .k(k_q),
        .in_valid(state==UNIT_IN && op_q==AUTO), .in_ready(auto_in_ready), .in_data(sp_rd_data),
        .out_valid(auto_out_valid), .out_ready(state==UNIT_OUT && op_q==AUTO),
        .out_data(auto_out_data), .done(auto_done));
    f1_result_mux u_noc_4to1(
        .sel(result_sel), .add_result(vadd_out), .mul_result(vmul_out),
        .ntt_result(ntt_out_data), .auto_result(auto_out_data), .result(fu_data));

    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; op_q<=0; dst_q<=0;src0_q<=0;src1_q<=0;
            idx<=0;k_q<=0;done<=0;error<=0;
        end else begin
            done<=0;
            error<=0;
            case (state)
            IDLE: if (cmd_valid) begin
                op_q<=cmd[31:28]; dst_q<=cmd[27:24]; src0_q<=cmd[23:20];
                src1_q<=cmd[19:16]; k_q<=cmd[15:11]; idx<=0;
                case (cmd[31:28])
                LOAD0, LOAD1: state<=DMA_LOAD;
                STORE0, STORE1: state<=DMA_RD;
                VADD, VMUL: state<=GET_A;
                NTT, INTT: state<=UNIT_START;
                AUTO: if (cmd[11]==1'b1) state<=UNIT_START;
                      else begin state<=IDLE;done<=1;error<=1;end
                default: begin state<=IDLE;done<=1;error<=1;end
                endcase
            end
            DMA_LOAD: if (dma_in_valid) begin
                if (idx==4'd15) begin idx<=0;state<=IDLE;done<=1;end
                else idx<=idx+1'b1;
            end
            DMA_RD: state<=DMA_OUT;
            DMA_OUT: if (dma_out_ready) begin
                if (idx==4'd15) begin idx<=0;state<=IDLE;done<=1;end
                else begin idx<=idx+1'b1;state<=DMA_RD;end
            end
            GET_A: state<=LATCH_A;
            LATCH_A: state<=GET_B;
            GET_B: state<=ARITH_WRITE;
            ARITH_WRITE: begin
                if (idx==4'd15) begin idx<=0;state<=IDLE;done<=1;end
                else begin idx<=idx+1'b1;state<=GET_A;end
            end
            UNIT_START: state<=UNIT_READ;
            UNIT_READ: state<=UNIT_IN;
            UNIT_IN: if (unit_in_ready) begin
                if (idx==4'd15) begin idx<=0;state<=UNIT_OUT;end
                else begin idx<=idx+1'b1;state<=UNIT_READ;end
            end
            UNIT_OUT: if (unit_out_valid) begin
                if (idx==4'd15) begin idx<=0;state<=IDLE;done<=1;end
                else idx<=idx+1'b1;
            end
            default: state<=IDLE;
            endcase
        end
    end
endmodule

// Compute core top, intended for simulation and embedding in board demonstrator.
// External 32-bit streams are GPIO-like ports;
// for practical hardware use AXI4-Stream bridges and board-specific XDC,
// the documented KCU116 300 MHz differential clock buffer, and I/O constraints.
module f1_kintex_top(
    input wire clk, rst,
    input wire cmd_valid, output wire cmd_ready, input wire [31:0] cmd,
    input wire ch0_in_valid, output wire ch0_in_ready, input wire [31:0] ch0_in_data,
    input wire ch1_in_valid, output wire ch1_in_ready, input wire [31:0] ch1_in_data,
    output wire ch0_out_valid, input wire ch0_out_ready, output wire [31:0] ch0_out_data,
    output wire ch1_out_valid, input wire ch1_out_ready, output wire [31:0] ch1_out_data,
    output wire busy, done, error
);
    f1_static_controller u_controller(
        .clk(clk),.rst(rst),.cmd_valid(cmd_valid),.cmd_ready(cmd_ready),.cmd(cmd),
        .ch0_in_valid(ch0_in_valid),.ch0_in_ready(ch0_in_ready),.ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid),.ch1_in_ready(ch1_in_ready),.ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_valid),.ch0_out_ready(ch0_out_ready),.ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_valid),.ch1_out_ready(ch1_out_ready),.ch1_out_data(ch1_out_data),
        .busy(busy),.done(done),.error(error));
endmodule
`default_nettype wire

// ============================================================================
// KCU116 PHYSICAL TOP / SELF-TEST PROGRAM - 300 MHz BANK 66 FIX
// Synthesizable Verilog with AMD UltraScale+ IBUFDS and BUFGCE_DIV primitives.
// No separate board RTL file is needed.
// ============================================================================
`timescale 1ns/1ps
`default_nettype none
// ============================================================================
// KCU116 standalone BOARD DEMONSTRATOR for f1_kintex_accelerator.v
// Tested against KCU116 UG1239 v1.3 pin names (see matching XDC).
// This demonstrator exercises the F1-inspired 16-bank / two-logical-channel
// accelerator through a built-in self-test (BIST) without external host wires.
// It is NOT physical HBM2, 1 TB/s, full F1, a DDR4 controller, or full FHE.
// Physical inputs: 300 MHz differential system clock P/N, active-high CPU_RESET.
// Physical outputs: eight active-high GPIO LEDs:
//    LED0 PASS; LED1 FAIL; LED2 RUNNING; LED3 HEARTBEAT;
//    LED[7:4] current test stage (0-12), or 12 on pass.
// BIST commands: LOAD0, LOAD1, ADD, MUL, NTT, INTT, AUTO(k=5),
//                STORE0, STORE1, STORE0, STORE1, STORE0.
// At stage 12, all comparisons have passed; a reset re-runs the BIST.
// FPGA clock: 300 MHz differential system clock divided to 37.5 MHz by BUFGCE_DIV /8.
// This allows more timing margin on the unpipelined modular multiplication.
// All source-level logic is Verilog-2001; Xilinx clock primitives are required.
// ============================================================================
module f1_kcu116_demo (
    input  wire SYSCLK_300_P,
    input  wire SYSCLK_300_N,
    input  wire CPU_RESET,
    output wire [7:0] GPIO_LED
);
    wire clk300_ibuf;
    wire clk;
    IBUFDS #(.DIFF_TERM("FALSE"), .IBUF_LOW_PWR("FALSE"),
             .IOSTANDARD("DIFF_SSTL12")) u_clk_input (
        .I(SYSCLK_300_P), .IB(SYSCLK_300_N), .O(clk300_ibuf));
    BUFGCE_DIV #(.BUFGCE_DIVIDE(8)) u_clk_div (
        .I(clk300_ibuf), .CE(1'b1), .CLR(1'b0), .O(clk));

    // Synchronize button deassertion; POR makes the test start after config.
    reg reset_meta = 1'b1;
    reg reset_sync = 1'b1;
    reg [7:0] power_on_counter = 8'hff;
    always @(posedge clk) begin
        reset_meta <= CPU_RESET;
        reset_sync <= reset_meta;
        if (power_on_counter != 0)
            power_on_counter <= power_on_counter - 1'b1;
    end
    wire rst = reset_sync || (power_on_counter != 0);

    wire cmd_ready, busy, done, error;
    reg cmd_valid;
    reg [31:0] cmd;
    wire ch0_in_ready, ch1_in_ready;
    wire ch0_out_valid, ch1_out_valid;
    wire [31:0] ch0_out_data, ch1_out_data;
    wire ch0_in_valid, ch1_in_valid;
    wire [31:0] ch0_in_data, ch1_in_data;
    wire ch0_out_ready, ch1_out_ready;

    f1_kintex_top u_accelerator (
        .clk(clk), .rst(rst),
        .cmd_valid(cmd_valid), .cmd_ready(cmd_ready), .cmd(cmd),
        .ch0_in_valid(ch0_in_valid), .ch0_in_ready(ch0_in_ready),
        .ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid), .ch1_in_ready(ch1_in_ready),
        .ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_valid), .ch0_out_ready(ch0_out_ready),
        .ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_valid), .ch1_out_ready(ch1_out_ready),
        .ch1_out_data(ch1_out_data),
        .busy(busy), .done(done), .error(error)
    );

    localparam [2:0] S_COMMAND=3'd0, S_ISSUE=3'd1,
                     S_INPUT=3'd2, S_WAIT=3'd3, S_CHECK=3'd4,
                     S_PASS=3'd5, S_FAIL=3'd6;
    reg [2:0] state;
    reg [3:0] phase;
    reg [3:0] word_idx;
    reg [23:0] watchdog;
    reg [25:0] heartbeat;
    reg bad;

    // Instruction fields: [31:28] op, [27:24] dst, [23:20] src0,
    // [19:16] src1, [15:11] automorphism exponent, [10:0] zeros.
    function [31:0] program_command;
      input [3:0] p;
      begin
        case (p)
          4'd0: program_command={4'd1,4'd0,4'd0,4'd0,5'd0,11'd0}; // load0 -> bank0
          4'd1: program_command={4'd2,4'd1,4'd0,4'd0,5'd0,11'd0}; // load1 -> bank1
          4'd2: program_command={4'd5,4'd2,4'd0,4'd1,5'd0,11'd0}; // add -> bank2
          4'd3: program_command={4'd6,4'd3,4'd0,4'd1,5'd0,11'd0}; // mul -> bank3
          4'd4: program_command={4'd7,4'd4,4'd0,4'd0,5'd0,11'd0}; // NTT -> bank4
          4'd5: program_command={4'd8,4'd5,4'd4,4'd0,5'd0,11'd0}; // INTT -> bank5
          4'd6: program_command={4'd9,4'd6,4'd0,4'd0,5'd5,11'd0}; // auto -> bank6
          4'd7: program_command={4'd3,4'd0,4'd2,4'd0,5'd0,11'd0}; // store0 bank2
          4'd8: program_command={4'd4,4'd0,4'd3,4'd0,5'd0,11'd0}; // store1 bank3
          4'd9: program_command={4'd3,4'd0,4'd4,4'd0,5'd0,11'd0}; // store0 bank4
          4'd10:program_command={4'd4,4'd0,4'd5,4'd0,5'd0,11'd0}; // store1 bank5
          4'd11:program_command={4'd3,4'd0,4'd6,4'd0,5'd0,11'd0}; // store0 bank6
          default:program_command=32'd0;
        endcase
      end
    endfunction

    function [31:0] expected_ntt;
      input [3:0] x;
      begin
        case (x)
         4'd0:expected_ntt=32'd3849; 4'd1:expected_ntt=32'd3079;
         4'd2:expected_ntt=32'd3025; 4'd3:expected_ntt=32'd11343;
         4'd4:expected_ntt=32'd1436; 4'd5:expected_ntt=32'd2784;
         4'd6:expected_ntt=32'd11528;4'd7:expected_ntt=32'd11662;
         4'd8:expected_ntt=32'd3800; 4'd9:expected_ntt=32'd9992;
         4'd10:expected_ntt=32'd9181;4'd11:expected_ntt=32'd9401;
         4'd12:expected_ntt=32'd11650;4'd13:expected_ntt=32'd9424;
         4'd14:expected_ntt=32'd1031;4'd15:expected_ntt=32'd7416;
         default:expected_ntt=32'd0;
        endcase
      end
    endfunction

    // Sigma5 expected outputs were calculated independently in Z_q[x]/(x^16+1).
    function [31:0] expected_auto;
      input [3:0] x;
      begin
        case(x)
          4'd0:expected_auto=32'd0;
          4'd1:expected_auto=32'd13;
          4'd2:expected_auto=32'd12279;
          4'd3:expected_auto=32'd7;
          4'd4:expected_auto=32'd12285;
          4'd5:expected_auto=32'd1;
          4'd6:expected_auto=32'd14;
          4'd7:expected_auto=32'd12278;
          4'd8:expected_auto=32'd8;
          4'd9:expected_auto=32'd12284;
          4'd10:expected_auto=32'd2;
          4'd11:expected_auto=32'd15;
          4'd12:expected_auto=32'd12277;
          4'd13:expected_auto=32'd9;
          4'd14:expected_auto=32'd12283;
          4'd15:expected_auto=32'd3;
          default:expected_auto=32'd0;
        endcase
      end
    endfunction

    function [31:0] reference_word;
      input [3:0] p, x;
      reg [31:0] x32;
      begin
        x32={28'd0,x};
        case (p)
          4'd7: reference_word=3*x32+32'd3;
          4'd8: reference_word=x32*(2*x32+32'd3);
          4'd9: reference_word=expected_ntt(x);
          4'd10:reference_word=x32;
          4'd11:reference_word=expected_auto(x);
          default:reference_word=32'hffffffff;
        endcase
      end
    endfunction

    // No physical HBM; two VALID/READY logical channels are driven by BIST.
    assign ch0_in_valid=(state==S_INPUT) && (phase==4'd0);
    assign ch1_in_valid=(state==S_INPUT) && (phase==4'd1);
    assign ch0_in_data={28'd0,word_idx};
    assign ch1_in_data=32'd3+({28'd0,word_idx} << 1);
    assign ch0_out_ready=(state==S_CHECK) &&
                          ((phase==4'd7)||(phase==4'd9)||(phase==4'd11));
    assign ch1_out_ready=(state==S_CHECK) &&
                          ((phase==4'd8)||(phase==4'd10));
    wire selected_in_ready=(phase==4'd0)?ch0_in_ready:ch1_in_ready;
    wire selected_out_valid=((phase==4'd8)||(phase==4'd10))?
                             ch1_out_valid:ch0_out_valid;
    wire [31:0] selected_out_data=((phase==4'd8)||(phase==4'd10))?
                                    ch1_out_data:ch0_out_data;

    always @(posedge clk) begin
      if (rst) begin
        state<=S_COMMAND; phase<=0;word_idx<=0;cmd_valid<=0;
        cmd<=0;bad<=0;watchdog<=0;heartbeat<=0;
      end else begin
        heartbeat<=heartbeat+1'b1;
        if (state!=S_PASS && state!=S_FAIL) begin
          watchdog<=watchdog+1'b1;
          if (&watchdog) begin state<=S_FAIL;bad<=1;cmd_valid<=0;end
          else begin
            case (state)
              S_COMMAND: begin
                cmd_valid<=0;
                word_idx<=0;
                if (cmd_ready) begin
                  cmd<=program_command(phase);
                  cmd_valid<=1;
                  state<=S_ISSUE;
                end
              end
              S_ISSUE: begin
                cmd_valid<=0;
                if(phase<=4'd1) state<=S_INPUT;
                else if(phase>=4'd7) state<=S_CHECK;
                else state<=S_WAIT;
              end
              S_INPUT: if (selected_in_ready) begin
                if(word_idx==4'd15) state<=S_WAIT;
                else word_idx<=word_idx+1'b1;
              end
              S_CHECK: if (selected_out_valid) begin
                if (selected_out_data != reference_word(phase,word_idx)) begin
                  state<=S_FAIL; bad<=1;
                end else if (word_idx==4'd15) state<=S_WAIT;
                else word_idx<=word_idx+1'b1;
              end
              S_WAIT: if (done) begin
                if(error) begin state<=S_FAIL;bad<=1;end
                else if(phase==4'd11) begin phase<=4'd12; state<=S_PASS;end
                else begin phase<=phase+1'b1;state<=S_COMMAND;end
              end
              default: begin state<=S_FAIL;bad<=1;end
            endcase
          end
        end
      end
    end
    assign GPIO_LED[0]=(state==S_PASS);
    assign GPIO_LED[1]=bad||(state==S_FAIL);
    assign GPIO_LED[2]=(state!=S_PASS)&&(state!=S_FAIL);
    assign GPIO_LED[3]=heartbeat[24];
    assign GPIO_LED[7:4]=phase;
endmodule
`default_nettype wire
