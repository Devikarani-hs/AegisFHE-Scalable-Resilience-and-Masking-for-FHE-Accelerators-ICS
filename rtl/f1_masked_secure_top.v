`timescale 1ns/1ps
`default_nettype none
module f1_masked_secure_top(
    input  wire        clk, rst,
    input  wire        cmd_valid, output wire cmd_ready, input wire [31:0] cmd,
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
    localparam IDLE=4'd0, DMA_LOAD=4'd1, DMA_RD=4'd2, DMA_OUT=4'd3,
               GET_A=4'd4, LATCH_A=4'd5, GET_B=4'd6, DOM_S1=4'd7, ARITH_WRITE=4'd8;
    localparam LOAD0=4'd1, LOAD1=4'd2, STORE0=4'd3, STORE1=4'd4, VADD=4'd5, VMUL=4'd6;

    reg [3:0] state, op_q, dst_q, src0_q, src1_q, idx;

    // Independent fresh mask PRNGs for input sharing and DOM cross-product blinding
    wire [13:0] mask_in, mask_dom;
    zq_mask_prng #(.SEED(32'hA1B2_C3D4)) u_prng_in (.clk(clk), .rst(rst), .mask_q(mask_in));
    zq_mask_prng #(.SEED(32'h5E6F_7081)) u_prng_dom(.clk(clk), .rst(rst), .mask_q(mask_dom));

    // Dual-share 16x16 scratchpad (Share 0 and Share 1)
    wire        sp_rd_en = (state==DMA_RD || state==GET_A || state==GET_B);
    wire [3:0]  rd_bank  = (state==GET_B) ? src1_q : src0_q;
    wire [7:0]  sp_rd_addr = {rd_bank, idx};
    wire [7:0]  sp_wr_addr = {dst_q, idx};
    wire [31:0] sp_rd_s0, sp_rd_s1;

    wire dma_in_valid, dma_in_ready, dma_out_valid, dma_out_ready;
    wire [31:0] dma_in_data;
    wire ch_sel1 = (op_q==LOAD1 || op_q==STORE1);

    wire [13:0] load_s0 = mask_in;
    wire [13:0] load_s1;
    zq_sub14 u_split(.a(dma_in_data[13:0]), .b(mask_in), .y(load_s1));

    // Reconstruct unmasked output only at STORE boundary
    wire [13:0] store_unmasked;
    zq_add14 u_reconst(.a(sp_rd_s0[13:0]), .b(sp_rd_s1[13:0]), .y(store_unmasked));

    reg [13:0] a0_buf, a1_buf;
    wire [13:0] vadd_s0, vadd_s1, sh_vadd_s0, sh_vadd_s1;
    wire [13:0] dom_c0, dom_c1, sh_dom_c0, sh_dom_c1;

    zq_add14 u_add0(.a(a0_buf), .b(sp_rd_s0[13:0]), .y(vadd_s0));
    zq_add14 u_add1(.a(a1_buf), .b(sp_rd_s1[13:0]), .y(vadd_s1));
    (* DONT_TOUCH = "TRUE" *) zq_add14 u_sh_add0(.a(a0_buf), .b(sp_rd_s0[13:0]), .y(sh_vadd_s0));
    (* DONT_TOUCH = "TRUE" *) zq_add14 u_sh_add1(.a(a1_buf), .b(sp_rd_s1[13:0]), .y(sh_vadd_s1));

    zq_dom_mul u_dom_mul(
        .clk(clk), .rst(rst), .en(state==DOM_S1),
        .a0(a0_buf), .a1(a1_buf), .b0(sp_rd_s0[13:0]), .b1(sp_rd_s1[13:0]),
        .z(mask_dom), .c0(dom_c0), .c1(dom_c1)
    );
    (* DONT_TOUCH = "TRUE" *) zq_dom_mul u_sh_dom_mul(
        .clk(clk), .rst(rst), .en(state==DOM_S1),
        .a0(a0_buf), .a1(a1_buf), .b0(sp_rd_s0[13:0]), .b1(sp_rd_s1[13:0]),
        .z(mask_dom), .c0(sh_dom_c0), .c1(sh_dom_c1)
    );

    wire [13:0] fu_s0 = (op_q==VADD) ? vadd_s0 : dom_c0;
    wire [13:0] fu_s1 = (op_q==VADD) ? vadd_s1 : dom_c1;
    wire [31:0] wr_s0_raw = (state==DMA_LOAD) ? {18'd0, load_s0} : {18'd0, fu_s0};
    wire [31:0] wr_s1_raw = (state==DMA_LOAD) ? {18'd0, load_s1} : {18'd0, fu_s1};

    // Masked-domain DMR + dual-share range check (never unmasks!)
    wire dmr_err = (state==ARITH_WRITE) &&
                   (((op_q==VADD) && ((fu_s0 != sh_vadd_s0) || (fu_s1 != sh_vadd_s1))) ||
                    ((op_q==VMUL) && ((fu_s0 != sh_dom_c0)  || (fu_s1 != sh_dom_c1))));
    wire s1_range_err = ((state==DMA_LOAD && dma_in_valid) || (state==ARITH_WRITE)) &&
                        (wr_s1_raw >= 32'd12289);

    wire valid_wr_state = (state==DMA_LOAD) || (state==ARITH_WRITE);
    wire sp_wr_en_raw   = ((state==DMA_LOAD) && dma_in_valid && dma_in_ready) || (state==ARITH_WRITE);

    (* DONT_TOUCH = "TRUE" *) wire sp_wr_en_p, sp_wr_en_n;
    wire [31:0] sp_wr_s0_safe;
    wire sp_wr_en_dual = sp_wr_en_p && !sp_wr_en_n;
    wire [31:0] sp_wr_s1_safe = sp_wr_en_dual ? wr_s1_raw : 32'd0;

    (* DONT_TOUCH = "TRUE" *) fhe_trust_hypervisor #(
        .MAX_STATE(4'd8),
        .DEVICE_SECRET(64'hF1AD_2026_D1CE_0011)
    ) u_hypervisor (
        .clk(clk), .rst(rst),
        .cmd_fire((state==IDLE) && cmd_valid && !safe_lockout), .cmd(cmd),
        .state(state), .idx(idx), .idx_step(4'd1),
        .valid_wr_state(valid_wr_state),
        .wr_en_raw(sp_wr_en_raw), .wr_data_raw(wr_s0_raw),
        .alg_fault(dmr_err || s1_range_err), .bypass_range_chk(1'b0),
        .wr_en_p(sp_wr_en_p), .wr_en_n(sp_wr_en_n), .wr_data_safe(sp_wr_s0_safe),
        .trust_score(trust_score), .trust_flags(trust_flags), .trust_mode(trust_mode),
        .safe_lockout(safe_lockout), .attest_digest(attest_digest),
        .switching_activity(switching_activity)
    );

    f1_scratchpad_16x16 u_spad_s0(
        .clk(clk), .rd_en(sp_rd_en), .rd_addr(sp_rd_addr), .rd_data(sp_rd_s0),
        .wr_en(sp_wr_en_dual), .wr_addr(sp_wr_addr), .wr_data(sp_wr_s0_safe));
    f1_scratchpad_16x16 u_spad_s1(
        .clk(clk), .rd_en(sp_rd_en), .rd_addr(sp_rd_addr), .rd_data(sp_rd_s1),
        .wr_en(sp_wr_en_dual), .wr_addr(sp_wr_addr), .wr_data(sp_wr_s1_safe));

    wire ch0_out_v_raw, ch1_out_v_raw;
    assign cmd_ready     = (state==IDLE) && !safe_lockout;
    assign busy          = (state!=IDLE);
    assign dma_in_ready  = (state==DMA_LOAD);
    assign dma_out_valid = (state==DMA_OUT) && !safe_lockout;
    assign ch0_out_valid = ch0_out_v_raw && !safe_lockout;
    assign ch1_out_valid = ch1_out_v_raw && !safe_lockout;

    f1_dma_mux u_dma(
        .load_active(state==DMA_LOAD), .store_active(state==DMA_OUT), .select_ch1(ch_sel1),
        .ch0_in_valid(ch0_in_valid), .ch0_in_ready(ch0_in_ready), .ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid), .ch1_in_ready(ch1_in_ready), .ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_v_raw), .ch0_out_ready(ch0_out_ready), .ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_v_raw), .ch1_out_ready(ch1_out_ready), .ch1_out_data(ch1_out_data),
        .dma_in_valid(dma_in_valid), .dma_in_ready(dma_in_ready), .dma_in_data(dma_in_data),
        .dma_out_valid(dma_out_valid), .dma_out_ready(dma_out_ready), .dma_out_data({18'd0, store_unmasked}));

    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; op_q<=0; dst_q<=0; src0_q<=0; src1_q<=0;
            idx<=0; done<=0; error<=0; a0_buf<=0; a1_buf<=0;
        end else begin
            done<=0; error<=0;
            if (state==LATCH_A) begin a0_buf <= sp_rd_s0[13:0]; a1_buf <= sp_rd_s1[13:0]; end
            case (state)
            IDLE: if (cmd_valid && !safe_lockout) begin
                op_q<=cmd[31:28]; dst_q<=cmd[27:24]; src0_q<=cmd[23:20]; src1_q<=cmd[19:16]; idx<=0;
                case (cmd[31:28])
                LOAD0, LOAD1:   state<=DMA_LOAD;
                STORE0, STORE1: state<=DMA_RD;
                VADD, VMUL:     state<=GET_A;
                default: begin state<=IDLE; done<=1; error<=1; end
                endcase
            end
            DMA_LOAD: if (dma_in_valid) begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end else idx<=idx+1'b1;
            end
            DMA_RD:  state<=DMA_OUT;
            DMA_OUT: if (dma_out_ready) begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end
                else begin idx<=idx+1'b1; state<=DMA_RD; end
            end
            GET_A:   state<=LATCH_A;
            LATCH_A: state<=GET_B;
            GET_B:   state<=DOM_S1;
            DOM_S1:  state<=ARITH_WRITE;
            ARITH_WRITE: begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end
                else begin idx<=idx+1'b1; state<=GET_A; end
            end
            default: state<=IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
