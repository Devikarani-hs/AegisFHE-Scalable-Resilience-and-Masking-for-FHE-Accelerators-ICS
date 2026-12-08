`timescale 1ns/1ps
`default_nettype none
module f1_secure_top(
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
               GET_A=4'd4, LATCH_A=4'd5, GET_B=4'd6, ARITH_WRITE=4'd7,
               UNIT_START=4'd8, UNIT_READ=4'd9, UNIT_IN=4'd10, UNIT_OUT=4'd11;
    localparam LOAD0=4'd1, LOAD1=4'd2, STORE0=4'd3, STORE1=4'd4,
               VADD=4'd5, VMUL=4'd6, NTT=4'd7, INTT=4'd8, AUTO=4'd9;

    reg [3:0] state, op_q, dst_q, src0_q, src1_q, idx;
    reg [4:0] k_q;
    wire [31:0] sp_rd_data, a_buf, vadd_out, vmul_out;
    wire [31:0] ntt_out_data, auto_out_data, dma_in_data, fu_data;
    wire ntt_in_ready, ntt_out_valid, auto_in_ready, auto_out_valid;
    wire ntt_done, auto_done;
    wire unit_is_ntt    = (op_q==NTT || op_q==INTT);
    wire unit_in_ready  = unit_is_ntt ? ntt_in_ready : auto_in_ready;
    wire unit_out_valid = unit_is_ntt ? ntt_out_valid : auto_out_valid;
    wire dma_in_valid, dma_in_ready, dma_out_valid, dma_out_ready;
    wire ch_sel1        = (op_q==LOAD1 || op_q==STORE1);
    wire [1:0] result_sel = (op_q==VADD) ? 2'd0 : (op_q==VMUL) ? 2'd1 : (unit_is_ntt ? 2'd2 : 2'd3);

    wire sp_rd_en   = (state==DMA_RD || state==GET_A || state==GET_B || state==UNIT_READ);
    wire [3:0] rd_bank = (state==GET_B) ? src1_q : src0_q;
    wire [7:0] sp_rd_addr = {rd_bank, idx};
    wire valid_wr_state   = (state==DMA_LOAD) || (state==ARITH_WRITE) || (state==UNIT_OUT);
    wire sp_wr_en_raw     = ((state==DMA_LOAD) && dma_in_valid && dma_in_ready) ||
                            (state==ARITH_WRITE) || ((state==UNIT_OUT) && unit_out_valid);
    wire [7:0]  sp_wr_addr     = {dst_q, idx};
    wire [31:0] sp_wr_data_raw = (state==DMA_LOAD) ? dma_in_data : fu_data;

    // Shadow DMR for ADD/MUL + L2-norm invariant for AUTO
    wire [31:0] sh_add_y, sh_mul_y;
    (* DONT_TOUCH = "TRUE" *) f1_mod_add u_sh_add(.a(a_buf), .b(sp_rd_data), .y(sh_add_y));
    (* DONT_TOUCH = "TRUE" *) f1_mod_mul u_sh_mul(.a(a_buf), .b(sp_rd_data), .y(sh_mul_y));
    wire dmr_err = (state==ARITH_WRITE) &&
                   (((op_q==VADD) && (fu_data != sh_add_y)) ||
                    ((op_q==VMUL) && (fu_data != sh_mul_y)));

    reg  [31:0] auto_acc;
    wire [27:0] in_sq_p  = sp_rd_data[13:0] * sp_rd_data[13:0];
    wire [31:0] in_sq_m  = {4'd0, in_sq_p % 28'd12289};
    wire [27:0] out_sq_p = fu_data[13:0] * fu_data[13:0];
    wire [31:0] out_sq_m = {4'd0, out_sq_p % 28'd12289};
    wire [32:0] acc_add  = {1'b0, auto_acc} + {1'b0, in_sq_m};
    wire [31:0] acc_in   = (acc_add >= 33'd12289) ? (acc_add - 33'd12289) : acc_add[31:0];
    wire [31:0] acc_out  = (auto_acc >= out_sq_m) ? (auto_acc - out_sq_m) : (auto_acc + 32'd12289 - out_sq_m);
    wire auto_inv_err    = (state==UNIT_OUT) && unit_out_valid && (op_q==AUTO) &&
                           (idx==4'd15) && (auto_acc != out_sq_m);

    (* DONT_TOUCH = "TRUE" *) wire sp_wr_en_p, sp_wr_en_n;
    wire [31:0] sp_wr_data_safe;
    wire sp_wr_en_dual = sp_wr_en_p && !sp_wr_en_n;

    (* DONT_TOUCH = "TRUE" *) fhe_trust_hypervisor #(
        .MAX_STATE(4'd11),
        .DEVICE_SECRET(64'hF100_2026_D1CE_0001)
    ) u_hypervisor (
        .clk(clk), .rst(rst),
        .cmd_fire((state==IDLE) && cmd_valid), .cmd(cmd),
        .state(state), .idx(idx), .idx_step(4'd1),
        .valid_wr_state(valid_wr_state),
        .wr_en_raw(sp_wr_en_raw), .wr_data_raw(sp_wr_data_raw),
        .alg_fault(dmr_err || auto_inv_err), .bypass_range_chk(1'b0),
        .wr_en_p(sp_wr_en_p), .wr_en_n(sp_wr_en_n), .wr_data_safe(sp_wr_data_safe),
        .trust_score(trust_score), .trust_flags(trust_flags), .trust_mode(trust_mode),
        .safe_lockout(safe_lockout), .attest_digest(attest_digest),
        .switching_activity(switching_activity)
    );

    wire ch0_out_v_raw, ch1_out_v_raw;
    assign cmd_ready     = (state==IDLE) && !safe_lockout;
    assign busy          = (state!=IDLE);
    assign dma_in_ready  = (state==DMA_LOAD);
    assign dma_out_valid = (state==DMA_OUT) && !safe_lockout;
    assign ch0_out_valid = ch0_out_v_raw && !safe_lockout;
    assign ch1_out_valid = ch1_out_v_raw && !safe_lockout;

    f1_scratchpad_16x16 u_spad(
        .clk(clk), .rd_en(sp_rd_en), .rd_addr(sp_rd_addr), .rd_data(sp_rd_data),
        .wr_en(sp_wr_en_dual), .wr_addr(sp_wr_addr), .wr_data(sp_wr_data_safe));
    f1_dma_mux u_dma(
        .load_active(state==DMA_LOAD), .store_active(state==DMA_OUT), .select_ch1(ch_sel1),
        .ch0_in_valid(ch0_in_valid), .ch0_in_ready(ch0_in_ready), .ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid), .ch1_in_ready(ch1_in_ready), .ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_v_raw), .ch0_out_ready(ch0_out_ready), .ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_v_raw), .ch1_out_ready(ch1_out_ready), .ch1_out_data(ch1_out_data),
        .dma_in_valid(dma_in_valid), .dma_in_ready(dma_in_ready), .dma_in_data(dma_in_data),
        .dma_out_valid(dma_out_valid), .dma_out_ready(dma_out_ready), .dma_out_data(sp_rd_data));
    f1_operand_register u_operand(.clk(clk), .load(state==LATCH_A), .d(sp_rd_data), .q(a_buf));
    f1_mod_add u_add(.a(a_buf), .b(sp_rd_data), .y(vadd_out));
    f1_mod_mul u_mul(.a(a_buf), .b(sp_rd_data), .y(vmul_out));
    f1_negacyclic_ntt16 u_ntt(
        .clk(clk), .rst(rst), .start(state==UNIT_START && unit_is_ntt), .inverse(op_q==INTT),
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
            state<=IDLE; op_q<=0; dst_q<=0; src0_q<=0; src1_q<=0;
            idx<=0; k_q<=0; done<=0; error<=0; auto_acc<=0;
        end else begin
            done<=0; error<=0;
            if (state==UNIT_START) auto_acc<=32'd0;
            else if (state==UNIT_IN && unit_in_ready && op_q==AUTO) auto_acc<=acc_in;
            else if (state==UNIT_OUT && unit_out_valid && op_q==AUTO && idx!=4'd15) auto_acc<=acc_out;

            case (state)
            IDLE: if (cmd_valid && !safe_lockout) begin
                op_q<=cmd[31:28]; dst_q<=cmd[27:24]; src0_q<=cmd[23:20];
                src1_q<=cmd[19:16]; k_q<=cmd[15:11]; idx<=0;
                case (cmd[31:28])
                LOAD0, LOAD1:   state<=DMA_LOAD;
                STORE0, STORE1: state<=DMA_RD;
                VADD, VMUL:     state<=GET_A;
                NTT, INTT:      state<=UNIT_START;
                AUTO: if (cmd[11]==1'b1) state<=UNIT_START;
                      else begin state<=IDLE; done<=1; error<=1; end
                default: begin state<=IDLE; done<=1; error<=1; end
                endcase
            end
            DMA_LOAD: if (dma_in_valid) begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end else idx<=idx+1'b1;
            end
            DMA_RD: state<=DMA_OUT;
            DMA_OUT: if (dma_out_ready) begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end
                else begin idx<=idx+1'b1; state<=DMA_RD; end
            end
            GET_A: state<=LATCH_A; LATCH_A: state<=GET_B; GET_B: state<=ARITH_WRITE;
            ARITH_WRITE: begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end
                else begin idx<=idx+1'b1; state<=GET_A; end
            end
            UNIT_START: state<=UNIT_READ; UNIT_READ: state<=UNIT_IN;
            UNIT_IN: if (unit_in_ready) begin
                if (idx==4'd15) begin idx<=0; state<=UNIT_OUT; end
                else begin idx<=idx+1'b1; state<=UNIT_READ; end
            end
            UNIT_OUT: if (unit_out_valid) begin
                if (idx==4'd15) begin idx<=0; state<=IDLE; done<=1; end else idx<=idx+1'b1;
            end
            default: state<=IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
