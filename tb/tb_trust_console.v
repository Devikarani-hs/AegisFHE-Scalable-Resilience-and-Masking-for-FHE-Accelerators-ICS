`timescale 1ns/1ps
`default_nettype none
module tb_trust_console;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg rst = 1'b1, cmd_v = 1'b0;
    reg [31:0] cmd = 32'd0;
    wire cmd_r, busy, done, err, lock;
    wire [7:0] score, act;
    wire [3:0] flags;
    wire [1:0] mode;
    wire [63:0] digest;

    f1_secure_top dut (
        .clk(clk), .rst(rst), .cmd_valid(cmd_v), .cmd_ready(cmd_r), .cmd(cmd),
        .ch0_in_valid(1'b0), .ch0_in_ready(), .ch0_in_data(32'd0),
        .ch1_in_valid(1'b0), .ch1_in_ready(), .ch1_in_data(32'd0),
        .ch0_out_valid(), .ch0_out_ready(1'b1), .ch0_out_data(),
        .ch1_out_valid(), .ch1_out_ready(1'b1), .ch1_out_data(),
        .busy(busy), .done(done), .error(err),
        .trust_score(score), .trust_flags(flags), .trust_mode(mode),
        .safe_lockout(lock), .attest_digest(digest), .switching_activity(act)
    );

    integer cyc = 0;
    task show_state; input [8*26-1:0] label;
        begin
            @(posedge clk); #1; cyc = cyc + 1;
            $display(" %4d | %-26s |  %b  |   %2d / 63   |  %0d   |    %0d    | %016h",
                     cyc, label, flags, score, mode, lock, digest);
        end
    endtask

    initial begin
        $display("\n==========================================================================================");
        $display("  Cyc | Event                      | Flags | Trust Score | Mode | Lockout | Attest Digest");
        $display("==========================================================================================");

        rst = 1'b1; repeat(2) @(negedge clk); rst = 1'b0;

        // Phase 1: Nominal clean operation
        repeat(2) show_state("Clean Nominal");

        // Phase 2: Single-cycle transient fault + recovery (63 -> 59 -> 60..63)
        @(negedge clk); force dut.state = 4'd14;
        show_state("Inject FSM Fault (1 cyc)");
        @(negedge clk); release dut.state;
        repeat(4) show_state("Clean Recovery (+1/cyc)");

        // Phase 3: Sustained fault burst -> Mode 1 at cycle 4 (m*=4), Lockout at cycle 6
        @(negedge clk); force dut.sp_wr_en_raw = 1'b1; // Spurious write glitch
        show_state("Sustained Fault #1");
        show_state("Sustained Fault #2");
        show_state("Sustained Fault #3");
        show_state("Sustained Fault #4 (m*=4)");
        show_state("Sustained Fault #5");
        show_state("Sustained Fault #6 (LOCK)");
        @(negedge clk); release dut.sp_wr_en_raw;

        // Phase 4: Verify score stays frozen and lockout is sticky
        repeat(5) show_state("Post-Lockout (Frozen)");
        $display("==========================================================================================\n");
        $finish;
    end
endmodule
`default_nettype wire
