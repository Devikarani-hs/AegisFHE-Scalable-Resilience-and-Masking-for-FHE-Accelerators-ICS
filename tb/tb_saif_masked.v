`timescale 1ns/1ps
`default_nettype none
module tb_saif_masked;
    reg clk = 1'b0;
    always #13.333 clk = ~clk; // 37.5 MHz

    reg rst = 1'b1, cmd_v = 1'b0;
    reg [31:0] cmd = 32'd0;
    wire cmd_r, busy, done, err, t_lock;
    reg c0_iv = 0, c1_iv = 0, c0_or = 1'b1, c1_or = 1'b1;
    reg [31:0] c0_id = 0, c1_id = 0;
    wire c0_ir, c1_ir, c0_ov, c1_ov;
    wire [31:0] c0_od, c1_od;
    wire [7:0] t_score, t_act; wire [3:0] t_flags; wire [1:0] t_mode; wire [63:0] t_dig;

`ifdef TARGET_F1_MASKED
    f1_masked_secure_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err),
        .trust_score(t_score), .trust_flags(t_flags), .trust_mode(t_mode),
        .safe_lockout(t_lock), .attest_digest(t_dig), .switching_activity(t_act)
    );
`else
    cl_masked_secure_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err),
        .trust_score(t_score), .trust_flags(t_flags), .trust_mode(t_mode),
        .safe_lockout(t_lock), .attest_digest(t_dig), .switching_activity(t_act)
    );
`endif

    task issue; input [3:0] op, d, s0, s1, s2;
        begin
            @(negedge clk); while (!cmd_r) @(negedge clk);
            cmd = {op, d, s0, s1, s2, 12'd0}; cmd_v = 1'b1;
            @(negedge clk); cmd_v = 1'b0;
        end
    endtask

    task wait_idle;
        begin @(negedge clk); while (busy) @(negedge clk); end
    endtask

    task load_vec; input [3:0] bank; input integer base_v;
        integer k;
        begin
            issue(4'd1, bank, 4'd0, 4'd0, 4'd0);
            for (k = 0; k < 16; k = k + 1) begin
                @(negedge clk); while (!c0_ir) @(negedge clk);
                c0_id = (base_v + k * 37) % 12289; c0_iv = 1'b1;
                @(negedge clk); c0_iv = 1'b0;
            end
            wait_idle;
        end
    endtask

    integer iter, k, mis;
    reg [31:0] exp_val;
    initial begin
        rst = 1'b1; repeat(4) @(negedge clk); rst = 1'b0;
        for (iter = 0; iter < 4; iter = iter + 1) begin
            load_vec(4'd0, 100 + iter * 13);
            load_vec(4'd1, 250 + iter * 29);
            issue(4'd5, 4'd2, 4'd0, 4'd1, 4'd0); wait_idle; // VADD
            issue(4'd6, 4'd3, 4'd0, 4'd1, 4'd0); wait_idle; // VMUL
`ifndef TARGET_F1_MASKED
            load_vec(4'd2, 50 + iter * 7);
            issue(4'd0, 4'd4, 4'd0, 4'd1, 4'd2); wait_idle; // CHAIN
`endif
            // Verify STORE0 of VMUL result on iter 0
            issue(4'd3, 4'd0, 4'd3, 4'd0, 4'd0);
            mis = 0;
            for (k = 0; k < 16; k = k + 1) begin
                while (!c0_ov) @(negedge clk);
                exp_val = (((100 + iter*13 + k*37) % 12289) * ((250 + iter*29 + k*37) % 12289)) % 12289;
                if (c0_od !== exp_val) mis = mis + 1;
                @(negedge clk);
            end
            wait_idle;
            if (iter == 0) $display("[BARRETT CHECK] Mismatches=%0d/16 | Trust=%0d/63 | Flags=%b", mis, t_score, t_flags);
        end
        $finish;
    end
endmodule
`default_nettype wire
