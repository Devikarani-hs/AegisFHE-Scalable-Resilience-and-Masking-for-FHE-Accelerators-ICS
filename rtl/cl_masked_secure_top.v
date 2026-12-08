`timescale 1ns/1ps
`default_nettype none
module cl_masked_secure_top(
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
    output wire [63:0] attest_digest,
    output wire [7:0]  switching_activity
);
    localparam [3:0] IDLE=0, LOAD=1, STORE=2, FETCH=3, DOM_S1=4, EXEC=5, WRITE=6;

    reg [3:0]  state, op, dst, src0, src1, src2, index;
    reg [13:0] rf_s0[0:255], rf_s1[0:255];
    reg [13:0] a0[0:3], a1[0:3], b0[0:3], b1[0:3], c0[0:3], c1[0:3];
    reg [13:0] res_s0[0:3], res_s1[0:3];

    wire [13:0] mask_in;
    wire [13:0] mask_dom[0:3];
    zq_mask_prng #(.SEED(32'hC100_1111)) u_prng_in(.clk(clk), .rst(rst), .mask_q(mask_in));
    zq_mask_prng #(.SEED(32'hC100_2222)) u_prng_d0(.clk(clk), .rst(rst), .mask_q(mask_dom[0]));
    zq_mask_prng #(.SEED(32'hC100_3333)) u_prng_d1(.clk(clk), .rst(rst), .mask_q(mask_dom[1]));
    zq_mask_prng #(.SEED(32'hC100_4444)) u_prng_d2(.clk(clk), .rst(rst), .mask_q(mask_dom[2]));
    zq_mask_prng #(.SEED(32'hC100_5555)) u_prng_d3(.clk(clk), .rst(rst), .mask_q(mask_dom[3]));

    wire [13:0] add_s0[0:3], add_s1[0:3];
    wire [13:0] mul_s0[0:3], mul_s1[0:3], sh_mul_s0[0:3], sh_mul_s1[0:3];
    wire [13:0] chn_s0[0:3], chn_s1[0:3], sh_chn_s0[0:3], sh_chn_s1[0:3];
    wire [3:0]  dmr_lane_err, range_lane_err;

    genvar lane;
    generate for (lane = 0; lane < 4; lane = lane + 1) begin: SIMD
        zq_add14 u_add0(.a(a0[lane]), .b(b0[lane]), .y(add_s0[lane]));
        zq_add14 u_add1(.a(a1[lane]), .b(b1[lane]), .y(add_s1[lane]));

        zq_dom_mul u_mul(
            .clk(clk), .rst(rst), .en(state==DOM_S1),
            .a0(a0[lane]), .a1(a1[lane]), .b0(b0[lane]), .b1(b1[lane]),
            .z(mask_dom[lane]), .c0(mul_s0[lane]), .c1(mul_s1[lane])
        );
        (* DONT_TOUCH = "TRUE" *) zq_dom_mul u_sh_mul(
            .clk(clk), .rst(rst), .en(state==DOM_S1),
            .a0(a0[lane]), .a1(a1[lane]), .b0(b0[lane]), .b1(b1[lane]),
            .z(mask_dom[lane]), .c0(sh_mul_s0[lane]), .c1(sh_mul_s1[lane])
        );

        zq_add14 u_chn0(.a(mul_s0[lane]), .b(c0[lane]), .y(chn_s0[lane]));
        zq_add14 u_chn1(.a(mul_s1[lane]), .b(c1[lane]), .y(chn_s1[lane]));
        (* DONT_TOUCH = "TRUE" *) zq_add14 u_sh_chn0(.a(sh_mul_s0[lane]), .b(c0[lane]), .y(sh_chn_s0[lane]));
        (* DONT_TOUCH = "TRUE" *) zq_add14 u_sh_chn1(.a(sh_mul_s1[lane]), .b(c1[lane]), .y(sh_chn_s1[lane]));

        assign dmr_lane_err[lane] = (state==WRITE) && (
            ((op==4'd6) && ((res_s0[lane] != sh_mul_s0[lane]) || (res_s1[lane] != sh_mul_s1[lane]))) ||
            ((op==4'd0) && ((res_s0[lane] != sh_chn_s0[lane]) || (res_s1[lane] != sh_chn_s1[lane])))
        );
        assign range_lane_err[lane] = (state==WRITE) && ((res_s0[lane] >= 14'd12289) || (res_s1[lane] >= 14'd12289));
    end endgenerate

    wire [13:0] load_raw = (op==4'd1) ? ch0_in_data[13:0] : ch1_in_data[13:0];
    wire [13:0] load_s0  = mask_in;
    wire [13:0] load_s1;
    zq_sub14 u_split(.a(load_raw), .b(mask_in), .y(load_s1));

    wire [13:0] store_unmasked;
    zq_add14 u_reconst(.a(rf_s0[{src0, index}]), .b(rf_s1[{src0, index}]), .y(store_unmasked));

    assign cmd_ready     = (state==IDLE) && !rst && !safe_lockout;
    assign busy          = (state!=IDLE);
    assign ch0_in_ready  = (state==LOAD && op==4'd1) && !rst;
    assign ch1_in_ready  = (state==LOAD && op==4'd2) && !rst;
    assign ch0_out_valid = (state==STORE && op==4'd3) && !rst && !safe_lockout;
    assign ch1_out_valid = (state==STORE && op==4'd4) && !rst && !safe_lockout;
    assign ch0_out_data  = {18'd0, store_unmasked};
    assign ch1_out_data  = {18'd0, store_unmasked};

    wire load_fire  = (op==4'd1) ? (ch0_in_valid && ch0_in_ready)   : (ch1_in_valid && ch1_in_ready);
    wire store_fire = (op==4'd3) ? (ch0_out_valid && ch0_out_ready) : (ch1_out_valid && ch1_out_ready);

    wire valid_wr_state = (state==LOAD) || (state==WRITE);
    wire rf_wr_en_raw   = ((state==LOAD) && load_fire) || (state==WRITE);
    wire [31:0] rf_wr_data_raw = (state==LOAD) ? {18'd0, load_s0} : {18'd0, res_s0[0]};
    wire [3:0]  idx_step = (state==FETCH || state==DOM_S1 || state==EXEC || state==WRITE) ? 4'd4 : 4'd1;

    (* DONT_TOUCH = "TRUE" *) wire rf_wr_en_p, rf_wr_en_n;
    wire [31:0] rf_wr_data_safe;
    wire rf_wr_en_dual = rf_wr_en_p && !rf_wr_en_n;

    (* DONT_TOUCH = "TRUE" *) fhe_trust_hypervisor #(
        .MAX_STATE(4'd6),
        .DEVICE_SECRET(64'hC1AD_2026_D1CE_0022)
    ) u_hypervisor (
        .clk(clk), .rst(rst),
        .cmd_fire((state==IDLE) && cmd_valid && !safe_lockout), .cmd(cmd),
        .state(state), .idx(index), .idx_step(idx_step),
        .valid_wr_state(valid_wr_state),
        .wr_en_raw(rf_wr_en_raw), .wr_data_raw(rf_wr_data_raw),
        .alg_fault((|dmr_lane_err) || (|range_lane_err)), .bypass_range_chk(1'b0),
        .wr_en_p(rf_wr_en_p), .wr_en_n(rf_wr_en_n), .wr_data_safe(rf_wr_data_safe),
        .trust_score(trust_score), .trust_flags(trust_flags), .trust_mode(trust_mode),
        .safe_lockout(safe_lockout), .attest_digest(attest_digest),
        .switching_activity(switching_activity)
    );

    integer j;
    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; op<=0; dst<=0; src0<=0; src1<=0; src2<=0; index<=0; done<=0; error<=0;
            for (j=0; j<4; j=j+1) begin
                a0[j]<=0; a1[j]<=0; b0[j]<=0; b1[j]<=0; c0[j]<=0; c1[j]<=0;
                res_s0[j]<=0; res_s1[j]<=0;
            end
        end else begin
            done<=0; error<=0;
            case (state)
            IDLE: if (cmd_valid && !safe_lockout) begin
                op<=cmd[31:28]; dst<=cmd[27:24]; src0<=cmd[23:20];
                src1<=cmd[19:16]; src2<=cmd[15:12]; index<=0;
                case (cmd[31:28])
                1,2:     state<=LOAD;
                3,4:     state<=STORE;
                0,5,6:   state<=FETCH;
                default: begin done<=1; error<=1; end
                endcase
            end
            LOAD: if (load_fire) begin
                if (rf_wr_en_dual) begin
                    rf_s0[{dst, index}] <= rf_wr_data_safe[13:0];
                    rf_s1[{dst, index}] <= load_s1;
                end
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            STORE: if (store_fire) begin
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            FETCH: begin
                a0[0]<=rf_s0[{src0,index[3:2],2'd0}]; a1[0]<=rf_s1[{src0,index[3:2],2'd0}];
                b0[0]<=rf_s0[{src1,index[3:2],2'd0}]; b1[0]<=rf_s1[{src1,index[3:2],2'd0}];
                c0[0]<=rf_s0[{src2,index[3:2],2'd0}]; c1[0]<=rf_s1[{src2,index[3:2],2'd0}];
                a0[1]<=rf_s0[{src0,index[3:2],2'd1}]; a1[1]<=rf_s1[{src0,index[3:2],2'd1}];
                b0[1]<=rf_s0[{src1,index[3:2],2'd1}]; b1[1]<=rf_s1[{src1,index[3:2],2'd1}];
                c0[1]<=rf_s0[{src2,index[3:2],2'd1}]; c1[1]<=rf_s1[{src2,index[3:2],2'd1}];
                a0[2]<=rf_s0[{src0,index[3:2],2'd2}]; a1[2]<=rf_s1[{src0,index[3:2],2'd2}];
                b0[2]<=rf_s0[{src1,index[3:2],2'd2}]; b1[2]<=rf_s1[{src1,index[3:2],2'd2}];
                c0[2]<=rf_s0[{src2,index[3:2],2'd2}]; c1[2]<=rf_s1[{src2,index[3:2],2'd2}];
                a0[3]<=rf_s0[{src0,index[3:2],2'd3}]; a1[3]<=rf_s1[{src0,index[3:2],2'd3}];
                b0[3]<=rf_s0[{src1,index[3:2],2'd3}]; b1[3]<=rf_s1[{src1,index[3:2],2'd3}];
                c0[3]<=rf_s0[{src2,index[3:2],2'd3}]; c1[3]<=rf_s1[{src2,index[3:2],2'd3}];
                state<=DOM_S1;
            end
            DOM_S1: state<=EXEC;
            EXEC: begin
                for (j=0; j<4; j=j+1) begin
                    case (op)
                    4'd0: begin res_s0[j]<=chn_s0[j]; res_s1[j]<=chn_s1[j]; end
                    4'd5: begin res_s0[j]<=add_s0[j]; res_s1[j]<=add_s1[j]; end
                    4'd6: begin res_s0[j]<=mul_s0[j]; res_s1[j]<=mul_s1[j]; end
                    default: begin res_s0[j]<=0; res_s1[j]<=0; end
                    endcase
                end
                state<=WRITE;
            end
            WRITE: begin
                if (rf_wr_en_dual) begin
                    rf_s0[{dst,index[3:2],2'd0}] <= res_s0[0]; rf_s1[{dst,index[3:2],2'd0}] <= res_s1[0];
                    rf_s0[{dst,index[3:2],2'd1}] <= res_s0[1]; rf_s1[{dst,index[3:2],2'd1}] <= res_s1[1];
                    rf_s0[{dst,index[3:2],2'd2}] <= res_s0[2]; rf_s1[{dst,index[3:2],2'd2}] <= res_s1[2];
                    rf_s0[{dst,index[3:2],2'd3}] <= res_s0[3]; rf_s1[{dst,index[3:2],2'd3}] <= res_s1[3];
                end
                if (index==4'd12) begin state<=IDLE; done<=1; end
                else begin index<=index+4'd4; state<=FETCH; end
            end
            default: begin state<=IDLE; done<=1; error<=1; end
            endcase
        end
    end
endmodule
`default_nettype wire
