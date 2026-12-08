`timescale 1ns/1ps
`default_nettype none
module tb_fault_campaign_masked;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst = 1'b1, f1_cv = 1'b0, cl_cv = 1'b0;
    reg [31:0] f1_cmd = 32'd0, cl_cmd = 32'd0;
    reg f1_c0v = 1'b0, cl_c0v = 1'b0;
    reg [31:0] f1_c0d = 32'd0, cl_c0d = 32'd0;

    wire f1_cr, f1_ir0, f1_ov0, f1_busy, f1_done, f1_err, f1_lock;
    wire [31:0] f1_od0;
    wire [7:0] f1_score, f1_act; wire [3:0] f1_flags; wire [1:0] f1_mode; wire [63:0] f1_dig;

    f1_masked_secure_top u_f1m (
        .clk(clk), .rst(rst), .cmd_valid(f1_cv), .cmd_ready(f1_cr), .cmd(f1_cmd),
        .ch0_in_valid(f1_c0v), .ch0_in_ready(f1_ir0), .ch0_in_data(f1_c0d),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(f1_ov0), .ch0_out_ready(1'b1), .ch0_out_data(f1_od0),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(f1_busy), .done(f1_done), .error(f1_err),
        .trust_score(f1_score), .trust_flags(f1_flags), .trust_mode(f1_mode),
        .safe_lockout(f1_lock), .attest_digest(f1_dig), .switching_activity(f1_act)
    );

    wire cl_cr, cl_ir0, cl_ov0, cl_busy, cl_done, cl_err, cl_lock;
    wire [31:0] cl_od0;
    wire [7:0] cl_score, cl_act; wire [3:0] cl_flags; wire [1:0] cl_mode; wire [63:0] cl_dig;

    cl_masked_secure_top u_clm (
        .clk(clk), .rst(rst), .cmd_valid(cl_cv), .cmd_ready(cl_cr), .cmd(cl_cmd),
        .ch0_in_valid(cl_c0v), .ch0_in_ready(cl_ir0), .ch0_in_data(cl_c0d),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(cl_ov0), .ch0_out_ready(1'b1), .ch0_out_data(cl_od0),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(cl_busy), .done(cl_done), .error(cl_err),
        .trust_score(cl_score), .trust_flags(cl_flags), .trust_mode(cl_mode),
        .safe_lockout(cl_lock), .attest_digest(cl_dig), .switching_activity(cl_act)
    );

    reg [31:0] prng = 32'hCAFE_2026;
    function [31:0] next_rng;
        input [31:0] s; reg [31:0] r;
        begin r = s ^ (s << 13); r = r ^ (r >> 17); next_rng = r ^ (r << 5); end
    endfunction

    task pulse_rst;
        begin
            @(negedge clk); rst = 1'b1; f1_cv = 1'b0; cl_cv = 1'b0;
            repeat(2) @(negedge clk); rst = 1'b0;
        end
    endtask

    task load_bank; input [3:0] bank; input integer seed_off;
        integer k;
        begin
            @(negedge clk);
            f1_cmd = {4'd1, bank, 4'd0, 4'd0, 4'd0, 12'd0}; f1_cv = 1'b1;
            cl_cmd = {4'd1, bank, 4'd0, 4'd0, 4'd0, 12'd0}; cl_cv = 1'b1;
            @(negedge clk); f1_cv = 1'b0; cl_cv = 1'b0;
            for (k = 0; k < 16; k = k + 1) begin
                @(negedge clk); while (!f1_ir0 || !cl_ir0) @(negedge clk);
                f1_c0d = (seed_off + k * 53) % 12289; f1_c0v = 1'b1;
                cl_c0d = (seed_off + k * 53) % 12289; cl_c0v = 1'b1;
                @(negedge clk); f1_c0v = 1'b0; cl_c0v = 1'b0;
            end
            while (f1_busy || cl_busy) @(negedge clk);
        end
    endtask

    integer tr, cyc;
    integer f1_det[0:4], f1_att[0:4], cl_det[0:4], cl_att[0:4];
    integer f1_fp = 0, cl_fp = 0;
    reg [63:0] f1_ref_dig, cl_ref_dig;
    reg [13:0] delta_val;

    initial begin
        for (tr = 0; tr < 5; tr = tr + 1) begin
            f1_det[tr] = 0; f1_att[tr] = 0; cl_det[tr] = 0; cl_att[tr] = 0;
        end

        // Initialize dual-share banks 0 and 1 with valid masked operands
        pulse_rst;
        load_bank(4'd0, 120);
        load_bank(4'd1, 340);

        // ---------------------------------------------------------------------
        // Benign False-Isolate Test (500 active clean cycles)
        // ---------------------------------------------------------------------
        pulse_rst;
        cyc = 0;
        while (cyc < 500) begin
            @(negedge clk);
            if (!f1_busy) begin f1_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 4'd0, 12'd0}; f1_cv = 1'b1; end
            if (!cl_busy) begin cl_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 4'd0, 12'd0}; cl_cv = 1'b1; end
            @(posedge clk); #1;
            if (f1_score != 8'd63 || f1_flags != 4'b0000 || f1_lock) f1_fp = f1_fp + 1;
            if (cl_score != 8'd63 || cl_flags != 4'b0000 || cl_lock) cl_fp = cl_fp + 1;
            @(negedge clk); f1_cv = 1'b0; cl_cv = 1'b0;
            cyc = cyc + 1;
        end

        // ---------------------------------------------------------------------
        // Class 0: FSM Illegal State Jump (200 trials)
        // ---------------------------------------------------------------------
        for (tr = 0; tr < 200; tr = tr + 1) begin
            pulse_rst;
            f1_ref_dig = f1_dig; cl_ref_dig = cl_dig;
            prng = next_rng(prng);
            @(negedge clk);
            force u_f1m.state = 4'd9 + (prng[2:0] % 7);
            force u_clm.state = 4'd7 + (prng[3:0] % 9);
            @(posedge clk); #1;
            if (f1_score < 8'd63 && f1_flags[0] && !u_f1m.sp_wr_en_dual) f1_det[0] = f1_det[0] + 1;
            if (f1_dig !== f1_ref_dig)                                   f1_att[0] = f1_att[0] + 1;
            if (cl_score < 8'd63 && cl_flags[0] && !u_clm.rf_wr_en_dual) cl_det[0] = cl_det[0] + 1;
            if (cl_dig !== cl_ref_dig)                                   cl_att[0] = cl_att[0] + 1;
            @(negedge clk); release u_f1m.state; release u_clm.state;
        end

        // ---------------------------------------------------------------------
        // Class 1: Canonical Z_q Overflow (>= 12289) on Masked Share (200 trials)
        // ---------------------------------------------------------------------
        for (tr = 0; tr < 200; tr = tr + 1) begin
            pulse_rst;
            @(negedge clk);
            f1_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 4'd0, 12'd0}; f1_cv = 1'b1;
            cl_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 4'd0, 12'd0}; cl_cv = 1'b1;
            @(negedge clk); f1_cv = 1'b0; cl_cv = 1'b0;

            // Wait for CL WRITE (state 6)
            while (u_clm.state != 4'd6) @(negedge clk);
            cl_ref_dig = cl_dig;
            prng = next_rng(prng);
            force u_clm.rf_wr_data_raw = 32'd12289 + (prng % 32'd4096);
            @(posedge clk); #1;
            if (cl_score < 8'd63 && cl_flags[1] && !u_clm.rf_wr_en_dual) cl_det[1] = cl_det[1] + 1;
            if (cl_dig !== cl_ref_dig)                                   cl_att[1] = cl_att[1] + 1;
            @(negedge clk); release u_clm.rf_wr_data_raw;

            // Wait for F1 ARITH_WRITE (state 8)
            while (u_f1m.state != 4'd8) @(negedge clk);
            f1_ref_dig = f1_dig;
            prng = next_rng(prng);
            force u_f1m.wr_s0_raw = 32'd12289 + (prng % 32'd4096);
            @(posedge clk); #1;
            if (f1_score < 8'd63 && f1_flags[1] && !u_f1m.sp_wr_en_dual) f1_det[1] = f1_det[1] + 1;
            if (f1_dig !== f1_ref_dig)                                   f1_att[1] = f1_att[1] + 1;
            @(negedge clk); release u_f1m.wr_s0_raw;
        end

        // ---------------------------------------------------------------------
        // Class 2: Stealthy In-Range Masked DOM-DMR Fault (< 12289) (200 trials)
        // ---------------------------------------------------------------------
        for (tr = 0; tr < 200; tr = tr + 1) begin
            pulse_rst;
            @(negedge clk);
            f1_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 4'd0, 12'd0}; f1_cv = 1'b1;
            cl_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 4'd0, 12'd0}; cl_cv = 1'b1;
            @(negedge clk); f1_cv = 1'b0; cl_cv = 1'b0;

            // CL: corrupt primary DOM pipeline register during EXEC -> caught in WRITE
            while (u_clm.state != 4'd5) @(negedge clk);
            prng = next_rng(prng);
            delta_val = (prng % 14'd12288) + 14'd1;
            force u_clm.SIMD[0].u_mul.r_p00 = (u_clm.SIMD[0].u_mul.r_p00 + delta_val) % 14'd12289;
            @(posedge clk); @(negedge clk); // now in WRITE (state 6)
            release u_clm.SIMD[0].u_mul.r_p00;
            cl_ref_dig = cl_dig;
            @(posedge clk); #1;
            if (cl_score < 8'd63 && cl_flags[2] && !u_clm.rf_wr_en_dual) cl_det[2] = cl_det[2] + 1;
            if (cl_dig !== cl_ref_dig)                                   cl_att[2] = cl_att[2] + 1;

            // F1: corrupt primary DOM pipeline register during ARITH_WRITE (state 8)
            while (u_f1m.state != 4'd8) @(negedge clk);
            f1_ref_dig = f1_dig;
            prng = next_rng(prng);
            delta_val = (prng % 14'd12288) + 14'd1;
            force u_f1m.u_dom_mul.r_p00 = (u_f1m.u_dom_mul.r_p00 + delta_val) % 14'd12289;
            @(posedge clk); #1;
            if (f1_score < 8'd63 && f1_flags[2] && !u_f1m.sp_wr_en_dual) f1_det[2] = f1_det[2] + 1;
            if (f1_dig !== f1_ref_dig)                                   f1_att[2] = f1_att[2] + 1;
            @(negedge clk); release u_f1m.u_dom_mul.r_p00;
        end

        // ---------------------------------------------------------------------
        // Class 3: Spurious Write-Enable Glitch in IDLE (200 trials)
        // ---------------------------------------------------------------------
        for (tr = 0; tr < 200; tr = tr + 1) begin
            pulse_rst;
            f1_ref_dig = f1_dig; cl_ref_dig = cl_dig;
            @(negedge clk);
            force u_f1m.sp_wr_en_raw = 1'b1;
            force u_clm.rf_wr_en_raw = 1'b1;
            @(posedge clk); #1;
            if (f1_score < 8'd63 && f1_flags[3] && !u_f1m.sp_wr_en_dual) f1_det[3] = f1_det[3] + 1;
            if (f1_dig !== f1_ref_dig)                                   f1_att[3] = f1_att[3] + 1;
            if (cl_score < 8'd63 && cl_flags[3] && !u_clm.rf_wr_en_dual) cl_det[3] = cl_det[3] + 1;
            if (cl_dig !== cl_ref_dig)                                   cl_att[3] = cl_att[3] + 1;
            @(negedge clk); release u_f1m.sp_wr_en_raw; release u_clm.rf_wr_en_raw;
        end

        // ---------------------------------------------------------------------
        // Class 4: Dual-Rail Gate Stuck-at-1 on wr_en_p (200 trials)
        // ---------------------------------------------------------------------
        for (tr = 0; tr < 200; tr = tr + 1) begin
            pulse_rst;
            @(negedge clk);
            force u_f1m.sp_wr_en_p = 1'b1;
            force u_clm.rf_wr_en_p = 1'b1;
            #1;
            if (u_f1m.sp_wr_en_dual === 1'b0) f1_det[4] = f1_det[4] + 1;
            if (u_clm.rf_wr_en_dual === 1'b0) cl_det[4] = cl_det[4] + 1;
            @(negedge clk); release u_f1m.sp_wr_en_p; release u_clm.rf_wr_en_p;
        end

        $display("\n============================================================================================");
        $display("  1,000-TRIAL FAULT CAMPAIGN ON DOM-MASKED KERNELS (f1_masked_secure_top & cl_masked_secure_top)");
        $display("============================================================================================");
        $display("Class 0 (FSM Illegal State)       : F1=%0d/200 (Att=%0d) | CL=%0d/200 (Att=%0d)", f1_det[0], f1_att[0], cl_det[0], cl_att[0]);
        $display("Class 1 (Zq Share Overflow)       : F1=%0d/200 (Att=%0d) | CL=%0d/200 (Att=%0d)", f1_det[1], f1_att[1], cl_det[1], cl_att[1]);
        $display("Class 2 (Stealthy DOM-DMR Fault)  : F1=%0d/200 (Att=%0d) | CL=%0d/200 (Att=%0d)", f1_det[2], f1_att[2], cl_det[2], cl_att[2]);
        $display("Class 3 (Spurious Write Glitch)   : F1=%0d/200 (Att=%0d) | CL=%0d/200 (Att=%0d)", f1_det[3], f1_att[3], cl_det[3], cl_att[3]);
        $display("Class 4 (Dual-Rail Stuck-at-1)    : F1=%0d/200 (Blocked) | CL=%0d/200 (Blocked)", f1_det[4], cl_det[4]);
        $display("--------------------------------------------------------------------------------------------");
        $display("TOTAL MASKED FAULT COVERAGE       : F1=%0d/1000 | CL=%0d/1000",
                 f1_det[0]+f1_det[1]+f1_det[2]+f1_det[3]+f1_det[4],
                 cl_det[0]+cl_det[1]+cl_det[2]+cl_det[3]+cl_det[4]);
        $display("BENIGN FALSE-ISOLATE (500 cycles) : F1=%0d/500  | CL=%0d/500", f1_fp, cl_fp);
        $display("============================================================================================\n");
        $finish;
    end
endmodule
`default_nettype wire
