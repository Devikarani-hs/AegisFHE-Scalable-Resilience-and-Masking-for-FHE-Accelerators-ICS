`timescale 1ns/1ps
`default_nettype none
module tb_saif;
    reg clk = 1'b0;
    always #13.333 clk = ~clk; // 37.5 MHz matching KCU116 XDC

    reg rst = 1'b1, cmd_v = 1'b0;
    reg [31:0] cmd = 32'd0;
    wire cmd_r, busy, done, err;
    reg c0_iv = 0, c1_iv = 0, c0_or = 1'b1, c1_or = 1'b1;
    reg [31:0] c0_id = 0, c1_id = 0;
    wire c0_ir, c1_ir, c0_ov, c1_ov;
    wire [31:0] c0_od, c1_od;

`ifdef TARGET_F1_BASE
    f1_kintex_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
    );
`elsif TARGET_F1_PROP
    wire [7:0] t_score, t_act; wire [3:0] t_flags; wire [1:0] t_mode;
    wire t_lock; wire [63:0] t_dig;
    f1_secure_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err),
        .trust_score(t_score), .trust_flags(t_flags), .trust_mode(t_mode),
        .safe_lockout(t_lock), .attest_digest(t_dig), .switching_activity(t_act)
    );
`elsif TARGET_CL_BASE
    craterlake_kintex_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
    );
`else
    wire [7:0] t_score, t_act; wire [3:0] t_flags; wire [1:0] t_mode;
    wire t_lock, t_dmr; wire [63:0] t_dig;
    cl_secure_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err),
        .trust_score(t_score), .trust_flags(t_flags), .trust_mode(t_mode),
        .safe_lockout(t_lock), .dmr_ntt_active(t_dmr),
        .attest_digest(t_dig), .switching_activity(t_act)
    );
`endif

    task issue; input [3:0] op, d, s0, s1; input [4:0] kv;
        begin
            @(negedge clk); while (!cmd_r) @(negedge clk);
            cmd = {op, d, s0, s1, kv, 11'd0}; cmd_v = 1'b1;
            @(negedge clk); cmd_v = 1'b0;
        end
    endtask

    task wait_done;
        begin while (!done) @(negedge clk); @(negedge clk); end
    endtask

    task load_vec; input integer ch; input [3:0] bank; input integer seed_off;
        integer k;
        begin
            issue(ch==0 ? 4'd1 : 4'd2, bank, 4'd0, 4'd0, 5'd0);
            for (k = 0; k < 16; k = k + 1) begin
                @(negedge clk);
                if (ch == 0) begin
                    while (!c0_ir) @(negedge clk);
                    c0_id = (k + seed_off) % 17; c0_iv = 1'b1;
                    @(negedge clk); c0_iv = 1'b0;
                end else begin
                    while (!c1_ir) @(negedge clk);
                    c1_id = (2*k + 3 + seed_off) % 97; c1_iv = 1'b1;
                    @(negedge clk); c1_iv = 1'b0;
                end
            end
            wait_done;
        end
    endtask

    integer iter;
    initial begin
        rst = 1'b1; repeat(4) @(negedge clk); rst = 1'b0;
        // Run 4 full primitive iterations to get representative switching statistics
        for (iter = 0; iter < 4; iter = iter + 1) begin
            load_vec(0, 4'd0, iter * 3);
            load_vec(1, 4'd1, iter * 5);
            issue(4'd5, 4'd2, 4'd0, 4'd1, 5'd0); wait_done; // ADD
            issue(4'd6, 4'd3, 4'd0, 4'd1, 5'd0); wait_done; // MUL
            issue(4'd7, 4'd4, 4'd0, 4'd0, 5'd0); wait_done; // NTT
            issue(4'd8, 4'd5, 4'd4, 4'd0, 5'd0); wait_done; // INTT
            issue(4'd9, 4'd6, 4'd0, 4'd0, 5'd5); wait_done; // AUTO
`ifdef IS_CRATERLAKE
            load_vec(0, 4'd2, iter * 7);
            issue(4'd0,  4'd3, 4'd0, 4'd1, 5'd4); wait_done; // CHAIN
            issue(4'd10, 4'd7, 4'd0, 4'd1, 5'd0); wait_done; // CRB
            issue(4'd11, 4'd8, 4'd0, 4'd0, 5'd0); wait_done; // TRANSPOSE
            issue(4'd12, 4'd4, 4'd0, 4'd0, 5'd0); wait_done; // NTT1
            issue(4'd14, 4'd9, 4'd0, 4'd0, 5'd1); wait_done; // HINT_DEMO
`endif
            issue(4'd3, 4'd0, 4'd4, 4'd0, 5'd0); wait_done; // STORE0
        end
        $finish;
    end
endmodule
`default_nettype wire
