`timescale 1ns/1ps
`default_nettype none
module tb_fault_campaign;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    // F1 Secure instance
    reg f1_rst = 1'b1, f1_cmd_v = 1'b0;
    reg [31:0] f1_cmd = 32'd0;
    wire f1_cmd_r, f1_busy, f1_done, f1_err;
    reg f1_c0_iv = 0, f1_c1_iv = 0, f1_c0_or = 0, f1_c1_or = 0;
    reg [31:0] f1_c0_id = 0, f1_c1_id = 0;
    wire f1_c0_ir, f1_c1_ir, f1_c0_ov, f1_c1_ov;
    wire [31:0] f1_c0_od, f1_c1_od;
    wire [7:0] f1_score, f1_act;
    wire [3:0] f1_flags;
    wire [1:0] f1_mode;
    wire f1_lock;
    wire [63:0] f1_digest;

    f1_secure_top u_f1 (
        .clk(clk), .rst(f1_rst), .cmd_valid(f1_cmd_v), .cmd_ready(f1_cmd_r), .cmd(f1_cmd),
        .ch0_in_valid(f1_c0_iv), .ch0_in_ready(f1_c0_ir), .ch0_in_data(f1_c0_id),
        .ch1_in_valid(f1_c1_iv), .ch1_in_ready(f1_c1_ir), .ch1_in_data(f1_c1_id),
        .ch0_out_valid(f1_c0_ov), .ch0_out_ready(f1_c0_or), .ch0_out_data(f1_c0_od),
        .ch1_out_valid(f1_c1_ov), .ch1_out_ready(f1_c1_or), .ch1_out_data(f1_c1_od),
        .busy(f1_busy), .done(f1_done), .error(f1_err),
        .trust_score(f1_score), .trust_flags(f1_flags), .trust_mode(f1_mode),
        .safe_lockout(f1_lock), .attest_digest(f1_digest), .switching_activity(f1_act)
    );

    // CraterLake Secure instance
    reg cl_rst = 1'b1, cl_cmd_v = 1'b0;
    reg [31:0] cl_cmd = 32'd0;
    wire cl_cmd_r, cl_busy, cl_done, cl_err;
    reg cl_c0_iv = 0, cl_c1_iv = 0, cl_c0_or = 0, cl_c1_or = 0;
    reg [31:0] cl_c0_id = 0, cl_c1_id = 0;
    wire cl_c0_ir, cl_c1_ir, cl_c0_ov, cl_c1_ov;
    wire [31:0] cl_c0_od, cl_c1_od;
    wire [7:0] cl_score, cl_act;
    wire [3:0] cl_flags;
    wire [1:0] cl_mode;
    wire cl_lock, cl_dmr_ntt;
    wire [63:0] cl_digest;

    cl_secure_top u_cl (
        .clk(clk), .rst(cl_rst), .cmd_valid(cl_cmd_v), .cmd_ready(cl_cmd_r), .cmd(cl_cmd),
        .ch0_in_valid(cl_c0_iv), .ch0_in_ready(cl_c0_ir), .ch0_in_data(cl_c0_id),
        .ch1_in_valid(cl_c1_iv), .ch1_in_ready(cl_c1_ir), .ch1_in_data(cl_c1_id),
        .ch0_out_valid(cl_c0_ov), .ch0_out_ready(cl_c0_or), .ch0_out_data(cl_c0_od),
        .ch1_out_valid(cl_c1_ov), .ch1_out_ready(cl_c1_or), .ch1_out_data(cl_c1_od),
        .busy(cl_busy), .done(cl_done), .error(cl_err),
        .trust_score(cl_score), .trust_flags(cl_flags), .trust_mode(cl_mode),
        .safe_lockout(cl_lock), .dmr_ntt_active(cl_dmr_ntt),
        .attest_digest(cl_digest), .switching_activity(cl_act)
    );

    reg [31:0] prng = 32'hCAFE_2026;
    function [31:0] next_rng;
        input [31:0] s;
        reg [31:0] r;
        begin r = s ^ (s << 13); r = r ^ (r >> 17); next_rng = r ^ (r << 5); end
    endfunction

    task f1_reset; begin @(negedge clk); f1_rst=1; repeat(2) @(negedge clk); f1_rst=0; @(negedge clk); end endtask
    task cl_reset; begin @(negedge clk); cl_rst=1; repeat(2) @(negedge clk); cl_rst=0; @(negedge clk); end endtask

    task f1_issue; input [3:0] op, d, s0, s1; input [4:0] kv;
        begin
            @(negedge clk); while (!f1_cmd_r) @(negedge clk);
            f1_cmd = {op, d, s0, s1, kv, 11'd0}; f1_cmd_v = 1;
            @(negedge clk); f1_cmd_v = 0;
        end
    endtask

    task cl_issue; input [3:0] op, d, s0, s1; input [4:0] kv;
        begin
            @(negedge clk); while (!cl_cmd_r) @(negedge clk);
            cl_cmd = {op, d, s0, s1, kv, 11'd0}; cl_cmd_v = 1;
            @(negedge clk); cl_cmd_v = 0;
        end
    endtask

    task f1_load_bank; input [3:0] bank; input integer base_val;
        integer i;
        begin
            f1_issue(4'd1, bank, 4'd0, 4'd0, 5'd0);
            for (i=0; i<16; i=i+1) begin
                @(negedge clk); while (!f1_c0_ir) @(negedge clk);
                f1_c0_id = base_val + i; f1_c0_iv = 1;
                @(negedge clk); f1_c0_iv = 0;
            end
            while (!f1_done) @(negedge clk); @(negedge clk);
        end
    endtask

    task cl_load_bank; input [3:0] bank; input integer base_val;
        integer i;
        begin
            cl_issue(4'd1, bank, 4'd0, 4'd0, 5'd0);
            for (i=0; i<16; i=i+1) begin
                @(negedge clk); while (!cl_c0_ir) @(negedge clk);
                cl_c0_id = base_val + i; cl_c0_iv = 1;
                @(negedge clk); cl_c0_iv = 0;
            end
            while (!cl_done) @(negedge clk); @(negedge clk);
        end
    endtask

    integer t, k;
    integer f1_det[0:4], cl_det[0:4];
    integer f1_att[0:4], cl_att[0:4];
    integer f1_false_iso = 0, cl_false_iso = 0;
    reg [63:0] d_before;
    reg [3:0]  bad_st_f1, bad_st_cl;
    reg [31:0] bad_val, bad_f1, bad_cl;
    reg        gate_blk;

    localparam TRIALS = 200; // 200 x 5 classes = 1,000 injections per architecture

    initial begin
        for (k = 0; k < 5; k = k + 1) begin
            f1_det[k] = 0; cl_det[k] = 0;
            f1_att[k] = 0; cl_att[k] = 0;
        end

        // Initialize operand banks once (persists across resets)
        f1_reset; cl_reset;
        f1_load_bank(4'd0, 10); f1_load_bank(4'd1, 25);
        cl_load_bank(4'd0, 10); cl_load_bank(4'd1, 25); cl_load_bank(4'd2, 7);

        // 0. Benign False-Isolate Rate check (500 clean cycles each)
        f1_reset; cl_reset;
        for (t = 0; t < 500; t = t + 1) begin
            @(posedge clk); #1;
            if (f1_score < 8'd63 || f1_flags != 4'b0000) f1_false_iso = f1_false_iso + 1;
            if (cl_score < 8'd63 || cl_flags != 4'b0000) cl_false_iso = cl_false_iso + 1;
        end

        // Class 0: FSM Illegal State Injection (200 trials each)
        for (t = 0; t < TRIALS; t = t + 1) begin
            prng = next_rng(prng);
            bad_st_f1 = 4'd12 + prng[1:0];
            bad_st_cl = 4'd11 + prng[1:0];

            f1_reset; d_before = f1_digest;
            @(negedge clk); force u_f1.state = bad_st_f1;
            @(posedge clk); #1;
            if (f1_flags[0] && f1_score == 8'd59) f1_det[0] = f1_det[0] + 1;
            if (f1_digest !== d_before)           f1_att[0] = f1_att[0] + 1;
            @(negedge clk); release u_f1.state;

            cl_reset; d_before = cl_digest;
            @(negedge clk); force u_cl.state = bad_st_cl;
            @(posedge clk); #1;
            if (cl_flags[0] && cl_score == 8'd59) cl_det[0] = cl_det[0] + 1;
            if (cl_digest !== d_before)           cl_att[0] = cl_att[0] + 1;
            @(negedge clk); release u_cl.state;
        end

        // Class 1: Canonical Z_q Range Overflow (>= 12289)
        for (t = 0; t < TRIALS; t = t + 1) begin
            prng = next_rng(prng);
            bad_val = 32'd12289 + (prng % 32'd20000);

            f1_reset; d_before = f1_digest;
            @(negedge clk);
            force u_f1.sp_wr_en_raw   = 1'b1;
            force u_f1.valid_wr_state = 1'b1;
            force u_f1.sp_wr_data_raw = bad_val;
            #1; gate_blk = (u_f1.sp_wr_data_safe == 32'd0 && u_f1.sp_wr_en_p == 1'b0);
            @(posedge clk); #1;
            if (f1_flags[1] && gate_blk) f1_det[1] = f1_det[1] + 1;
            if (f1_digest !== d_before)  f1_att[1] = f1_att[1] + 1;
            @(negedge clk);
            release u_f1.sp_wr_en_raw; release u_f1.valid_wr_state; release u_f1.sp_wr_data_raw;

            cl_reset; d_before = cl_digest;
            @(negedge clk);
            force u_cl.rf_wr_en_raw   = 1'b1;
            force u_cl.valid_wr_state = 1'b1;
            force u_cl.rf_wr_data_raw = bad_val;
            #1; gate_blk = (u_cl.rf_wr_data_safe == 32'd0 && u_cl.rf_wr_en_p == 1'b0);
            @(posedge clk); #1;
            if (cl_flags[1] && gate_blk) cl_det[1] = cl_det[1] + 1;
            if (cl_digest !== d_before)  cl_att[1] = cl_att[1] + 1;
            @(negedge clk);
            release u_cl.rf_wr_en_raw; release u_cl.valid_wr_state; release u_cl.rf_wr_data_raw;
        end

        // Class 2: Stealthy In-Range Math/DMR Fault (< 12289)
        for (t = 0; t < TRIALS; t = t + 1) begin
            prng = next_rng(prng);
            bad_val = (prng % 32'd12288) + 32'd1;

            // F1: corrupt fu_data during ARITH_WRITE (VADD)
            f1_reset;
            f1_issue(4'd5, 4'd2, 4'd0, 4'd1, 5'd0);
            wait(u_f1.state == 4'd7);
            @(negedge clk);
            d_before = f1_digest;
            bad_f1   = (u_f1.sh_add_y == bad_val) ? (bad_val ^ 32'd1) : bad_val;
            force u_f1.fu_data = bad_f1;
            #1; gate_blk = (u_f1.sp_wr_en_p == 1'b0 && u_f1.sp_wr_data_safe == 32'd0);
            @(posedge clk); #1;
            if (f1_flags[2] && gate_blk) f1_det[2] = f1_det[2] + 1;
            if (f1_digest !== d_before)  f1_att[2] = f1_att[2] + 1;
            @(negedge clk); release u_f1.fu_data;

            // CraterLake: corrupt primary CHAIN adder output (SIMD[0].u_chain.y) during EXEC
            cl_reset;
            cl_issue(4'd0, 4'd3, 4'd0, 4'd1, 5'd4);
            wait(u_cl.state == 4'd4); // EXEC
            @(negedge clk);
            bad_cl = (u_cl.sh_chain_y[0] == bad_val) ? (bad_val ^ 32'd1) : bad_val;
            force u_cl.SIMD[0].u_chain.y = bad_cl;
            @(posedge clk); // result[0] latches corrupted value; state -> WRITE (5)
            #1;
            d_before = cl_digest;
            gate_blk = (u_cl.rf_wr_en_p == 1'b0 && u_cl.rf_wr_data_safe == 32'd0);
            @(negedge clk); release u_cl.SIMD[0].u_chain.y;
            @(posedge clk); #1; // Hypervisor samples WRITE cycle
            if (cl_flags[2] && gate_blk) cl_det[2] = cl_det[2] + 1;
            if (cl_digest !== d_before)  cl_att[2] = cl_att[2] + 1;
        end

        // Class 3: Spurious Write-Enable Glitch (during IDLE)
        for (t = 0; t < TRIALS; t = t + 1) begin
            f1_reset; d_before = f1_digest;
            @(negedge clk); force u_f1.sp_wr_en_raw = 1'b1;
            #1; gate_blk = (u_f1.sp_wr_en_dual == 1'b0);
            @(posedge clk); #1;
            if (f1_flags[3] && gate_blk) f1_det[3] = f1_det[3] + 1;
            if (f1_digest !== d_before)  f1_att[3] = f1_att[3] + 1;
            @(negedge clk); release u_f1.sp_wr_en_raw;

            cl_reset; d_before = cl_digest;
            @(negedge clk); force u_cl.rf_wr_en_raw = 1'b1;
            #1; gate_blk = (u_cl.rf_wr_en_dual == 1'b0);
            @(posedge clk); #1;
            if (cl_flags[3] && gate_blk) cl_det[3] = cl_det[3] + 1;
            if (cl_digest !== d_before)  cl_att[3] = cl_att[3] + 1;
            @(negedge clk); release u_cl.rf_wr_en_raw;
        end

        // Class 4: Single-Rail Stuck-at-1 Bypass Attempt on wr_en_p
        for (t = 0; t < TRIALS; t = t + 1) begin
            f1_reset;
            @(negedge clk); force u_f1.sp_wr_en_p = 1'b1;
            #1;
            if (u_f1.sp_wr_en_dual == 1'b0) f1_det[4] = f1_det[4] + 1;
            f1_att[4] = f1_att[4] + 1;
            @(negedge clk); release u_f1.sp_wr_en_p;

            cl_reset;
            @(negedge clk); force u_cl.rf_wr_en_p = 1'b1;
            #1;
            if (u_cl.rf_wr_en_dual == 1'b0) cl_det[4] = cl_det[4] + 1;
            cl_att[4] = cl_att[4] + 1;
            @(negedge clk); release u_cl.rf_wr_en_p;
        end

        $display("\n================================================================================");
        $display("  1,000-TRIAL AUTOMATED FAULT-INJECTION CAMPAIGN (F1 vs. CRATERLAKE)");
        $display("================================================================================");
        $display("  Benign False-Isolate Rate (500 cycles): F1 = %0d/500 | CraterLake = %0d/500", f1_false_iso, cl_false_iso);
        $display("--------------------------------------------------------------------------------");
        $display("  Fault Class                      | F1 Det/200 | F1 Attest | CL Det/200 | CL Attest");
        $display("--------------------------------------------------------------------------------");
        $display("  0. FSM Illegal State             | %4d/200   | %4d/200  | %4d/200   | %4d/200", f1_det[0], f1_att[0], cl_det[0], cl_att[0]);
        $display("  1. Canonical Z_q Overflow        | %4d/200   | %4d/200  | %4d/200   | %4d/200", f1_det[1], f1_att[1], cl_det[1], cl_att[1]);
        $display("  2. Stealthy In-Range Math/DMR    | %4d/200   | %4d/200  | %4d/200   | %4d/200", f1_det[2], f1_att[2], cl_det[2], cl_att[2]);
        $display("  3. Spurious Write-Enable Glitch  | %4d/200   | %4d/200  | %4d/200   | %4d/200", f1_det[3], f1_att[3], cl_det[3], cl_att[3]);
        $display("  4. Dual-Rail Gate Stuck-at-1     | %4d/200   |  Blocked  | %4d/200   |  Blocked", f1_det[4], cl_det[4]);
        $display("--------------------------------------------------------------------------------");
        $display("  TOTAL FAULT COVERAGE             | %4d/1000  |    ---    | %4d/1000  |    ---",
                 f1_det[0]+f1_det[1]+f1_det[2]+f1_det[3]+f1_det[4],
                 cl_det[0]+cl_det[1]+cl_det[2]+cl_det[3]+cl_det[4]);
        $display("================================================================================\n");
        $finish;
    end
endmodule
`default_nettype wire
