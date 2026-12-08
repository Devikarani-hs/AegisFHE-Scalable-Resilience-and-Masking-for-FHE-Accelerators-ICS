`timescale 1ns/1ps
`default_nettype none
module tb_tvla;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst = 1'b1, f1_cv = 1'b0, cl_cv = 1'b0;
    reg [31:0] f1_cmd = 32'd0, cl_cmd = 32'd0;
    reg f1_c0v = 0, f1_c1v = 0, cl_c0v = 0, cl_c1v = 0;
    reg [31:0] f1_c0d = 0, f1_c1d = 0, cl_c0d = 0, cl_c1d = 0;

    wire f1b_cr, f1b_ir0, f1b_ir1, f1b_ov0, f1b_ov1, f1b_busy, f1b_done, f1b_err;
    wire [31:0] f1b_od0, f1b_od1;
    f1_kintex_top u_f1_base (
        .clk(clk), .rst(rst), .cmd_valid(f1_cv), .cmd_ready(f1b_cr), .cmd(f1_cmd),
        .ch0_in_valid(f1_c0v), .ch0_in_ready(f1b_ir0), .ch0_in_data(f1_c0d),
        .ch1_in_valid(f1_c1v), .ch1_in_ready(f1b_ir1), .ch1_in_data(f1_c1d),
        .ch0_out_valid(f1b_ov0), .ch0_out_ready(1'b1), .ch0_out_data(f1b_od0),
        .ch1_out_valid(f1b_ov1), .ch1_out_ready(1'b1), .ch1_out_data(f1b_od1),
        .busy(f1b_busy), .done(f1b_done), .error(f1b_err)
    );

    wire f1p_cr, f1p_ir0, f1p_ir1, f1p_ov0, f1p_ov1, f1p_busy, f1p_done, f1p_err, f1p_lock;
    wire [31:0] f1p_od0, f1p_od1;
    wire [7:0] f1p_score, f1p_act; wire [3:0] f1p_flags; wire [1:0] f1p_mode; wire [63:0] f1p_dig;
    f1_secure_top u_f1_prop (
        .clk(clk), .rst(rst), .cmd_valid(f1_cv), .cmd_ready(f1p_cr), .cmd(f1_cmd),
        .ch0_in_valid(f1_c0v), .ch0_in_ready(f1p_ir0), .ch0_in_data(f1_c0d),
        .ch1_in_valid(f1_c1v), .ch1_in_ready(f1p_ir1), .ch1_in_data(f1_c1d),
        .ch0_out_valid(f1p_ov0), .ch0_out_ready(1'b1), .ch0_out_data(f1p_od0),
        .ch1_out_valid(f1p_ov1), .ch1_out_ready(1'b1), .ch1_out_data(f1p_od1),
        .busy(f1p_busy), .done(f1p_done), .error(f1p_err),
        .trust_score(f1p_score), .trust_flags(f1p_flags), .trust_mode(f1p_mode),
        .safe_lockout(f1p_lock), .attest_digest(f1p_dig), .switching_activity(f1p_act)
    );

    wire clb_cr, clb_ir0, clb_ir1, clb_ov0, clb_ov1, clb_busy, clb_done, clb_err;
    wire [31:0] clb_od0, clb_od1;
    craterlake_kintex_top u_cl_base (
        .clk(clk), .rst(rst), .cmd_valid(cl_cv), .cmd_ready(clb_cr), .cmd(cl_cmd),
        .ch0_in_valid(cl_c0v), .ch0_in_ready(clb_ir0), .ch0_in_data(cl_c0d),
        .ch1_in_valid(cl_c1v), .ch1_in_ready(clb_ir1), .ch1_in_data(cl_c1d),
        .ch0_out_valid(clb_ov0), .ch0_out_ready(1'b1), .ch0_out_data(clb_od0),
        .ch1_out_valid(clb_ov1), .ch1_out_ready(1'b1), .ch1_out_data(clb_od1),
        .busy(clb_busy), .done(clb_done), .error(clb_err)
    );

    wire clp_cr, clp_ir0, clp_ir1, clp_ov0, clp_ov1, clp_busy, clp_done, clp_err, clp_lock, clp_dmr;
    wire [31:0] clp_od0, clp_od1;
    wire [7:0] clp_score, clp_act; wire [3:0] clp_flags; wire [1:0] clp_mode; wire [63:0] clp_dig;
    cl_secure_top u_cl_prop (
        .clk(clk), .rst(rst), .cmd_valid(cl_cv), .cmd_ready(clp_cr), .cmd(cl_cmd),
        .ch0_in_valid(cl_c0v), .ch0_in_ready(clp_ir0), .ch0_in_data(cl_c0d),
        .ch1_in_valid(cl_c1v), .ch1_in_ready(clp_ir1), .ch1_in_data(cl_c1d),
        .ch0_out_valid(clp_ov0), .ch0_out_ready(1'b1), .ch0_out_data(clp_od0),
        .ch1_out_valid(clp_ov1), .ch1_out_ready(1'b1), .ch1_out_data(clp_od1),
        .busy(clp_busy), .done(clp_done), .error(clp_err),
        .trust_score(clp_score), .trust_flags(clp_flags), .trust_mode(clp_mode),
        .safe_lockout(clp_lock), .dmr_ntt_active(clp_dmr),
        .attest_digest(clp_dig), .switching_activity(clp_act)
    );

    function [6:0] pop32;
        input [31:0] v; integer b;
        begin pop32 = 0; for (b = 0; b < 32; b = b + 1) pop32 = pop32 + v[b]; end
    endfunction

    reg [31:0] p_f1b = 0, p_f1p = 0, p_f1_sh = 0;
    reg [31:0] p_clb0 = 0, p_clb1 = 0, p_clb2 = 0, p_clb3 = 0;
    reg [31:0] p_clp0 = 0, p_clp1 = 0, p_clp2 = 0, p_clp3 = 0;
    reg [31:0] p_cl_sh0 = 0, p_cl_sh1 = 0, p_cl_sh2 = 0, p_cl_sh3 = 0;
    reg [15:0] p_f1_ctrl = 0, p_cl_ctrl = 0;
    reg [63:0] p_f1_dig = 0, p_cl_dig = 0;
    reg [7:0]  p_f1_act = 0, p_cl_act = 0;

    wire [31:0] cur_f1b = u_f1_base.u_controller.sp_wr_en ? u_f1_base.u_controller.sp_wr_data : p_f1b;
    wire [31:0] cur_f1p = u_f1_prop.sp_wr_en_dual         ? u_f1_prop.sp_wr_data_safe         : p_f1p;
    wire [15:0] cur_f1_ctrl = {f1p_score, f1p_flags, f1p_mode, f1p_lock, u_f1_prop.sp_wr_en_p};
    wire [15:0] cur_cl_ctrl = {clp_score, clp_flags, clp_mode, clp_lock, u_cl_prop.rf_wr_en_p};

    // Hypervisor control + 64-bit DICE attestation digest switching (must be operand-independent)
    wire [8:0] hd_f1hc = pop32({16'd0, cur_f1_ctrl ^ p_f1_ctrl}) +
                         pop32(f1p_dig[31:0] ^ p_f1_dig[31:0]) +
                         pop32(f1p_dig[63:32] ^ p_f1_dig[63:32]);
    wire [8:0] hd_clhc = pop32({16'd0, cur_cl_ctrl ^ p_cl_ctrl}) +
                         pop32(clp_dig[31:0] ^ p_cl_dig[31:0]) +
                         pop32(clp_dig[63:32] ^ p_cl_dig[63:32]);

    // Full datapath + shadow DMR + telemetry switching
    wire [8:0] hd_f1b = pop32(cur_f1b ^ p_f1b);
    wire [31:0] cur_f1_sh = (^u_f1_prop.sh_mul_y === 1'bx) ? 32'd0 : u_f1_prop.sh_mul_y;
    wire [8:0] hd_f1p = pop32(cur_f1p ^ p_f1p) +
                        pop32(cur_f1_sh ^ p_f1_sh) +
                        pop32({24'd0, f1p_act ^ p_f1_act}) + hd_f1hc;

    wire [8:0] hd_clb = pop32(u_cl_base.result[0] ^ p_clb0) + pop32(u_cl_base.result[1] ^ p_clb1) +
                        pop32(u_cl_base.result[2] ^ p_clb2) + pop32(u_cl_base.result[3] ^ p_clb3);
    wire [8:0] hd_clp = pop32(u_cl_prop.result[0] ^ p_clp0) + pop32(u_cl_prop.result[1] ^ p_clp1) +
                        pop32(u_cl_prop.result[2] ^ p_clp2) + pop32(u_cl_prop.result[3] ^ p_clp3) +
                        pop32(u_cl_prop.sh_mul_y[0] ^ p_cl_sh0) + pop32(u_cl_prop.sh_mul_y[1] ^ p_cl_sh1) +
                        pop32(u_cl_prop.sh_mul_y[2] ^ p_cl_sh2) + pop32(u_cl_prop.sh_mul_y[3] ^ p_cl_sh3) +
                        pop32({24'd0, clp_act ^ p_cl_act}) + hd_clhc;

    always @(posedge clk) begin
        if (rst) begin
            p_f1b <= 0; p_f1p <= 0; p_f1_sh <= 0;
            p_f1_ctrl <= 0; p_cl_ctrl <= 0; p_f1_dig <= 0; p_cl_dig <= 0;
            p_f1_act <= 0; p_cl_act <= 0;
            p_clb0 <= 0; p_clb1 <= 0; p_clb2 <= 0; p_clb3 <= 0;
            p_clp0 <= 0; p_clp1 <= 0; p_clp2 <= 0; p_clp3 <= 0;
            p_cl_sh0 <= 0; p_cl_sh1 <= 0; p_cl_sh2 <= 0; p_cl_sh3 <= 0;
        end else begin
            p_f1b <= cur_f1b; p_f1p <= cur_f1p; p_f1_sh <= cur_f1_sh;
            p_f1_ctrl <= cur_f1_ctrl; p_cl_ctrl <= cur_cl_ctrl;
            p_f1_dig <= f1p_dig; p_cl_dig <= clp_dig;
            p_f1_act <= f1p_act; p_cl_act <= clp_act;
            p_clb0 <= u_cl_base.result[0]; p_clb1 <= u_cl_base.result[1];
            p_clb2 <= u_cl_base.result[2]; p_clb3 <= u_cl_base.result[3];
            p_clp0 <= u_cl_prop.result[0]; p_clp1 <= u_cl_prop.result[1];
            p_clp2 <= u_cl_prop.result[2]; p_clp3 <= u_cl_prop.result[3];
            p_cl_sh0 <= u_cl_prop.sh_mul_y[0]; p_cl_sh1 <= u_cl_prop.sh_mul_y[1];
            p_cl_sh2 <= u_cl_prop.sh_mul_y[2]; p_cl_sh3 <= u_cl_prop.sh_mul_y[3];
        end
    end

    reg [31:0] prng = 32'h5A5A_2026;
    function [31:0] next_rng;
        input [31:0] s; reg [31:0] r;
        begin r = s ^ (s << 13); r = r ^ (r >> 17); next_rng = r ^ (r << 5); end
    endfunction

    task load_both; input is_fixed; input [3:0] bank;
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
                while (!f1b_ir0 || !clb_ir0) @(negedge clk);
                f1_c0d = val; f1_c0v = 1; cl_c0d = val; cl_c0v = 1;
                @(negedge clk); f1_c0v = 0; cl_c0v = 0;
            end
            while (f1b_busy || f1p_busy || clb_busy || clp_busy) @(negedge clk);
            @(negedge clk);
        end
    endtask

    integer fd, tr, cyc;
    localparam NUM_TRACES = 10000;
    localparam SAMPLE_CYC = 64;

    initial begin
        fd = $fopen("tvla_work/tvla_traces.csv", "w");
        $fdisplay(fd, "trace,is_fixed,cycle,f1_base,f1_prop,f1_hctrl,cl_base,cl_prop,cl_hctrl");
        rst = 1'b1; repeat(4) @(negedge clk); rst = 1'b0;

        for (tr = 0; tr < NUM_TRACES; tr = tr + 1) begin
            load_both((tr % 2 == 0), 4'd0);
            load_both((tr % 2 == 0), 4'd1);

            @(negedge clk);
            f1_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 5'd0, 11'd0}; f1_cv = 1;
            cl_cmd = {4'd6, 4'd2, 4'd0, 4'd1, 5'd0, 11'd0}; cl_cv = 1;
            @(negedge clk); f1_cv = 0; cl_cv = 0;

            for (cyc = 0; cyc < SAMPLE_CYC; cyc = cyc + 1) begin
                @(posedge clk); #1;
                $fdisplay(fd, "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
                          tr, (tr % 2 == 0) ? 1 : 0, cyc,
                          hd_f1b, hd_f1p, hd_f1hc, hd_clb, hd_clp, hd_clhc);
            end
            while (f1b_busy || f1p_busy || clb_busy || clp_busy) @(negedge clk);
        end
        $fclose(fd);
        $display("TVLA trace collection complete: %0d traces x %0d cycles.", NUM_TRACES, SAMPLE_CYC);
        $finish;
    end
endmodule
`default_nettype wire
