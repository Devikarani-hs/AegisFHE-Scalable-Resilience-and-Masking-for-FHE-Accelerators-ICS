`timescale 1ns/1ps
`default_nettype none
module cl_arith_base(
    input  wire        clk, rst, cmd_valid, output wire cmd_ready, input wire [31:0] cmd,
    input  wire        ch0_in_valid, output wire ch0_in_ready, input wire [31:0] ch0_in_data,
    input  wire        ch1_in_valid, output wire ch1_in_ready, input wire [31:0] ch1_in_data,
    output wire        ch0_out_valid, input wire ch0_out_ready, output wire [31:0] ch0_out_data,
    output wire        ch1_out_valid, input wire ch1_out_ready, output wire [31:0] ch1_out_data,
    output wire        busy, output reg done, output reg error
);
    localparam [3:0] IDLE=0, LOAD=1, STORE=2, FETCH=3, EXEC=4, WRITE=5;
    reg [3:0]  state, op, dst, src0, src1, src2, index;
    reg [13:0] rf[0:255], a[0:3], b[0:3], c[0:3], res[0:3];

    wire [13:0] add_y[0:3], mul_y[0:3], chn_y[0:3];
    genvar lane;
    generate for (lane = 0; lane < 4; lane = lane + 1) begin: SIMD
        zq_add14 u_add(.a(a[lane]), .b(b[lane]), .y(add_y[lane]));
        zq_mul14 u_mul(.a(a[lane]), .b(b[lane]), .y(mul_y[lane]));
        zq_add14 u_chn(.a(mul_y[lane]), .b(c[lane]), .y(chn_y[lane]));
    end endgenerate

    assign cmd_ready     = (state==IDLE) && !rst;
    assign busy          = (state!=IDLE);
    assign ch0_in_ready  = (state==LOAD && op==4'd1) && !rst;
    assign ch1_in_ready  = (state==LOAD && op==4'd2) && !rst;
    assign ch0_out_valid = (state==STORE && op==4'd3) && !rst;
    assign ch1_out_valid = (state==STORE && op==4'd4) && !rst;
    assign ch0_out_data  = {18'd0, rf[{src0, index}]};
    assign ch1_out_data  = {18'd0, rf[{src0, index}]};

    wire load_fire  = (op==4'd1) ? (ch0_in_valid && ch0_in_ready)   : (ch1_in_valid && ch1_in_ready);
    wire store_fire = (op==4'd3) ? (ch0_out_valid && ch0_out_ready) : (ch1_out_valid && ch1_out_ready);

    integer j;
    always @(posedge clk) begin
        if (rst) begin
            state<=IDLE; op<=0; dst<=0; src0<=0; src1<=0; src2<=0; index<=0; done<=0; error<=0;
            for (j=0; j<4; j=j+1) begin a[j]<=0; b[j]<=0; c[j]<=0; res[j]<=0; end
        end else begin
            done<=0; error<=0;
            case (state)
            IDLE: if (cmd_valid) begin
                op<=cmd[31:28]; dst<=cmd[27:24]; src0<=cmd[23:20]; src1<=cmd[19:16]; src2<=cmd[15:12]; index<=0;
                case (cmd[31:28])
                1,2:     state<=LOAD;
                3,4:     state<=STORE;
                0,5,6:   state<=FETCH;
                default: begin done<=1; error<=1; end
                endcase
            end
            LOAD: if (load_fire) begin
                rf[{dst, index}] <= (op==4'd1) ? ch0_in_data[13:0] : ch1_in_data[13:0];
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            STORE: if (store_fire) begin
                if (index==4'd15) begin state<=IDLE; done<=1; end else index<=index+1'b1;
            end
            FETCH: begin
                a[0]<=rf[{src0,index[3:2],2'd0}]; b[0]<=rf[{src1,index[3:2],2'd0}]; c[0]<=rf[{src2,index[3:2],2'd0}];
                a[1]<=rf[{src0,index[3:2],2'd1}]; b[1]<=rf[{src1,index[3:2],2'd1}]; c[1]<=rf[{src2,index[3:2],2'd1}];
                a[2]<=rf[{src0,index[3:2],2'd2}]; b[2]<=rf[{src1,index[3:2],2'd2}]; c[2]<=rf[{src2,index[3:2],2'd2}];
                a[3]<=rf[{src0,index[3:2],2'd3}]; b[3]<=rf[{src1,index[3:2],2'd3}]; c[3]<=rf[{src2,index[3:2],2'd3}];
                state<=EXEC;
            end
            EXEC: begin
                for (j=0; j<4; j=j+1) begin
                    case (op)
                    4'd0: res[j]<=chn_y[j];
                    4'd5: res[j]<=add_y[j];
                    4'd6: res[j]<=mul_y[j];
                    default: res[j]<=0;
                    endcase
                end
                state<=WRITE;
            end
            WRITE: begin
                rf[{dst,index[3:2],2'd0}] <= res[0]; rf[{dst,index[3:2],2'd1}] <= res[1];
                rf[{dst,index[3:2],2'd2}] <= res[2]; rf[{dst,index[3:2],2'd3}] <= res[3];
                if (index==4'd12) begin state<=IDLE; done<=1; end
                else begin index<=index+4'd4; state<=FETCH; end
            end
            default: begin state<=IDLE; done<=1; error<=1; end
            endcase
        end
    end
endmodule
`default_nettype wire
