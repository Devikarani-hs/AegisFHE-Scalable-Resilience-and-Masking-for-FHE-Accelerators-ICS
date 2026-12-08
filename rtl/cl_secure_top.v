`timescale 1ns/1ps
`default_nettype none
module cl_secure_top(
    input  wire        clk, rst, cmd_valid, output wire cmd_ready, input wire [31:0] cmd,
    input  wire        ch0_in_valid, output wire ch0_in_ready, input wire [31:0] ch0_in_data,
    input  wire        ch1_in_valid, output wire ch1_in_ready, input wire [31:0] ch1_in_data,
    output wire        ch0_out_valid, input wire ch0_out_ready, output wire [31:0] ch0_out_data,
    output wire        ch1_out_valid, input wire ch1_out_ready, output wire [31:0] ch1_out_data,
    output wire        busy, output reg done, output reg error,
    output wire [7:0]  trust_score,
    output wire [3:0]  trust_flags,
    output wire [1:0]  trust_mode,
    output wire        safe_lockout,
    output wire        dmr_ntt_active,
    output wire [63:0] attest_digest,
    output wire [7:0]  switching_activity
);
    localparam [3:0] IDLE=0, LOAD=1, STORE=2, FETCH=3, EXEC=4, WRITE=5,
                     FU_START=6, FU_INPUT=7, FU_OUTPUT=8, TRANS_WRITE=9, HINT=10;

    reg [3:0]  state, op, dst, src0, src1, src2, index;
    reg [4:0]  k;
    reg        dmr_ntt_q;
    reg [31:0] rf[0:255];
    reg [31:0] a[0:3], b[0:3], c[0:3], result[0:3];
    wire [31:0] add_y[0:3], mul_y[0:3], chain_y[0:3], crb_y[0:3];
    wire [31:0] sh_mul_y[0:3], sh_chain_y[0:3];
    wire [3:0]  chain_dmr_lane_err, crb_inv_lane_err, simd_range_lane_err;
    reg [511:0] transpose_input;
    wire [511:0] transpose_output;
    reg [31:0] seed;
    wire [31:0] rng1 = seed ^ (seed << 13);
    wire [31:0] rng2 = rng1 ^ (rng1 >> 17);
    wire [31:0] rng3 = rng2 ^ (rng2 << 5);

    genvar lane;
    generate for (lane=0; lane<4; lane=lane+1) begin: SIMD
        cl_mod_add   u_add(a[lane], b[lane], add_y[lane]);
        cl_mod_mul   u_mul(a[lane], b[lane], mul_y[lane]);
        cl_mod_add   u_chain(mul_y[lane], c[lane], chain_y[lane]);
        cl_crb_small u_crb(a[lane], b[lane], crb_y[lane]);

        // Shadow DMR for chained multiply-add (catches silent inter-FU faults)
        (* DONT_TOUCH = "TRUE" *) cl_mod_mul   u_sh_mul(a[lane], b[lane], sh_mul_y[lane]);
        (* DONT_TOUCH = "TRUE" *) cl_mod_add   u_sh_chain(sh_mul_y[lane], c[lane], sh_chain_y[lane]);
        assign chain_dmr_lane_err[lane] = (state==WRITE) && (op==4'd0) && (result[lane] != sh_chain_y[lane]);

        // Exact CRT residue invariant check: y mod 17 == r17 and y mod 97 == r97
        assign crb_inv_lane_err[lane]   = (state==WRITE) && (op==4'd10) &&
                                          (((result[lane] % 32'd17) != {27'd0, a[lane][4:0]}) ||
                                           ((result[lane] % 32'd97) != {25'd0, b[lane][6:0]}));

        assign simd_range_lane_err[lane] = (state==WRITE) && (result[lane] >= 32'd12289);
    end endgenerate

    cl_transpose4x4 u_transpose(transpose_input, transpose_output);

    wire is_ntt_op   = (op==4'd7 || op==4'd8 || op==4'd12 || op==4'd13);
    wire ntt_inv     = (op==4'd8 || op==4'd13);
    wire select_ntt1 = (op==4'd12 || op==4'd13);
    wire select_auto = (op==4'd9);
    assign dmr_ntt_active = dmr_ntt_q && is_ntt_op;

    // Adaptive Dual-NTT Lockstep: when dmr_ntt_q=1, BOTH u_ntt0 and u_ntt1 execute in tandem
    wire run_ntt0 = is_ntt_op && (dmr_ntt_q || !select_ntt1);
    wire run_ntt1 = is_ntt_op && (dmr_ntt_q ||  select_ntt1);

    wire in0_ready, in1_ready, ina_ready, out0_valid, out1_valid, outa_valid;
    wire [31:0] out0_data, out1_data, outa_data;
    wire unused_done0, unused_done1, unused_donea;
    wire [31:0] fu_input     = rf[{src0, index}];
    wire        fu_in_ready  = select_auto ? ina_ready :
                               (dmr_ntt_q ? (in0_ready && in1_ready) : (select_ntt1 ? in1_ready : in0_ready));
    wire        fu_out_valid = select_auto ? outa_valid :
                               (dmr_ntt_q ? (out0_valid && out1_valid) : (select_ntt1 ? out1_valid : out0_valid));
    wire [31:0] fu_output    = select_auto ? outa_data : (select_ntt1 ? out1_data : out0_data);

    cl_negacyclic_ntt16 u_ntt0(
        .clk(clk), .rst(rst), .start(state==FU_START && run_ntt0), .inverse(ntt_inv),
        .in_valid(state==FU_INPUT && run_ntt0), .in_ready(in0_ready), .in_data(fu_input),
        .out_valid(out0_valid), .out_ready(state==FU_OUTPUT && run_ntt0),
        .out_data(out0_data), .done(unused_done0));
    cl_negacyclic_ntt16 u_ntt1(
        .clk(clk), .rst(rst), .start(state==FU_START && run_ntt1), .inverse(ntt_inv),
        .in_valid(state==FU_INPUT && run_ntt1), .in_ready(in1_ready), .in_data(fu_input),
        .out_valid(out1_valid), .out_ready(state==FU_OUTPUT && run_ntt1),
        .out_data(out1_data), .done(unused_done1));
    cl_automorphism16 u_auto(
        .clk(clk), .rst(rst), .start(state==FU_START && select_auto), .k(k),
        .in_valid(state==FU_INPUT && select_auto), .in_ready(ina_ready), .in_data(fu_input),
        .out_valid(outa_valid), .out_ready(state==FU_OUTPUT && select_auto),
        .out_data(outa_data), .done(unused_donea));

    wire ntt_dmr_err = dmr_ntt_active && (state==FU_OUTPUT) && out0_valid && out1_valid && (out0_data != out1_data);

    assign cmd_ready     = (state==IDLE) && !rst && !safe_lockout;
    assign busy          = (state!=IDLE);
    assign ch0_in_ready  = (state==LOAD && op==4'd1) && !rst;
    assign ch1_in_ready  = (state==LOAD && op==4'd2) && !rst;
    assign ch0_out_valid = (state==STORE && op==4'd3) && !rst && !safe_lockout;
    assign ch1_out_valid = (state==STORE && op==4'd4) && !rst && !safe_lockout;
    assign ch0_out_data  = rf[{src0, index}];
    assign ch1_out_data  = rf[{src0, index}];

    wire load_fire  = (op==4'd1) ? (ch0_in_valid && ch0_in_ready)   : (ch1_in_valid && ch1_in_ready);
    wire store_fire = (op==4'd3) ? (ch0_out_valid && ch0_out_ready) : (ch1_out_valid && ch1_out_ready);

    wire valid_wr_state = (state==LOAD) || (state==WRITE) || (state==FU_OUTPUT) ||
                          (state==TRANS_WRITE) || (state==HINT);
    wire rf_wr_en_raw   = ((state==LOAD) && load_fire) || (state==WRITE) ||
                          ((state==FU_OUTPUT) && fu_out_valid) ||
                          (state==TRANS_WRITE) || (state==HINT);
    wire [31:0] rf_wr_data_raw = (state==LOAD)        ? ((op==4'd1) ? ch0_in_data : ch1_in_data) :
                                 (state==WRITE)       ? result[0] :
                                 (state==FU_OUTPUT)   ? fu_output :
                                 (state==TRANS_WRITE) ? transpose_output[31:0] :
                                                        (rng3 % 32'd12289);

    wire [3:0] idx_step = (state==WRITE || state==FETCH || state==EXEC) ? 4'd4 : 4'd1;
    wire cl_alg_fault   = (|chain_dmr_lane_err) || (|crb_inv_lane_err) ||
                          (|simd_range_lane_err) || ntt_dmr_err;

    (* DONT_TOUCH = "TRUE" *) wire rf_wr_en_p, rf_wr_en_n;
    wire [31:0] rf_wr_data_safe;
    wire rf_wr_en_dual = rf_wr_en_p && !rf_wr_en_n;

    (* DONT_TOUCH = "TRUE" *) fhe_trust_hypervisor #(
        .MAX_STATE(4'd10),
        .DEVICE_SECRET(64'hC105_2026_D1CE_0002)
    ) u_hypervisor (
        .clk(clk), .rst(rst),
        .cmd_fire((state==IDLE) && cmd_valid && !safe_lockout), .cmd(cmd),
        .state(state), .idx(index), .idx_step(idx_step),
        .valid_wr_state(valid_wr_state),
        .wr_en_raw(rf_wr_en_raw), .wr_data_raw(rf_wr_data_raw),
        .alg_fault(cl_alg_fault), .bypass_range_chk(1'b0),
        .wr_en_p(rf_wr_en_p), .wr_en_n(rf_wr_en_n), .wr_data_safe(rf_wr_data_safe),
        .trust_score(trust_score), .trust_flags(trust_flags), .trust_mode(trust_mode),
        .safe_lockout(safe_lockout), .attest_digest(attest_digest),
        .switching_activity(switching_activity)
    );

    integer j;
    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; op<=0; dst<=0; src0<=0; src1<=0; src2<=0;
            index<=0; k<=0; seed<=1; done<=0; error<=0; transpose_input<=0; dmr_ntt_q<=0;
            for (j=0; j<4; j=j+1) begin a[j]<=0; b[j]<=0; c[j]<=0; result[j]<=0; end
        end else begin
            done<=0; error<=0;
            case (state)
            IDLE: if (cmd_valid && !safe_lockout) begin
                op<=cmd[31:28]; dst<=cmd[27:24]; src0<=cmd[23:20];
                src1<=cmd[19:16]; src2<=cmd[15:12]; k<=cmd[15:11]; index<=0;
                seed<=(cmd[23:0]==0)?32'd1:{8'd0,cmd[23:0]};
                dmr_ntt_q <= (trust_mode == 2'd1); // Lock adaptive DMR decision for this command
                case (cmd[31:28])
                1,2:         state<=LOAD;
                3,4:         state<=STORE;
                0,5,6,10,11: state<=FETCH;
                7,8,12,13:   state<=FU_START;
                9: if (cmd[11]) state<=FU_START; else begin done<=1; error<=1; end
                14:          state<=HINT;
                default:     begin done<=1; error<=1; end
                endcase
            end
            LOAD: if (load_fire) begin
                if (rf_wr_en_dual) rf[{dst, index}] <= rf_wr_data_safe;
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            STORE: if (store_fire) begin
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            FETCH: begin
                if (op==4'd11) begin
                    for (j=0; j<16; j=j+1) transpose_input[32*j+:32] <= rf[{24'd0,src0,4'b0}+j];
                    state<=TRANS_WRITE;
                end else begin
                    a[0]<=rf[{src0,index[3:2],2'd0}]; b[0]<=rf[{src1,index[3:2],2'd0}]; c[0]<=rf[{src2,index[3:2],2'd0}];
                    a[1]<=rf[{src0,index[3:2],2'd1}]; b[1]<=rf[{src1,index[3:2],2'd1}]; c[1]<=rf[{src2,index[3:2],2'd1}];
                    a[2]<=rf[{src0,index[3:2],2'd2}]; b[2]<=rf[{src1,index[3:2],2'd2}]; c[2]<=rf[{src2,index[3:2],2'd2}];
                    a[3]<=rf[{src0,index[3:2],2'd3}]; b[3]<=rf[{src1,index[3:2],2'd3}]; c[3]<=rf[{src2,index[3:2],2'd3}];
                    state<=EXEC;
                end
            end
            EXEC: begin
                for (j=0; j<4; j=j+1) begin
                    case (op)
                    4'd0:  result[j]<=chain_y[j];
                    4'd5:  result[j]<=add_y[j];
                    4'd6:  result[j]<=mul_y[j];
                    4'd10: result[j]<=crb_y[j];
                    default: result[j]<=0;
                    endcase
                end
                state<=WRITE;
            end
            WRITE: begin
                if (rf_wr_en_dual)
                    for (j=0; j<4; j=j+1) rf[{24'd0,dst,4'b0}+{28'd0,index}+j] <= result[j];
                if (index==4'd12) begin state<=IDLE; done<=1; end
                else begin index<=index+4'd4; state<=FETCH; end
            end
            TRANS_WRITE: begin
                if (rf_wr_en_dual)
                    for (j=0; j<16; j=j+1) rf[{24'd0,dst,4'b0}+j] <= transpose_output[32*j+:32];
                state<=IDLE; done<=1;
            end
            FU_START: state<=FU_INPUT;
            FU_INPUT: if (fu_in_ready) begin
                if (index==4'd15) begin index<=0; state<=FU_OUTPUT; end else index<=index+1'b1;
            end
            FU_OUTPUT: if (fu_out_valid) begin
                if (rf_wr_en_dual) rf[{dst, index}] <= rf_wr_data_safe;
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            HINT: begin
                seed <= rng3;
                if (rf_wr_en_dual) rf[{dst, index}] <= rf_wr_data_safe;
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            default: begin state<=IDLE; done<=1; error<=1; end
            endcase
        end
    end
endmodule
`default_nettype wire
