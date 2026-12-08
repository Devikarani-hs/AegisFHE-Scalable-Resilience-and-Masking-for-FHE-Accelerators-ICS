`timescale 1ns/1ps
`default_nettype none
// =============================================================================
// CRATERLAKE-INSPIRED FPGA PROTOTYPE
// Verilog-2001 implementation | Target: XCKU5P-FFVB676-2-E (KCU116)
// Synthesis top: craterlake_kcu116_demo
// Simulation top: CraterLake_KCU116_tb
//
// DESIGN REFERENCE AND BUILD ENVIRONMENT
//   Reference : Samardzic et al., CraterLake, ISCA 2022, Sections 4 and 5
//   Board guide: AMD UG1239
//   Documentation: https://docs.amd.com/v/u/en-US/ug1239-kcu116-eval-bd
//   Dependencies: No external HDL, memory files, DDR IP, or clock-wizard IP
//
// IMPLEMENTED ARCHITECTURE AND SCALE
//   - Polynomial degree N = 16; prime modulus q = 12289.
//   - 32-bit coefficient interfaces with 14-bit arithmetic operands.
//   - 16 vector registers x 16 coefficients = 1 KiB shared register file.
//   - Four lockstep element-wise arithmetic lanes.
//   - Two separately instantiated, serial radix-2 NTT functional units.
//   - Automorphism, fixed 4x4 transpose, and two-residue CRT base extension.
//   - Direct multiply-to-add chaining without an intermediate register write.
//   - Seeded, non-cryptographic hint-generation demonstrator.
//   - One outstanding command at a time; NTT0 and NTT1 are selected separately.
//
// IMPLEMENTATION SCOPE AND LIMITATIONS
//   - Register-file reads use registers and asynchronous muxes; BRAM port
//     equivalence is not claimed.
//   - The transpose is a standalone demonstrator, not the paper's distributed
//     NTT transpose implementation. Each serial NTT retains local butterfly
//     storage.
//   - No HBM, physical DMA, full RNS/CKKS, boosted key switching, encryption,
//     or security claim is implemented.
//   - This is a small functional prototype, not a reproduction of the ASIC's
//     throughput or complete architecture, and not a full FHE engine.
//
// INSTRUCTION FORMAT
//   [31:28] opcode | [27:24] destination | [23:20] source 0
//   [19:16] source 1 | [15:11] odd automorphism k (opcode 9)
//   [15:12] source 2 (opcode 0 only)
//
// OPCODE MAP
//   0  CHAIN      dst = src0 * src1 + src2 mod q; no intermediate RF write
//   1  LOAD0      Load 16 accepted 32-bit input beats into dst from channel 0
//   2  LOAD1      Load 16 accepted 32-bit input beats into dst from channel 1
//   3  STORE0     Send 16 words from src0 through output channel 0
//   4  STORE1     Send 16 words from src0 through output channel 1
//   5  ADD        Coefficient-wise modular addition
//   6  MUL        Coefficient-wise modular multiplication
//   7  NTT0       Forward NTT using functional unit 0
//   8  INTT0      Inverse NTT using functional unit 0
//   9  AUTO       Automorphism; even k is rejected before memory is modified
//   A  CRB        Small exact two-residue CRT base extension
//   B  TRANSPOSE  Fixed 4x4 coefficient transpose
//   C  NTT1       Forward NTT using functional unit 1
//   D  INTT1      Inverse NTT using functional unit 1
//   E  HINT_DEMO  16 xorshift32 steps from seed=cmd[23:0] (zero maps to one)
//                dst[i] = step(seed)[i] mod q; modulo reduction is biased and
//                this is NOT a secure KSHGen implementation
//   F  INVALID    Invalid opcode; raises done and error
//
// CRT BASE-EXTENSION DETAILS
//   Inputs: src0 residues modulo 17; src1 residues modulo 97.
//   Reconstruct x in [0, 1648] using:
//     x = r17 + 17 * (((r97 - r17) * 40) mod 97)
//   Output: reconstructed representative modulo 12289.
//   Exact only for this representative; not arbitrary-modulus FHE conversion.
//
// OPERAND, MEMORY, AND HANDSHAKE REQUIREMENTS
//   - All arithmetic inputs, except the documented CRT residues, must be
//     canonical values in the range 0..12288.
//   - Register-file contents are uninitialized after reset. Load a vector
//     before reading it. In-place operations are supported.
//   - cmd_ready is high while idle; busy is its inverse.
//   - done and error are one-cycle pulses. Wait for done before issuing a
//     subsequent command.
//   - Stream payload must remain stable until valid && ready is sampled on a
//     rising clock edge.
//   - Reset aborts the active command and clears control state, but does not
//     clear register-file contents.
//
// VIVADO BUILD AND SIMULATION
//   1. Add TOP_MODULE.v as a Design Source.
//   2. Add tb_top.v as a Simulation Source.
//   3. Add constraints.xdc as a Constraints Source.
//   4. Select device xcku5p-ffvb676-2-e and the synthesis/simulation tops above.
//   5. Run behavioral simulation with: run -all
//   6. Run synthesis, implementation, and write_bitstream.
//   7. The differential 300 MHz clock is divided by BUFGCE_DIV /8 to 37.5 MHz.
//      Check the routed timing report; no achieved fmax is asserted here.
//
// PORTABLE FUNCTIONAL SIMULATION
//   iverilog -g2005 -DCRATERLAKE_PORTABLE_SIM -s CraterLake_KCU116_tb \
//            -o sim TOP_MODULE.v tb_top.v && vvp sim
//   NEVER define CRATERLAKE_PORTABLE_SIM for Vivado synthesis/implementation.
//
// BOARD SELF-TEST INDICATORS
//   LED0     PASS
//   LED1     FAIL
//   LED2     RUN
//   LED3     Heartbeat
//   LED[7:4] Low four bits of the current test phase
//   CPU_RESET restarts the self-test
//
// Validation status and implementation limits are documented separately.
// =============================================================================
module cl_mod_add(input wire [31:0] a, b, output wire [31:0] y);
    wire [32:0] s = {1'b0,a} + {1'b0,b};
    wire [32:0] reduced = (s >= 33'd12289) ? (s - 33'd12289) : s;
    assign y = reduced[31:0];
endmodule

module cl_mod_sub(input wire [31:0] a, b, output wire [31:0] y);
    assign y = (a >= b) ? (a - b) : (a + 32'd12289 - b);
endmodule

// Constant-prime modular reduction is synthesizable; inspect the mapped
// critical path and resource usage in the Vivado implementation reports.
module cl_mod_mul(input wire [31:0] a, b, output wire [31:0] y);
    wire [27:0] p = a[13:0] * b[13:0];
    wire [27:0] r = p % 28'd12289;
    assign y = {4'b0000,r};
endmodule

// -----------------------------------------------------------------------------
// AUTOMORPHISM UNIT
// Implements the structured automorphism in R_q[x]/(x^16 + 1).
// Supported exponent: odd k in the range 1..31.
// Transfer sequence: accept 16 coefficients, then emit 16 coefficients.
// -----------------------------------------------------------------------------
module cl_automorphism16(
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

// -----------------------------------------------------------------------------
// NEGACYCLIC NTT / INTT UNIT
// Transform size: N = 16; modulus: q = 12289.
//   psi   = 5860 is a primitive 32nd root of unity.
//   omega = psi^2 = 4134 is a primitive 16th root of unity.
//
// Forward transform:
//   FWD[k] = sum_j (a[j] * psi^j) * omega^(j*k) mod q
//
// Inverse transform:
//   INV[j] = (psi^(-j) / 16) * sum_k A[k] * omega^(-j*k) mod q
//
// Implementation: input bit reversal followed by four in-place
// Cooley-Tukey stages, with eight butterflies per stage.
// Twiddle factors are provided by constant LUT functions (logic ROM);
// no dynamic exponentiator is used.
// -----------------------------------------------------------------------------
module cl_negacyclic_ntt16(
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

    // Butterfly schedule for stage s:
    //   - Group length = 2^(s+1).
    //   - Eight butterflies are processed in each stage.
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
    cl_mod_mul u_input_twist(.a(in_data), .b(twist), .y(loaded));
    cl_mod_mul u_bfly_mul(.a(coef[ib]), .b(root), .y(t));
    cl_mod_add u_bfly_add(.a(coef[ia]), .b(t), .y(bf_add));
    cl_mod_sub u_bfly_sub(.a(coef[ia]), .b(t), .y(bf_sub));
    cl_mod_mul u_output_untwist(.a(coef[index]), .b(untwist), .y(drained));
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


// -----------------------------------------------------------------------------
// SMALL CRT BASE-EXTENSION UNIT
// Computes the exact representative for residues modulo 17 and 97.
// The modular inverse of 17 modulo 97 is 40.
// -----------------------------------------------------------------------------
module cl_crb_small(input wire [31:0] r17,r97, output wire [31:0] y);
    wire [7:0] difference={1'b0,r97[6:0]}+8'd97-{3'b0,r17[4:0]};
    wire [7:0] reduced=(difference>=8'd97)?difference-8'd97:difference;
    wire [11:0] scaled={5'd0,reduced[6:0]}*12'd40;
    wire [11:0] digit=scaled%12'd97;
    wire [11:0] value={7'd0,r17[4:0]}+12'd17*digit;
    assign y={20'd0,value};
endmodule

// -----------------------------------------------------------------------------
// 4x4 TRANSPOSE UNIT
// Fixed wiring permutation only:
//   out[row, col] = in[col, row]
// No sequential storage or arithmetic is used in this block.
// -----------------------------------------------------------------------------
module cl_transpose4x4(input wire [511:0] in_vector,
                       output wire [511:0] out_vector);
    genvar r,c;
    generate for(r=0;r<4;r=r+1) begin: ROW
        for(c=0;c<4;c=c+1) begin: COL
            assign out_vector[32*(4*r+c)+:32]=in_vector[32*(4*c+r)+:32];
        end
    end endgenerate
endmodule

module craterlake_kintex_top(
    input wire clk,rst,cmd_valid, output wire cmd_ready,input wire [31:0] cmd,
    input wire ch0_in_valid,output wire ch0_in_ready,input wire [31:0] ch0_in_data,
    input wire ch1_in_valid,output wire ch1_in_ready,input wire [31:0] ch1_in_data,
    output wire ch0_out_valid,input wire ch0_out_ready,output wire [31:0] ch0_out_data,
    output wire ch1_out_valid,input wire ch1_out_ready,output wire [31:0] ch1_out_data,
    output wire busy,output reg done,error
);
    localparam [3:0] IDLE=0,LOAD=1,STORE=2,FETCH=3,EXEC=4,WRITE=5,
               FU_START=6,FU_INPUT=7,FU_OUTPUT=8,TRANS_WRITE=9,HINT=10;
    reg [3:0] state,op,dst,src0,src1,src2,index;
    reg [4:0] k;
    reg [31:0] rf[0:255];
    reg [31:0] a[0:3],b[0:3],c[0:3],result[0:3];
    wire [31:0] add_y[0:3],mul_y[0:3],chain_y[0:3],crb_y[0:3];
    reg [511:0] transpose_input;
    wire [511:0] transpose_output;
    reg [31:0] seed;
    wire [31:0] rng1=seed^(seed<<13);
    wire [31:0] rng2=rng1^(rng1>>17);
    wire [31:0] rng3=rng2^(rng2<<5);
    genvar lane;
    generate for(lane=0;lane<4;lane=lane+1) begin: SIMD
        cl_mod_add u_add(a[lane],b[lane],add_y[lane]);
        cl_mod_mul u_mul(a[lane],b[lane],mul_y[lane]);
        cl_mod_add u_chain(mul_y[lane],c[lane],chain_y[lane]);
        cl_crb_small u_crb(a[lane],b[lane],crb_y[lane]);
    end endgenerate
    cl_transpose4x4 u_transpose(transpose_input,transpose_output);
    wire select_ntt1=(op==12 || op==13);
    wire select_auto=(op==9);
    wire in0_ready,in1_ready,ina_ready,out0_valid,out1_valid,outa_valid;
    wire [31:0] out0_data,out1_data,outa_data;
    wire unused_done0,unused_done1,unused_donea;
    wire [31:0] fu_input=rf[{src0,index}];
    wire fu_in_ready=select_auto?ina_ready:(select_ntt1?in1_ready:in0_ready);
    wire fu_out_valid=select_auto?outa_valid:(select_ntt1?out1_valid:out0_valid);
    wire [31:0] fu_output=select_auto?outa_data:(select_ntt1?out1_data:out0_data);
    cl_negacyclic_ntt16 u_ntt0(
        .clk(clk),.rst(rst),.start(state==FU_START && !select_auto && !select_ntt1),
        .inverse(op==8),.in_valid(state==FU_INPUT && !select_auto && !select_ntt1),
        .in_ready(in0_ready),.in_data(fu_input),.out_valid(out0_valid),
        .out_ready(state==FU_OUTPUT && !select_auto && !select_ntt1),
        .out_data(out0_data),.done(unused_done0));
    cl_negacyclic_ntt16 u_ntt1(
        .clk(clk),.rst(rst),.start(state==FU_START && select_ntt1),
        .inverse(op==13),.in_valid(state==FU_INPUT && select_ntt1),
        .in_ready(in1_ready),.in_data(fu_input),.out_valid(out1_valid),
        .out_ready(state==FU_OUTPUT && select_ntt1),
        .out_data(out1_data),.done(unused_done1));
    cl_automorphism16 u_auto(
        .clk(clk),.rst(rst),.start(state==FU_START && select_auto),.k(k),
        .in_valid(state==FU_INPUT && select_auto),.in_ready(ina_ready),
        .in_data(fu_input),.out_valid(outa_valid),
        .out_ready(state==FU_OUTPUT && select_auto),
        .out_data(outa_data),.done(unused_donea));
    assign cmd_ready=(state==IDLE) && !rst;
    assign busy=(state!=IDLE);
    assign ch0_in_ready=(state==LOAD && op==1) && !rst;
    assign ch1_in_ready=(state==LOAD && op==2) && !rst;
    assign ch0_out_valid=(state==STORE && op==3) && !rst;
    assign ch1_out_valid=(state==STORE && op==4) && !rst;
    assign ch0_out_data=rf[{src0,index}];
    assign ch1_out_data=rf[{src0,index}];
    wire load_fire=(op==1)?(ch0_in_valid&&ch0_in_ready):(ch1_in_valid&&ch1_in_ready);
    wire store_fire=(op==3)?(ch0_out_valid&&ch0_out_ready):(ch1_out_valid&&ch1_out_ready);
    integer j;
    always @(posedge clk) begin
        if(rst) begin
            state<=IDLE;op<=0;dst<=0;src0<=0;src1<=0;src2<=0;
            index<=0;k<=0;seed<=1;done<=0;error<=0;transpose_input<=0;
            for(j=0;j<4;j=j+1) begin a[j]<=0;b[j]<=0;c[j]<=0;result[j]<=0;end
        end else begin
            done<=0;error<=0;
            case(state)
            IDLE: if(cmd_valid) begin
                op<=cmd[31:28];dst<=cmd[27:24];src0<=cmd[23:20];
                src1<=cmd[19:16];src2<=cmd[15:12];k<=cmd[15:11];index<=0;
                seed<=(cmd[23:0]==0)?32'd1:{8'd0,cmd[23:0]};
                case(cmd[31:28])
                1,2:state<=LOAD;
                3,4:state<=STORE;
                0,5,6,10,11:state<=FETCH;
                7,8,12,13:state<=FU_START;
                9:if(cmd[11]) state<=FU_START;
                  else begin done<=1;error<=1;end
                14:state<=HINT;
                default:begin done<=1;error<=1;end
                endcase
            end
            LOAD:if(load_fire) begin
                rf[{dst,index}]<=(op==1)?ch0_in_data:ch1_in_data;
                if(index==15) begin state<=IDLE;done<=1;end
                else index<=index+1'b1;
            end
            STORE:if(store_fire) begin
                if(index==15) begin state<=IDLE;done<=1;end
                else index<=index+1'b1;
            end
            FETCH:begin
                if(op==11) begin
                    for(j=0;j<16;j=j+1) transpose_input[32*j+:32]<=rf[{24'd0,src0,4'b0}+j];
                    state<=TRANS_WRITE;
                end else begin
                    // FETCH processes four coefficients per cycle at indices
                    // 0, 4, 8, and 12. Explicit lane addresses avoid the
                    // variable array-index expression unsupported by the
                    // targeted Vivado 2019.1 synthesis flow.
                    a[0]<=rf[{src0,index[3:2],2'd0}];
                    b[0]<=rf[{src1,index[3:2],2'd0}];
                    c[0]<=rf[{src2,index[3:2],2'd0}];
                    a[1]<=rf[{src0,index[3:2],2'd1}];
                    b[1]<=rf[{src1,index[3:2],2'd1}];
                    c[1]<=rf[{src2,index[3:2],2'd1}];
                    a[2]<=rf[{src0,index[3:2],2'd2}];
                    b[2]<=rf[{src1,index[3:2],2'd2}];
                    c[2]<=rf[{src2,index[3:2],2'd2}];
                    a[3]<=rf[{src0,index[3:2],2'd3}];
                    b[3]<=rf[{src1,index[3:2],2'd3}];
                    c[3]<=rf[{src2,index[3:2],2'd3}];
                    state<=EXEC;
                end
            end
            EXEC:begin
                for(j=0;j<4;j=j+1) begin
                    case(op)
                    0:result[j]<=chain_y[j];5:result[j]<=add_y[j];
                    6:result[j]<=mul_y[j];10:result[j]<=crb_y[j];
                    default:result[j]<=0;
                    endcase
                end
                state<=WRITE;
            end
            WRITE:begin
                for(j=0;j<4;j=j+1) rf[{24'd0,dst,4'b0}+{28'd0,index}+j]<=result[j];
                if(index==12) begin state<=IDLE;done<=1;end
                else begin index<=index+4'd4;state<=FETCH;end
            end
            TRANS_WRITE:begin
                for(j=0;j<16;j=j+1) rf[{24'd0,dst,4'b0}+j]<=transpose_output[32*j+:32];
                state<=IDLE;done<=1;
            end
            FU_START:state<=FU_INPUT;
            FU_INPUT:if(fu_in_ready) begin
                if(index==15) begin index<=0;state<=FU_OUTPUT;end
                else index<=index+1'b1;
            end
            FU_OUTPUT:if(fu_out_valid) begin
                rf[{dst,index}]<=fu_output;
                if(index==15) begin state<=IDLE;done<=1;end
                else index<=index+1'b1;
            end
            HINT:begin
                seed<=rng3;rf[{dst,index}]<=rng3%32'd12289;
                if(index==15) begin state<=IDLE;done<=1;end
                else index<=index+1'b1;
            end
            default:begin state<=IDLE;done<=1;error<=1;end
            endcase
        end
    end
endmodule

// -----------------------------------------------------------------------------
// KCU116 PHYSICAL BOARD WRAPPER
// Provides clock input, power-on reset, accelerator integration, and the
// complete on-board self-test sequence.
// -----------------------------------------------------------------------------
module craterlake_kcu116_demo(input wire SYSCLK_300_P,SYSCLK_300_N,
                             input wire CPU_RESET,output wire [7:0] GPIO_LED);
    wire clk;
`ifdef CRATERLAKE_PORTABLE_SIM
    // Portable functional clock model for non-Vivado simulation only.
    // Vivado simulation and hardware builds use the UNISIM clock primitives.
    reg [2:0] sim_div=0;
    always @(posedge SYSCLK_300_P) sim_div<=sim_div+1'b1;
    assign clk=sim_div[2];
`else
    wire clk_input;
    IBUFDS #(.DIFF_TERM("FALSE"),.IBUF_LOW_PWR("FALSE"),
             .IOSTANDARD("DIFF_SSTL12")) u_clk_input(
        .I(SYSCLK_300_P),.IB(SYSCLK_300_N),.O(clk_input));
    BUFGCE_DIV #(.BUFGCE_DIVIDE(8)) u_clk_div(
        .I(clk_input),.CE(1'b1),.CLR(1'b0),.O(clk));
`endif
    (* ASYNC_REG="TRUE" *) reg [1:0] reset_sync=2'b11;
    reg [7:0] por=8'hff;
    always @(posedge clk) begin
        reset_sync<={reset_sync[0],CPU_RESET};
        if(por!=0) por<=por-1'b1;
    end
    wire rst=reset_sync[1] || por!=0;
    localparam [2:0] COMMAND=0,ACCEPT=1,INPUTS=2,WAIT_DONE=3,CHECK=4,PASS=5,FAIL=6;
    reg [2:0] state;
    reg [5:0] phase;
    reg [3:0] index;
    reg [23:0] watchdog;
    reg [25:0] heartbeat;
    wire cmd_ready,busy,done,error;
    wire in0_ready,in1_ready,out0_valid,out1_valid;
    wire [31:0] out0_data,out1_data;
    wire cmd_valid=(state==COMMAND);
    wire [31:0] cmd_word=program_word(phase);
    craterlake_kintex_top u_accelerator(
        .clk(clk),.rst(rst),.cmd_valid(cmd_valid),.cmd_ready(cmd_ready),.cmd(cmd_word),
        .ch0_in_valid(state==INPUTS && phase==0),.ch0_in_ready(in0_ready),
        .ch0_in_data({28'd0,index}),
        .ch1_in_valid(state==INPUTS && phase==1),.ch1_in_ready(in1_ready),
        .ch1_in_data(32'd3+({28'd0,index}<<1)),
        .ch0_out_valid(out0_valid),.ch0_out_ready(state==CHECK),.ch0_out_data(out0_data),
        .ch1_out_valid(out1_valid),.ch1_out_ready(1'b0),.ch1_out_data(out1_data),
        .busy(busy),.done(done),.error(error));
    function [31:0] program_word;
        input [5:0] p;
        begin case(p)
        6'd0:program_word=32'h10000000;
        6'd1:program_word=32'h21000000;
        6'd2:program_word=32'h52010000;
        6'd3:program_word=32'h30200000;
        6'd4:program_word=32'h63010000;
        6'd5:program_word=32'h30300000;
        6'd6:program_word=32'h74000000;
        6'd7:program_word=32'h30400000;
        6'd8:program_word=32'h85400000;
        6'd9:program_word=32'h30500000;
        6'd10:program_word=32'h96002800;
        6'd11:program_word=32'h30600000;
        6'd12:program_word=32'ha7010000;
        6'd13:program_word=32'h30700000;
        6'd14:program_word=32'hb8000000;
        6'd15:program_word=32'h30800000;
        6'd16:program_word=32'h09010000;
        6'd17:program_word=32'h30900000;
        6'd18:program_word=32'hca000000;
        6'd19:program_word=32'h30a00000;
        6'd20:program_word=32'hdba00000;
        6'd21:program_word=32'h30b00000;
        6'd22:program_word=32'hec000000;
        6'd23:program_word=32'h30c00000;
        default:program_word=32'hf0000000;
        endcase end
    endfunction
    // Expected values are reference results generated independently using
    // direct modular DFT, the specified permutation, and integer CRT.
    function [31:0] reference_word;
        input [5:0] p;input [3:0] i;
        begin case({p,i})
        10'd48:reference_word=32'd3;
        10'd49:reference_word=32'd6;
        10'd50:reference_word=32'd9;
        10'd51:reference_word=32'd12;
        10'd52:reference_word=32'd15;
        10'd53:reference_word=32'd18;
        10'd54:reference_word=32'd21;
        10'd55:reference_word=32'd24;
        10'd56:reference_word=32'd27;
        10'd57:reference_word=32'd30;
        10'd58:reference_word=32'd33;
        10'd59:reference_word=32'd36;
        10'd60:reference_word=32'd39;
        10'd61:reference_word=32'd42;
        10'd62:reference_word=32'd45;
        10'd63:reference_word=32'd48;
        10'd80:reference_word=32'd0;
        10'd81:reference_word=32'd5;
        10'd82:reference_word=32'd14;
        10'd83:reference_word=32'd27;
        10'd84:reference_word=32'd44;
        10'd85:reference_word=32'd65;
        10'd86:reference_word=32'd90;
        10'd87:reference_word=32'd119;
        10'd88:reference_word=32'd152;
        10'd89:reference_word=32'd189;
        10'd90:reference_word=32'd230;
        10'd91:reference_word=32'd275;
        10'd92:reference_word=32'd324;
        10'd93:reference_word=32'd377;
        10'd94:reference_word=32'd434;
        10'd95:reference_word=32'd495;
        10'd112:reference_word=32'd3849;
        10'd113:reference_word=32'd3079;
        10'd114:reference_word=32'd3025;
        10'd115:reference_word=32'd11343;
        10'd116:reference_word=32'd1436;
        10'd117:reference_word=32'd2784;
        10'd118:reference_word=32'd11528;
        10'd119:reference_word=32'd11662;
        10'd120:reference_word=32'd3800;
        10'd121:reference_word=32'd9992;
        10'd122:reference_word=32'd9181;
        10'd123:reference_word=32'd9401;
        10'd124:reference_word=32'd11650;
        10'd125:reference_word=32'd9424;
        10'd126:reference_word=32'd1031;
        10'd127:reference_word=32'd7416;
        10'd144:reference_word=32'd0;
        10'd145:reference_word=32'd1;
        10'd146:reference_word=32'd2;
        10'd147:reference_word=32'd3;
        10'd148:reference_word=32'd4;
        10'd149:reference_word=32'd5;
        10'd150:reference_word=32'd6;
        10'd151:reference_word=32'd7;
        10'd152:reference_word=32'd8;
        10'd153:reference_word=32'd9;
        10'd154:reference_word=32'd10;
        10'd155:reference_word=32'd11;
        10'd156:reference_word=32'd12;
        10'd157:reference_word=32'd13;
        10'd158:reference_word=32'd14;
        10'd159:reference_word=32'd15;
        10'd176:reference_word=32'd0;
        10'd177:reference_word=32'd13;
        10'd178:reference_word=32'd12279;
        10'd179:reference_word=32'd7;
        10'd180:reference_word=32'd12285;
        10'd181:reference_word=32'd1;
        10'd182:reference_word=32'd14;
        10'd183:reference_word=32'd12278;
        10'd184:reference_word=32'd8;
        10'd185:reference_word=32'd12284;
        10'd186:reference_word=32'd2;
        10'd187:reference_word=32'd15;
        10'd188:reference_word=32'd12277;
        10'd189:reference_word=32'd9;
        10'd190:reference_word=32'd12283;
        10'd191:reference_word=32'd3;
        10'd208:reference_word=32'd391;
        10'd209:reference_word=32'd1072;
        10'd210:reference_word=32'd104;
        10'd211:reference_word=32'd785;
        10'd212:reference_word=32'd1466;
        10'd213:reference_word=32'd498;
        10'd214:reference_word=32'd1179;
        10'd215:reference_word=32'd211;
        10'd216:reference_word=32'd892;
        10'd217:reference_word=32'd1573;
        10'd218:reference_word=32'd605;
        10'd219:reference_word=32'd1286;
        10'd220:reference_word=32'd318;
        10'd221:reference_word=32'd999;
        10'd222:reference_word=32'd31;
        10'd223:reference_word=32'd712;
        10'd240:reference_word=32'd0;
        10'd241:reference_word=32'd4;
        10'd242:reference_word=32'd8;
        10'd243:reference_word=32'd12;
        10'd244:reference_word=32'd1;
        10'd245:reference_word=32'd5;
        10'd246:reference_word=32'd9;
        10'd247:reference_word=32'd13;
        10'd248:reference_word=32'd2;
        10'd249:reference_word=32'd6;
        10'd250:reference_word=32'd10;
        10'd251:reference_word=32'd14;
        10'd252:reference_word=32'd3;
        10'd253:reference_word=32'd7;
        10'd254:reference_word=32'd11;
        10'd255:reference_word=32'd15;
        10'd272:reference_word=32'd0;
        10'd273:reference_word=32'd6;
        10'd274:reference_word=32'd16;
        10'd275:reference_word=32'd30;
        10'd276:reference_word=32'd48;
        10'd277:reference_word=32'd70;
        10'd278:reference_word=32'd96;
        10'd279:reference_word=32'd126;
        10'd280:reference_word=32'd160;
        10'd281:reference_word=32'd198;
        10'd282:reference_word=32'd240;
        10'd283:reference_word=32'd286;
        10'd284:reference_word=32'd336;
        10'd285:reference_word=32'd390;
        10'd286:reference_word=32'd448;
        10'd287:reference_word=32'd510;
        10'd304:reference_word=32'd3849;
        10'd305:reference_word=32'd3079;
        10'd306:reference_word=32'd3025;
        10'd307:reference_word=32'd11343;
        10'd308:reference_word=32'd1436;
        10'd309:reference_word=32'd2784;
        10'd310:reference_word=32'd11528;
        10'd311:reference_word=32'd11662;
        10'd312:reference_word=32'd3800;
        10'd313:reference_word=32'd9992;
        10'd314:reference_word=32'd9181;
        10'd315:reference_word=32'd9401;
        10'd316:reference_word=32'd11650;
        10'd317:reference_word=32'd9424;
        10'd318:reference_word=32'd1031;
        10'd319:reference_word=32'd7416;
        10'd336:reference_word=32'd0;
        10'd337:reference_word=32'd1;
        10'd338:reference_word=32'd2;
        10'd339:reference_word=32'd3;
        10'd340:reference_word=32'd4;
        10'd341:reference_word=32'd5;
        10'd342:reference_word=32'd6;
        10'd343:reference_word=32'd7;
        10'd344:reference_word=32'd8;
        10'd345:reference_word=32'd9;
        10'd346:reference_word=32'd10;
        10'd347:reference_word=32'd11;
        10'd348:reference_word=32'd12;
        10'd349:reference_word=32'd13;
        10'd350:reference_word=32'd14;
        10'd351:reference_word=32'd15;
        10'd368:reference_word=32'd11;
        10'd369:reference_word=32'd8322;
        10'd370:reference_word=32'd3902;
        10'd371:reference_word=32'd6025;
        10'd372:reference_word=32'd11612;
        10'd373:reference_word=32'd7897;
        10'd374:reference_word=32'd6675;
        10'd375:reference_word=32'd559;
        10'd376:reference_word=32'd9142;
        10'd377:reference_word=32'd5255;
        10'd378:reference_word=32'd1586;
        10'd379:reference_word=32'd3070;
        10'd380:reference_word=32'd10184;
        10'd381:reference_word=32'd7834;
        10'd382:reference_word=32'd9256;
        10'd383:reference_word=32'd431;
        default:reference_word=32'hffffffff;
        endcase end
    endfunction
    always @(posedge clk) begin
        if(rst) begin state<=COMMAND;phase<=0;index<=0;watchdog<=0;heartbeat<=0;end
        else begin
            heartbeat<=heartbeat+1'b1;
            if(state!=PASS && state!=FAIL) begin
                watchdog<=watchdog+1'b1;
                if(&watchdog) state<=FAIL;
                else case(state)
                COMMAND:if(cmd_ready) begin index<=0;state<=ACCEPT;end
                ACCEPT:if(phase<2) state<=INPUTS;
                       else if(phase[0]) state<=CHECK;
                       else state<=WAIT_DONE;
                INPUTS:if((phase==0 && in0_ready)||(phase==1 && in1_ready)) begin
                    if(index==15) state<=WAIT_DONE;else index<=index+1'b1;
                end
                CHECK:if(out0_valid) begin
                    if(out0_data!=reference_word(phase,index)) state<=FAIL;
                    else if(index==15) state<=WAIT_DONE;
                    else index<=index+1'b1;
                end
                WAIT_DONE:if(done) begin
                    if(error) state<=FAIL;
                    else if(phase==6'd23) state<=PASS;
                    else begin phase<=phase+1'b1;state<=COMMAND;end
                end
                default:state<=FAIL;
                endcase
            end
        end
    end
    assign GPIO_LED={phase[3:0],heartbeat[24],(state!=PASS && state!=FAIL),
                     (state==FAIL),(state==PASS)};
endmodule
`default_nettype wire
