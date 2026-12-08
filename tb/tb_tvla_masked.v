`timescale 1ns/1ps
`default_nettype none
module tb_tvla_masked;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst = 1'b1, f1_cv = 1'b0, cl_cv = 1'b0;
    reg [31:0] f1_cmd = 32'd0, cl_cmd = 32'd0;
    reg f1_c0v = 0, cl_c0v = 0, f1_c0or = 0, cl_c0or = 0;
    reg [31:0] f1_c0d = 0, cl_c0d = 0;

    // 1. Unmasked F1 Baseline
    wire f1u_cr, f1u_ir0, f1u_ov0, f1u_busy, f1u_done, f1u_err;
    wire [31:0] f1u_od0;
    f1_kintex_top u_f1_unmasked (
        .clk(clk), .rst(rst), .cmd_valid(f1_cv), .cmd_ready(f1u_cr), .cmd(f1_cmd),
        .ch0_in_valid(f1_c0v), .ch0_in_ready(f1u_ir0), .ch0_in_data(f1_c0d),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(f1u_ov0), .ch0_out_ready(f1_c0or), .ch0_out_data(f1u_od0),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(f1u_busy), .done(f1u_done), .error(f1u_err)
    );

    // 2. DOM-Masked + Trust-Hardened F1
    wire f1m_cr, f1m_ir0, f1m_ov0, f1m_busy, f1m_done, f1m_err, f1m_lock;
    wire [31:0] f1m_od0;
    wire [7:0] f1m_score, f1m_act; wire [3:0] f1m_flags; wire [1:0] f1m_mode; wire [63:0] f1m_dig;
    f1_masked_secure_top u_f1_masked (
        .clk(clk), .rst(rst), .cmd_valid(f1_cv), .cmd_ready(f1m_cr), .cmd(f1_cmd),
        .ch0_in_valid(f1_c0v), .ch0_in_ready(f1m_ir0), .ch0_in_data(f1_c0d),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(f1m_ov0), .ch0_out_ready(f1_c0or), .ch0_out_data(f1m_od0),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(f1m_busy), .done(f1m_done), .error(f1m_err),
        .trust_score(f1m_score), .trust_flags(f1m_flags), .trust_mode(f1m_mode),
        .safe_lockout(f1m_lock), .attest_digest(f1m_dig), .switching_activity(f1m_act)
    );

    // 3. Unmasked CraterLake Baseline
    wire clu_cr, clu_ir0, clu_ov0, clu_busy, clu_done, clu_err;
    wire [31:0] clu_od0;
    craterlake_kintex_top u_cl_unmasked (
        .clk(clk), .rst(rst), .cmd_valid(cl_cv), .cmd_ready(clu_cr), .cmd(cl_cmd),
        .ch0_in_valid(cl_c0v), .ch0_in_ready(clu_ir0), .ch0_in_data(cl_c0d),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(clu_ov0), .ch0_out_ready(cl_c0or), .ch0_out_data(clu_od0),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(clu_busy), .done(clu_done), .error(clu_err)
    );

    // 4. DOM-Masked + Trust-Hardened CraterLake
    wire clm_cr, clm_ir0, clm_ov0, clm_busy, clm_done, clm_err, clm_lock;
    wire [31:0] clm_od0;
    wire [7:0] clm_score, clm_act; wire [3:0] clm_flags; wire [1:0] clm_mode; wire [63:0] clm_dig;
    cl_masked_secure_top u_cl_masked (
        .clk(clk), .rst(rst), .cmd_valid(cl_cv), .cmd_ready(clm_cr), .cmd(cl_cmd),
        .ch0_in_valid(cl_c0v), .ch0_in_ready(clm_ir0), .ch0_in_data(cl_c0d),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(clm_ov0), .ch0_out_ready(cl_c0or), .ch0_out_data(clm_od0),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(clm_busy), .done(clm_done), .error(clm_err),
        .trust_score(clm_score), .trust_flags(clm_flags), .trust_mode(clm_mode),
        .safe_lockout(clm_lock), .attest_digest(clm_dig), .switching_activity(clm_act)
    );

    function [6:0] pop14;
        input [13:0] v; integer b;
        begin pop14 = 0; for (b = 0; b < 14; b = b + 1) pop14 = pop14 + v[b]; end
    endfunction

    // Previous-cycle registers for Hamming-distance power proxy
    reg [13:0] p_f1u = 0, p_f1m0 = 0, p_f1m1 = 0;
    reg [13:0] p_clu0 = 0, p_clu1 = 0, p_clu2 = 0, p_clu3 = 0;
    reg [13:0] p_clm00 = 0, p_clm01 = 0, p_clm10 = 0, p_clm11 = 0;
    reg [13:0] p_clm20 = 0, p_clm21 = 0, p_clm30 = 0, p_clm31 = 0;

    wire [13:0] cur_f1u  = u_f1_unmasked.u_controller.sp_wr_en ? u_f1_unmasked.u_controller.sp_wr_data[13:0] : p_f1u;
    wire [13:0] cur_f1m0 = u_f1_masked.sp_wr_en_dual ? u_f1_masked.sp_wr_s0_safe[13:0] : p_f1m0;
    wire [13:0] cur_f1m1 = u_f1_masked.sp_wr_en_dual ? u_f1_masked.sp_wr_s1_safe[13:0] : p_f1m1;

    wire [7:0] hd_f1u = pop14(cur_f1u ^ p_f1u);
    wire [7:0] hd_f1m = pop14(cur_f1m0 ^ p_f1m0) + pop14(cur_f1m1 ^ p_f1m1);

    wire [7:0] hd_clu = pop14(u_cl_unmasked.result[0][13:0] ^ p_clu0) +
                        pop14(u_cl_unmasked.result[1][13:0] ^ p_clu1) +
                        pop14(u_cl_unmasked.result[2][13:0] ^ p_clu2) +
                        pop14(u_cl_unmasked.result[3][13:0] ^ p_clu3);

    wire [7:0] hd_clm = pop14(u_cl_masked.res_s0[0] ^ p_clm00) + pop14(u_cl_masked.res_s1[0] ^ p_clm01) +
                        pop14(u_cl_masked.res_s0[1] ^ p_clm10) + pop14(u_cl_masked.res_s1[1] ^ p_clm11) +
                        pop14(u_cl_masked.res_s0[2] ^ p_clm20) + pop14(u_cl_masked.res_s1[2] ^ p_clm21) +
                        pop14(u_cl_masked.res_s0[3] ^ p_clm30) + pop14(u_cl_masked.res_s1[3] ^ p_clm31);

    always @(posedge clk) begin
        if (rst) begin
            p_f1u<=0; p_f1m0<=0; p_f1m1<=0;
            p_clu0<=0; p_clu1<=0; p_clu2<=0; p_clu3<=0;
            p_clm00<=0; p_clm01<=0; p_clm10<=0; p_clm11<=0;
            p_clm20<=0; p_clm21<=0; p_clm30<=0; p_clm31<=0;
        end else begin
            p_f1u<=cur_f1u; p_f1m0<=cur_f1m0; p_f1m1<=cur_f1m1;
            p_clu0<=u_cl_unmasked.result[0][13:0]; p_clu1<=u_cl_unmasked.result[1][13:0];
            p_clu2<=u_cl_unmasked.result[2][13:0]; p_clu3<=u_cl_unmasked.result[3][13:0];
            p_clm00<=u_cl_masked.res_s0[0]; p_clm01<=u_cl_masked.res_s1[0];
            p_clm10<=u_cl_masked.res_s0[1]; p_clm11<=u_cl_masked.res_s1[1];
            p_clm20<=u_cl_masked.res_s0[2]; p_clm21<=u_cl_masked.res_s1[2];
            p_clm30<=u_cl_masked.res_s0[3]; p_clm31<=u_cl_masked.res_s1[3];
        end
    end

    reg [31:0] prng = 32'h5A5A_2026;
    function [31:0] next_rng;
        input [31:0] s; reg [31:0] r;
        begin r = s ^ (s << 13); r = r ^ (r >> 17); next_rng = r ^ (r << 5); end
    endfunction

    task load_all; input is_fixed; input [3:0] bank;
        integer i; reg [31:0] val;
        begin
            @(negedge clk);
            f1_cmd = {4'd1, bank, 4'd0, 4'd0, 5'd0, 11'd0}; f1_cv = 1;
            cl_cmd = {4'd1, bank, 4'd0, 4'd0, 5'd0, 11'd0}; cl_cv = 1;
            @(negedge clk); f1_cv = 0; cl_cv = 0;
            for (i = 0; i < 16; i = i + 1) begin
                prng = next_rng(prng);
                val = is_fixed ? ((bank == 4'd0) ? (32'd100 + i*17) : (32'd500 + i*23))
                               : (prng % 32'd12289);
                @(negedge clk);
                while (!f1u_ir0 || !f1m_ir0 || !clu_ir0 || !clm_ir0) @(negedge clk);
                f1_c0d = val; f1_c0v = 1; cl_c0d = val; cl_c0v = 1;
                @(negedge clk); f1_c0v = 0; cl_c0v = 0;
            end
            while (f1u_busy || f1m_busy || clu_busy || clm_busy) @(negedge clk);
            @(negedge clk);
        end
    endtask

    integer fd, tr, cyc, i, f1_err_cnt, cl_err_cnt;
    localparam NUM_TRACES = 10000; // 5,000 Fixed + 5,000 Random
    localparam SAMPLE_CYC = 80;    // Covers full F1 (5 cyc x 16) and CL (4 cyc x 4)

    initial begin
        rst = 1'b1; repeat(4) @(negedge clk); rst = 1'b0;

        // Functional self-check: verify DOM-masked VMUL matches Unmasked VMUL bit-for-bit
        load_all(1'b1, 4'd0);
        load_all(1'b1, 4'd1);
        @(negedge clk);
        f1_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 5'd0, 11'd0}; f1_cv = 1;
        cl_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 5'd0, 11'd0}; cl_cv = 1;
        @(negedge clk); f1_cv = 0; cl_cv = 0;
        while (f1u_busy || f1m_busy || clu_busy || clm_busy) @(negedge clk);

        // Read back bank 2 via STORE0 and compare
        @(negedge clk);
        f1_cmd = {4'd3, 4'd0, 4'd2, 4'd0, 5'd0, 11'd0}; f1_cv = 1;
        cl_cmd = {4'd3, 4'd0, 4'd2, 4'd0, 5'd0, 11'd0}; cl_cv = 1;
        @(negedge clk); f1_cv = 0; cl_cv = 0;
        f1_err_cnt = 0; cl_err_cnt = 0;
        for (i = 0; i < 16; i = i + 1) begin
            while (!f1u_ov0 || !f1m_ov0 || !clu_ov0 || !clm_ov0) @(negedge clk);
            if (f1m_od0 !== f1u_od0) f1_err_cnt = f1_err_cnt + 1;
            if (clm_od0 !== clu_od0) cl_err_cnt = cl_err_cnt + 1;
            f1_c0or = 1; cl_c0or = 1; @(negedge clk); f1_c0or = 0; cl_c0or = 0;
            @(negedge clk);
        end
        while (f1u_busy || f1m_busy || clu_busy || clm_busy) @(negedge clk);
        $display("[FUNC CHECK] F1 DOM-Masked VMUL mismatches=%0d/16 (Trust=%0d/63, Flags=%b)",
                 f1_err_cnt, f1m_score, f1m_flags);
        $display("[FUNC CHECK] CL DOM-Masked VMUL mismatches=%0d/16 (Trust=%0d/63, Flags=%b)",
                 cl_err_cnt, clm_score, clm_flags);

        // Collect 10,000 Fixed-vs-Random TVLA traces
        fd = $fopen("tvla_work/tvla_masked_traces.csv", "w");
        $fdisplay(fd, "trace,is_fixed,cycle,f1_unmasked,f1_masked,cl_unmasked,cl_masked");

        for (tr = 0; tr < NUM_TRACES; tr = tr + 1) begin
            load_all((tr % 2 == 0), 4'd0);
            load_all((tr % 2 == 0), 4'd1);

            @(negedge clk);
            f1_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 5'd0, 11'd0}; f1_cv = 1;
            cl_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 5'd0, 11'd0}; cl_cv = 1;
            @(negedge clk); f1_cv = 0; cl_cv = 0;

            for (cyc = 0; cyc < SAMPLE_CYC; cyc = cyc + 1) begin
                @(posedge clk); #1;
                $fdisplay(fd, "%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                          tr, (tr % 2 == 0) ? 1 : 0, cyc,
                          hd_f1u, hd_f1m, hd_clu, hd_clm);
            end
            while (f1u_busy || f1m_busy || clu_busy || clm_busy) @(negedge clk);
        end
        $fclose(fd);
        $display("Masked TVLA trace collection complete: %0d traces x %0d cycles.", NUM_TRACES, SAMPLE_CYC);
        $finish;
    end
endmodule
`default_nettype wire
