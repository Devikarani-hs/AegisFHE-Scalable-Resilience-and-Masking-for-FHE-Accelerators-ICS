`timescale 1ns/1ps
`default_nettype none
module tb_saif_arith_base;
    reg clk = 1'b0; always #13.333 clk = ~clk;
    reg rst = 1'b1, cmd_v = 1'b0; reg [31:0] cmd = 32'd0;
    wire cmd_r, busy, done, err;
    reg c0_iv = 0, c1_iv = 0, c0_or = 1'b1, c1_or = 1'b1;
    reg [31:0] c0_id = 0, c1_id = 0;
    wire c0_ir, c1_ir, c0_ov, c1_ov; wire [31:0] c0_od, c1_od;

`ifdef TARGET_F1_ARITH
    f1_arith_base dut (
`else
    cl_arith_base dut (
`endif
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
    );

    task issue; input [3:0] op, d, s0, s1, s2; begin
        @(negedge clk); while (!cmd_r) @(negedge clk);
        cmd = {op, d, s0, s1, s2, 12'd0}; cmd_v = 1'b1; @(negedge clk); cmd_v = 1'b0;
    end endtask
    task wait_idle; begin @(negedge clk); while (busy) @(negedge clk); end endtask
    task load_vec; input [3:0] bank; input integer base_v; integer k; begin
        issue(4'd1, bank, 4'd0, 4'd0, 4'd0);
        for (k=0; k<16; k=k+1) begin
            @(negedge clk); while (!c0_ir) @(negedge clk);
            c0_id = (base_v + k*37) % 12289; c0_iv = 1'b1; @(negedge clk); c0_iv = 1'b0;
        end
        wait_idle;
    end endtask

    integer iter;
    initial begin
        rst = 1'b1; repeat(4) @(negedge clk); rst = 1'b0;
        for (iter=0; iter<4; iter=iter+1) begin
            load_vec(4'd0, 100 + iter*13);
            load_vec(4'd1, 250 + iter*29);
            issue(4'd5, 4'd2, 4'd0, 4'd1, 4'd0); wait_idle;
            issue(4'd6, 4'd3, 4'd0, 4'd1, 4'd0); wait_idle;
`ifndef TARGET_F1_ARITH
            load_vec(4'd2, 50 + iter*7);
            issue(4'd0, 4'd4, 4'd0, 4'd1, 4'd2); wait_idle;
`endif
            issue(4'd3, 4'd0, 4'd3, 4'd0, 4'd0); wait_idle;
        end
        $finish;
    end
endmodule
`default_nettype wire
