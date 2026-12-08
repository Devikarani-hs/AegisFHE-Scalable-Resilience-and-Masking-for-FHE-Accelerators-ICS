`timescale 1ns/1ps
`default_nettype none
module f1_arith_base(
    input  wire        clk, rst,
    input  wire        cmd_valid, output wire cmd_ready, input wire [31:0] cmd,
    input  wire        ch0_in_valid, output wire ch0_in_ready, input wire [31:0] ch0_in_data,
    input  wire        ch1_in_valid, output wire ch1_in_ready, input wire [31:0] ch1_in_data,
    output wire        ch0_out_valid, input wire ch0_out_ready, output wire [31:0] ch0_out_data,
    output wire        ch1_out_valid, input wire ch1_out_ready, output wire [31:0] ch1_out_data,
    output wire        busy, output reg done, output reg error
);
    localparam IDLE=4'd0, DMA_LOAD=4'd1, DMA_RD=4'd2, DMA_OUT=4'd3,
               GET_A=4'd4, LATCH_A=4'd5, GET_B=4'd6, ARITH_WRITE=4'd7;
    localparam LOAD0=4'd1, LOAD1=4'd2, STORE0=4'd3, STORE1=4'd4, VADD=4'd5, VMUL=4'd6;

    reg [3:0] state, op_q, dst_q, src0_q, src1_q, idx;
    reg [13:0] a_buf;

    wire sp_rd_en = (state==DMA_RD || state==GET_A || state==GET_B);
    wire [3:0] rd_bank = (state==GET_B) ? src1_q : src0_q;
    wire [7:0] sp_rd_addr = {rd_bank, idx};
    wire [7:0] sp_wr_addr = {dst_q, idx};
    wire [31:0] sp_rd_data;

    wire dma_in_valid, dma_in_ready, dma_out_valid, dma_out_ready;
    wire [31:0] dma_in_data;
    wire ch_sel1 = (op_q==LOAD1 || op_q==STORE1);

    wire [13:0] vadd_y, vmul_y;
    zq_add14 u_add(.a(a_buf), .b(sp_rd_data[13:0]), .y(vadd_y));
    zq_mul14 u_mul(.a(a_buf), .b(sp_rd_data[13:0]), .y(vmul_y));

    wire [13:0] fu_y = (op_q==VADD) ? vadd_y : vmul_y;
    wire sp_wr_en = ((state==DMA_LOAD) && dma_in_valid && dma_in_ready) || (state==ARITH_WRITE);
    wire [31:0] sp_wr_data = (state==DMA_LOAD) ? {18'd0, dma_in_data[13:0]} : {18'd0, fu_y};

    f1_scratchpad_16x16 u_spad(
        .clk(clk), .rd_en(sp_rd_en), .rd_addr(sp_rd_addr), .rd_data(sp_rd_data),
        .wr_en(sp_wr_en), .wr_addr(sp_wr_addr), .wr_data(sp_wr_data));

    assign cmd_ready = (state==IDLE);
    assign busy = (state!=IDLE);
    assign dma_in_ready = (state==DMA_LOAD);
    assign dma_out_valid = (state==DMA_OUT);

    f1_dma_mux u_dma(
        .load_active(state==DMA_LOAD), .store_active(state==DMA_OUT), .select_ch1(ch_sel1),
        .ch0_in_valid(ch0_in_valid), .ch0_in_ready(ch0_in_ready), .ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid), .ch1_in_ready(ch1_in_ready), .ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_valid), .ch0_out_ready(ch0_out_ready), .ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_valid), .ch1_out_ready(ch1_out_ready), .ch1_out_data(ch1_out_data),
        .dma_in_valid(dma_in_valid), .dma_in_ready(dma_in_ready), .dma_in_data(dma_in_data),
        .dma_out_valid(dma_out_valid), .dma_out_ready(dma_out_ready), .dma_out_data(sp_rd_data));

    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; op_q<=0; dst_q<=0; src0_q<=0; src1_q<=0; idx<=0; done<=0; error<=0; a_buf<=0;
        end else begin
            done<=0; error<=0;
            if (state==LATCH_A) a_buf <= sp_rd_data[13:0];
            case (state)
            IDLE: if (cmd_valid) begin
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
            GET_B:   state<=ARITH_WRITE;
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
