`timescale 1ns/1ps
`default_nettype none
module F1_KCU116_tb;
    reg clk=1'b0; always #5 clk=~clk; 
    reg rst=1'b1;

    wire [7:0] t_score; wire [3:0] t_flags; wire [7:0] t_activity;

    f1_kintex_top dut(
        .clk(clk),.rst(rst),.cmd_valid(1'b0),.cmd_ready(),.cmd(32'd0),
        .ch0_in_valid(1'b0),.ch0_in_ready(),.ch0_in_data(32'd0),
        .ch1_in_valid(1'b0),.ch1_in_ready(),.ch1_in_data(32'd0),
        .ch0_out_valid(),.ch0_out_ready(1'b0),.ch0_out_data(),
        .ch1_out_valid(),.ch1_out_ready(1'b0),.ch1_out_data(),
        .busy(),.done(),.error(),
        .trust_score(t_score),.trust_flags(t_flags),.switching_activity(t_activity));

    // Fault Injection Task (Forces a combinational wire to guarantee instant recovery)
    task inject_wire_fault;
        begin
            @(negedge clk);
            force dut.u_controller.sp_wr_en_raw = 1'b1; // Trigger a spurious write fault
            
            @(negedge clk); // Allow exactly one active posedge to sample the fault
            
            release dut.u_controller.sp_wr_en_raw;      // Wire instantly snaps back to 0
            repeat(2) @(negedge clk);                   
        end
    endtask

    initial begin
        $display("\n=======================================================");
        $display("   CONTINUOUS HARDWARE TRUST SCORE SCALING");
        $display("=======================================================\n");

        // Release reset to initialize at 100
        rst = 1; #20; rst = 0; #20;
        $display("-> INITIAL STATE: Secure Baseline");
        $display("   Result: Trust Score = %0d/100\n", t_score);

        $display("-> INJECTION 1: Transient SEU (Active exactly 1 clock cycle)");
        inject_wire_fault();
        $display("   Result: Trust Score = %0d/100 (Quarantined)\n", t_score);

        $display("-> INJECTION 2: Second Anomaly (Active exactly 1 clock cycle)");
        inject_wire_fault();
        $display("   Result: Trust Score = %0d/100 (Suspicious)\n", t_score);

        $display("-> INJECTION 3: High-Risk Threat (Active exactly 1 clock cycle)");
        inject_wire_fault();
        $display("   Result: Trust Score = %0d/100 (Critical Warning)\n", t_score);

        $display("-> INJECTION 4: Sustained Attack (Active exactly 1 clock cycle)");
        inject_wire_fault();
        $display("   Result: Trust Score = %0d/100 (System Compromised / Halted)\n", t_score);

        $display("=======================================================\n");
        $finish;
    end
endmodule

// Dummy stubs for Vivado primitives required by compilation
module IBUFDS #(parameter DIFF_TERM="FALSE", parameter IBUF_LOW_PWR="FALSE", parameter IOSTANDARD="LVDS") (input wire I, IB, output wire O); assign O=I; endmodule
module BUFGCE_DIV #(parameter integer BUFGCE_DIVIDE=4) (input wire I, CE, CLR, output reg O=1'b0);
    integer clk_count=0; always @(posedge I or posedge CLR) begin if (CLR) begin clk_count<=0;O<=0;end else if (CE) begin if(clk_count==0) O<=1; else if(clk_count==BUFGCE_DIVIDE/2) O<=0; if(clk_count==BUFGCE_DIVIDE-1) clk_count<=0; else clk_count<=clk_count+1; end end endmodule
`default_nettype wire
