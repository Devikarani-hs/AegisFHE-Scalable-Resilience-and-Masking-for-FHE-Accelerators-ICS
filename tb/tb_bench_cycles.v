`timescale 1ns/1ps
`default_nettype none

module tb_bench_cycles;
    reg clk = 1'b0;
    always #13.333 clk = ~clk; // 37.5 MHz

    reg rst = 1'b1, cmd_v = 1'b0;
    reg [31:0] cmd = 32'd0;
    wire cmd_r, busy, done, err;
    reg c0_iv = 1'b0, c1_iv = 1'b0, c0_or = 1'b1, c1_or = 1'b1;
    reg [31:0] c0_id = 32'd0, c1_id = 32'd0;
    wire c0_ir, c1_ir, c0_ov, c1_ov;
    wire [31:0] c0_od, c1_od;

    wire [7:0]  t_score, t_act;
    wire [3:0]  t_flags;
    wire [1:0]  t_mode;
    wire        t_lock, t_dmr;
    wire [63:0] t_dig;

`ifdef BENCH_F1_BASE
    f1_kintex_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
    );
`elsif BENCH_F1_PROP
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
`elsif BENCH_CL_BASE
    craterlake_kintex_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
    );
`elsif BENCH_CL_PROP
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
`elsif BENCH_F1_ARITH
    f1_arith_base dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
    );
`elsif BENCH_F1_MASKED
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
`elsif BENCH_CL_ARITH
    cl_arith_base dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(c0_iv), .ch0_in_ready(c0_ir), .ch0_in_data(c0_id),
        .ch1_in_valid(c1_iv), .ch1_in_ready(c1_ir), .ch1_in_data(c1_id),
        .ch0_out_valid(c0_ov), .ch0_out_ready(c0_or), .ch0_out_data(c0_od),
        .ch1_out_valid(c1_ov), .ch1_out_ready(c1_or), .ch1_out_data(c1_od),
        .busy(busy), .done(done), .error(err)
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

    integer cyc_cnt = 0;
    always @(posedge clk) begin
        if (rst) cyc_cnt <= 0;
        else     cyc_cnt <= cyc_cnt + 1;
    end

    task issue_and_count;
        input [3:0] op, d, s0, s1;
        input [4:0] kv;
        output integer elapsed;
        integer t0, guard;
        begin
            @(negedge clk);
            while (!cmd_r) @(negedge clk);
            cmd   = {op, d, s0, s1, kv, 11'd0};
            cmd_v = 1'b1;
            @(posedge clk);
            t0 = cyc_cnt;
            @(negedge clk);
            cmd_v = 1'b0;
            guard = 0;
            // Wait until operation completes (either done asserts or busy returns low)
            while (busy && !done && guard < 10000) begin
                @(posedge clk);
                guard = guard + 1;
            end
            elapsed = cyc_cnt - t0;
            // Ensure DUT returns fully to IDLE before next command
            @(negedge clk);
            while (busy) @(negedge clk);
        end
    endtask

    task load_vec;
        input [3:0] bank;
        input integer seed;
        integer k;
        begin
            @(negedge clk);
            while (!cmd_r) @(negedge clk);
            cmd   = {4'd1, bank, 4'd0, 4'd0, 5'd0, 11'd0};
            cmd_v = 1'b1;
            @(negedge clk);
            cmd_v = 1'b0;
            for (k = 0; k < 16; k = k + 1) begin
                @(negedge clk);
                while (!c0_ir) @(negedge clk);
                c0_id = (seed + k * 37) % 12289;
                c0_iv = 1'b1;
                @(negedge clk);
                c0_iv = 1'b0;
            end
            @(negedge clk);
            while (busy) @(negedge clk);
        end
    endtask

    integer c_add, c_mul, c_ntt, c_intt, c_auto, c_e2e;
    initial begin
        rst = 1'b1; repeat(4) @(negedge clk); rst = 1'b0;
        load_vec(4'd0, 100);
        load_vec(4'd1, 250);

        issue_and_count(4'd5, 4'd2, 4'd0, 4'd1, 5'd0, c_add); // VADD / ADD
        issue_and_count(4'd6, 4'd3, 4'd0, 4'd1, 5'd0, c_mul); // VMUL / MUL

`ifdef IS_FULL_ISA
        issue_and_count(4'd7, 4'd4, 4'd0, 4'd0, 5'd0, c_ntt);  // NTT
        issue_and_count(4'd8, 4'd5, 4'd4, 4'd0, 5'd0, c_intt); // INTT
        issue_and_count(4'd9, 4'd6, 4'd0, 4'd0, 5'd5, c_auto); // AUTO
        c_e2e = c_ntt + c_mul + c_intt;
        $display("BENCH_RESULT,FULL,%0d,%0d,%0d,%0d,%0d,%0d", c_add, c_mul, c_ntt, c_intt, c_auto, c_e2e);
`else
        $display("BENCH_RESULT,ARITH,%0d,%0d,0,0,0,%0d", c_add, c_mul, c_mul);
`endif
        $finish;
    end
endmodule
`default_nettype wire
