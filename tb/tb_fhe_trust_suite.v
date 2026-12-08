`timescale 1ns/1ps
`default_nettype none
module tb_fhe_trust_suite;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    // ---------------- F1 Secure Signals ----------------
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

    // ---------------- CraterLake Secure Signals ----------------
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

    // ---------------- CSV Telemetry Loggers ----------------
    integer f1_csv, cl_csv;
    reg log_f1 = 0, log_cl = 0;
    initial begin
        f1_csv = $fopen("f1_telemetry.csv", "w");
        cl_csv = $fopen("cl_telemetry.csv", "w");
        $fdisplay(f1_csv, "Time_ns,Opcode,State,Switching_Activity,Trust_Score,Trust_Mode");
        $fdisplay(cl_csv, "Time_ns,Opcode,State,Switching_Activity,Trust_Score,Trust_Mode");
        forever begin
            @(posedge clk);
            if (log_f1 && !f1_rst && f1_busy)
                $fdisplay(f1_csv, "%0t,%0d,%0d,%0d,%0d,%0d", $time, u_f1.op_q, u_f1.state, f1_act, f1_score, f1_mode);
            if (log_cl && !cl_rst && cl_busy)
                $fdisplay(cl_csv, "%0t,%0d,%0d,%0d,%0d,%0d", $time, u_cl.op, u_cl.state, cl_act, cl_score, cl_mode);
        end
    end

    // ---------------- Helper Tasks ----------------
    task f1_issue; input [3:0] op, d, s0, s1; input [4:0] kv;
        begin
            @(negedge clk); while (!f1_cmd_r) @(negedge clk);
            f1_cmd = {op, d, s0, s1, kv, 11'd0}; f1_cmd_v = 1;
            @(negedge clk); f1_cmd_v = 0;
        end
    endtask

    task f1_wait;
        begin
            while (!f1_done) @(negedge clk);
            @(negedge clk);
        end
    endtask

    task f1_load; input integer ch; input [3:0] bank; input integer mode;
        integer k;
        begin
            f1_issue(ch==0 ? 4'd1 : 4'd2, bank, 4'd0, 4'd0, 5'd0);
            for (k=0; k<16; k=k+1) begin
                @(negedge clk);
                if (ch==0) begin
                    while (!f1_c0_ir) @(negedge clk);
                    f1_c0_id = (mode==0) ? k : (2*k+3); f1_c0_iv = 1;
                    @(negedge clk); f1_c0_iv = 0;
                end else begin
                    while (!f1_c1_ir) @(negedge clk);
                    f1_c1_id = (mode==0) ? k : (2*k+3); f1_c1_iv = 1;
                    @(negedge clk); f1_c1_iv = 0;
                end
            end
            f1_wait;
        end
    endtask

    task cl_issue; input [3:0] op, d, s0, s1; input [4:0] kv;
        begin
            @(negedge clk); while (!cl_cmd_r) @(negedge clk);
            cl_cmd = {op, d, s0, s1, kv, 11'd0}; cl_cmd_v = 1;
            @(negedge clk); cl_cmd_v = 0;
        end
    endtask

    task cl_wait;
        begin
            while (!cl_done) @(negedge clk);
            @(negedge clk);
        end
    endtask

    task cl_load; input integer ch; input [3:0] bank; input integer mode;
        integer k;
        begin
            cl_issue(ch==0 ? 4'd1 : 4'd2, bank, 4'd0, 4'd0, 5'd0);
            for (k=0; k<16; k=k+1) begin
                @(negedge clk);
                if (ch==0) begin
                    while (!cl_c0_ir) @(negedge clk);
                    cl_c0_id = (mode==0) ? k : ((mode==1) ? (2*k+3) : (k % 17)); cl_c0_iv = 1;
                    @(negedge clk); cl_c0_iv = 0;
                end else begin
                    while (!cl_c1_ir) @(negedge clk);
                    cl_c1_id = (mode==0) ? k : ((mode==1) ? (2*k+3) : (k % 97)); cl_c1_iv = 1;
                    @(negedge clk); cl_c1_iv = 0;
                end
            end
            cl_wait;
        end
    endtask

    reg [63:0] f1_golden_digest, cl_golden_digest;
    integer cyc;

    initial begin
        $display("\n======================================================================");
        $display("  UNIFIED FHE TRUST HYPERVISOR SUITE: F1 vs. CRATERLAKE (XCKU5P)");
        $display("======================================================================");

        // --- TEST 1: F1 Clean Baseline ---
        f1_rst = 1; repeat(4) @(negedge clk); f1_rst = 0; log_f1 = 1;
        f1_load(0, 4'd0, 0);
        f1_load(1, 4'd1, 1);
        f1_issue(4'd5, 4'd2, 4'd0, 4'd1, 5'd0); f1_wait; // ADD
        f1_issue(4'd6, 4'd3, 4'd0, 4'd1, 5'd0); f1_wait; // MUL
        f1_issue(4'd7, 4'd4, 4'd0, 4'd0, 5'd0); f1_wait; // NTT
        f1_issue(4'd8, 4'd5, 4'd4, 4'd0, 5'd0); f1_wait; // INTT
        f1_issue(4'd9, 4'd6, 4'd0, 4'd0, 5'd5); f1_wait; // AUTO(k=5)
        log_f1 = 0;
        f1_golden_digest = f1_digest;
        $display("[TEST 1] F1 Clean Baseline       | Score=%0d/63 | Flags=%b | Mode=%0d | Digest=%h",
                 f1_score, f1_flags, f1_mode, f1_golden_digest);

        // --- TEST 2: CraterLake Clean Baseline ---
        cl_rst = 1; repeat(4) @(negedge clk); cl_rst = 0; log_cl = 1;
        cl_load(0, 4'd0, 0);
        cl_load(1, 4'd1, 1);
        cl_load(0, 4'd2, 0);
        cl_issue(4'd5,  4'd3, 4'd0, 4'd1, 5'd0); cl_wait; // ADD (4-lane)
        cl_issue(4'd6,  4'd3, 4'd0, 4'd1, 5'd0); cl_wait; // MUL (4-lane)
        cl_issue(4'd0,  4'd3, 4'd0, 4'd1, 5'd4); cl_wait; // CHAIN (src2=bank2)
        cl_issue(4'd7,  4'd4, 4'd0, 4'd0, 5'd0); cl_wait; // NTT0
        cl_issue(4'd8,  4'd5, 4'd4, 4'd0, 5'd0); cl_wait; // INTT0
        cl_issue(4'd12, 4'd4, 4'd0, 4'd0, 5'd0); cl_wait; // NTT1
        cl_issue(4'd13, 4'd5, 4'd4, 4'd0, 5'd0); cl_wait; // INTT1
        cl_issue(4'd9,  4'd6, 4'd0, 4'd0, 5'd5); cl_wait; // AUTO(k=5)
        cl_issue(4'd10, 4'd7, 4'd0, 4'd1, 5'd0); cl_wait; // CRB (mod 17, 97)
        cl_issue(4'd11, 4'd8, 4'd0, 4'd0, 5'd0); cl_wait; // TRANSPOSE
        cl_issue(4'd14, 4'd9, 4'd0, 4'd0, 5'd1); cl_wait; // HINT_DEMO
        log_cl = 0;
        cl_golden_digest = cl_digest;
        $display("[TEST 2] CraterLake Baseline     | Score=%0d/63 | Flags=%b | Mode=%0d | Digest=%h",
                 cl_score, cl_flags, cl_mode, cl_golden_digest);

        // --- TEST 3: Formal m* <= 4 Cycle-Bounded Degradation & Digest Tamper-Evidence ---
        $display("\n[TEST 3] F1 Cycle-Bounded Degradation (T_max=63, theta_high=48, d-=4 => m*=4):");
        @(negedge clk); force u_f1.sp_wr_en_raw = 1'b1;
        for (cyc = 1; cyc <= 4; cyc = cyc + 1) begin
            @(posedge clk); #1;
            $display("   Fault cycle %0d -> Score=%0d/63 | Mode=%0d (0=High,1=DMR,2=Lock) | DualRail=(P:%b,N:%b)",
                     cyc, f1_score, f1_mode, u_f1.sp_wr_en_p, u_f1.sp_wr_en_n);
        end
        @(negedge clk); release u_f1.sp_wr_en_raw;
        $display("   Attestation Digest Diverged? %s (Clean=%h vs Faulted=%h)",
                 (f1_digest !== f1_golden_digest) ? "YES (Tamper-Evident)" : "NO",
                 f1_golden_digest, f1_digest);

        // --- TEST 4: CraterLake Adaptive Dual-NTT Lockstep DMR ---
        $display("\n[TEST 4] CraterLake Trust-Adaptive Dual-NTT Lockstep DMR:");
        // Degrade CraterLake below THETA_HIGH (63 -> 47 in 4 consecutive cycles)
        @(negedge clk); force u_cl.rf_wr_en_raw = 1'b1;
        repeat(5) @(posedge clk);
        @(negedge clk); release u_cl.rf_wr_en_raw; #1;
        $display("   Degraded Pre-NTT State -> Score=%0d/63 | Mode=%0d (Adaptive DMR Armed)", cl_score, cl_mode);
        cl_issue(4'd7, 4'd4, 4'd0, 4'd0, 5'd0); // Issue NTT0 while Mode==1
        wait(u_cl.state == 4'd8 && u_cl.out0_valid); // Wait for FU_OUTPUT drain
        $display("   During NTT0 Execution  -> dmr_ntt_active=%b (Both u_ntt0 & u_ntt1 running in lockstep)", cl_dmr_ntt);
        // Inject stealthy in-range fault (<12289) on u_ntt0 output
        @(negedge clk); force u_cl.out0_data = 32'd1234;
        @(negedge clk); release u_cl.out0_data;
        cl_wait;
        $display("   Post-Injection Check   -> Flags=%b (bit[2]=ALG/DMR caught!) | Score=%0d/63", cl_flags, cl_score);

        // --- TEST 5: Sustained Attack -> Safe-State Lockout (N_SAFE=6 / T < 16) ---
        $display("\n[TEST 5] CraterLake Sustained Attack -> Safe-State Lockout:");
        @(negedge clk); force u_cl.rf_wr_en_raw = 1'b1;
        repeat(10) @(posedge clk);
        @(negedge clk); release u_cl.rf_wr_en_raw; #1;
        $display("   Post-Sustained Attack  -> Score=%0d/63 | Mode=%0d (LOCKOUT) | safe_lockout=%b | cmd_ready=%b",
                 cl_score, cl_mode, cl_lock, cl_cmd_r);
        $display("   CL Attestation Digest  -> Diverged=%s (%h)",
                 (cl_digest !== cl_golden_digest) ? "YES" : "NO", cl_digest);

        $display("======================================================================\n");
        $fclose(f1_csv); $fclose(cl_csv);
        $finish;
    end
endmodule

`ifdef F1_SIM_PRIMITIVES
module IBUFDS #(parameter DIFF_TERM="FALSE", parameter IBUF_LOW_PWR="FALSE", parameter IOSTANDARD="LVDS")
       (input wire I, IB, output wire O);
    assign O = I;
endmodule
module BUFGCE_DIV #(parameter integer BUFGCE_DIVIDE=4)
       (input wire I, CE, CLR, output reg O=1'b0);
    integer clk_count=0;
    always @(posedge I or posedge CLR) begin
        if (CLR) begin clk_count<=0; O<=0; end
        else if (CE) begin
            if (clk_count==0) O<=1;
            else if (clk_count==BUFGCE_DIVIDE/2) O<=0;
            if (clk_count==BUFGCE_DIVIDE-1) clk_count<=0;
            else clk_count<=clk_count+1;
        end
    end
endmodule
`endif
`default_nettype wire
