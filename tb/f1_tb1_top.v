`timescale 1ns/1ps
`default_nettype none
// Single self-checking Verilog-2001 bench for both the accelerator core
// and physical KCU116 board top. Vivado Simulation Top = F1_KCU116_tb.
// Functional tests: both logical memory channels, mod add/mul, known-answer
// 16-point negacyclic NTT, inverse roundtrip, sigma_5 automorphism,
// output-stream backpressure, invalid command detection, and live X checks.
// IMPORTANT: Vivado defaults to run 1000ns; use restart; run -all to finish.
// The board test starts after an ~6.8 us power-on counter (37.5 MHz).
module F1_KCU116_tb;
    reg clk=1'b0;
    always #5 clk=~clk; // 100 MHz simulation clock, NOT a timing sign-off
    reg rst=1'b1;
    reg cmd_valid=1'b0;
    wire cmd_ready;
    reg [31:0] cmd=32'd0;
    reg ch0_in_valid=1'b0, ch1_in_valid=1'b0;
    reg [31:0] ch0_in_data=32'd0, ch1_in_data=32'd0;
    wire ch0_in_ready, ch1_in_ready;
    wire ch0_out_valid, ch1_out_valid;
    reg ch0_out_ready=1'b0, ch1_out_ready=1'b0;
    wire [31:0] ch0_out_data, ch1_out_data;
    wire busy,done,error;
    integer i,pos,checks; // Removed unused, never-assigned j (always X in waves).
    reg [31:0] expected[0:255];
    reg [31:0] expected_ntt[0:15];


    // Full board demonstrator on an independent 300 MHz differential system clock.
    // In Vivado, IBUFDS and BUFGCE_DIV are supplied by the UNISIM library.
    reg clk300_p = 1'b0;
    wire clk300_n = ~clk300_p;
    always #1.6665 clk300_p = ~clk300_p; // 300.03 MHz simulated source
    reg board_reset = 1'b1;
    wire [7:0] board_led;
    f1_kcu116_demo board_dut (
        .SYSCLK_300_P(clk300_p), .SYSCLK_300_N(clk300_n),
        .CPU_RESET(board_reset), .GPIO_LED(board_led)
    );
    initial begin
        #300 board_reset = 1'b0;
    end

    f1_kintex_top dut(
        .clk(clk),.rst(rst),.cmd_valid(cmd_valid),.cmd_ready(cmd_ready),.cmd(cmd),
        .ch0_in_valid(ch0_in_valid),.ch0_in_ready(ch0_in_ready),.ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid),.ch1_in_ready(ch1_in_ready),.ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_valid),.ch0_out_ready(ch0_out_ready),.ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_valid),.ch1_out_ready(ch1_out_ready),.ch1_out_data(ch1_out_data),
        .busy(busy),.done(done),.error(error));

    task fail;
        input [255:0] why;
        begin
            $display("FAIL: %s at t=%0t",why,$time);
            $finish;
        end
    endtask

    task issue;
        input [3:0] op,dst,src0,src1;
        input [4:0] k;
        integer timeout;
        begin
            @(negedge clk);
            timeout=0;
            while (cmd_ready !== 1'b1 && timeout<5000) begin
                @(negedge clk); timeout=timeout+1;
            end
            if (cmd_ready !== 1'b1) fail("command timeout");
            cmd={op,dst,src0,src1,k,11'd0};
            cmd_valid=1;
            @(negedge clk);
            cmd_valid=0;
        end
    endtask

    task push;
        input integer channel;
        input [31:0] value;
        integer timeout;
        begin
            @(negedge clk);
            timeout=0;
            if (channel==0) begin
                while (ch0_in_ready !== 1'b1 && timeout<5000) begin
                    @(negedge clk); timeout=timeout+1;
                end
                if (ch0_in_ready !== 1'b1) fail("channel 0 input timeout");
                ch0_in_data=value;ch0_in_valid=1;
                @(negedge clk);
                ch0_in_valid=0;
            end else begin
                while (ch1_in_ready !== 1'b1 && timeout<5000) begin
                    @(negedge clk); timeout=timeout+1;
                end
                if (ch1_in_ready !== 1'b1) fail("channel 1 input timeout");
                ch1_in_data=value;ch1_in_valid=1;
                @(negedge clk);
                ch1_in_valid=0;
            end
        end
    endtask

    task wait_success;
        integer timeout;
        begin
            timeout=0;
            while (done !== 1'b1 && timeout<5000) begin
                @(negedge clk);timeout=timeout+1;
            end
            if (done !== 1'b1) fail("completion timeout");
            if (error !== 1'b0) fail("unexpected command error");
        end
    endtask

    task read_and_check;
        input integer channel,bank;
        integer x,timeout;
        reg [31:0] actual;
        begin
            for (x=0;x<16;x=x+1) begin
                @(negedge clk);
                // Deliberately backpressure the producer with varying delays.
                if (x%3 == 1) repeat(2) @(negedge clk);
                if (channel==0) ch0_out_ready=1;
                else ch1_out_ready=1;
                timeout=0;
                while (((channel==0) ? ch0_out_valid : ch1_out_valid) !== 1'b1
                       && timeout<5000) begin
                    @(negedge clk);timeout=timeout+1;
                end
                if (timeout==5000) fail("read timeout");
                actual=(channel==0)?ch0_out_data:ch1_out_data;
                if (actual !== expected[bank*16+x]) begin
                    $display("MISMATCH bank=%0d index=%0d got=%0d exp=%0d",
                              bank,x,actual,expected[bank*16+x]);
                    fail("incorrect polynomial coefficient");
                end
                checks=checks+1;
                @(negedge clk);
                ch0_out_ready=0;ch1_out_ready=0;
            end
        end
    endtask

    task store_and_verify;
        input integer channel,bank;
        begin
            if (channel==0) issue(4'd3,4'd0,bank,4'd0,5'd0);
            else issue(4'd4,4'd0,bank,4'd0,5'd0);
            read_and_check(channel,bank);
            wait_success;
            $display("PASS bank %0d streamed on channel %0d",bank,channel);
        end
    endtask

    initial begin
        checks=0;
        pos=0;
        // Clear the entire checker table, including otherwise unused entries.
        // This avoids misleading X values if the 256-word array is expanded.
        for (i=0;i<256;i=i+1) expected[i]=32'd0;
        // Known-answer vector for [0,1,...,15] using psi=5860,q=12289.
        expected_ntt[0]=3849; expected_ntt[1]=3079;
        expected_ntt[2]=3025; expected_ntt[3]=11343;
        expected_ntt[4]=1436; expected_ntt[5]=2784;
        expected_ntt[6]=11528; expected_ntt[7]=11662;
        expected_ntt[8]=3800; expected_ntt[9]=9992;
        expected_ntt[10]=9181; expected_ntt[11]=9401;
        expected_ntt[12]=11650; expected_ntt[13]=9424;
        expected_ntt[14]=1031; expected_ntt[15]=7416;
        for (i=0;i<16;i=i+1) begin
            expected[0*16+i]=i;
            expected[1*16+i]=(i*2+3);
            expected[2*16+i]=(i+(i*2+3))%12289;
            expected[3*16+i]=(i*(i*2+3))%12289;
            expected[4*16+i]=expected_ntt[i];
            expected[5*16+i]=i;
            expected[6*16+i]=0;
        end
        for (i=0;i<16;i=i+1) begin
            pos=(5*i)%32;
            if (pos<16) expected[6*16+pos]=i;
            else expected[6*16+(pos-16)]=(i==0) ? 0 : 12289-i;
        end
        repeat(5) @(negedge clk);
        rst=0;

        // Load two polynomial vectors using separate logical input channels.
        issue(4'd1,4'd0,4'd0,4'd0,5'd0);
        for(i=0;i<16;i=i+1) push(0,expected[0*16+i]);
        wait_success;
        issue(4'd2,4'd1,4'd0,4'd0,5'd0);
        for(i=0;i<16;i=i+1) push(1,expected[1*16+i]);
        wait_success;

        // Modulo-q vector addition & multiplication, with both channel outputs.
        issue(4'd5,4'd2,4'd0,4'd1,5'd0);
        wait_success;
        store_and_verify(0,2);
        issue(4'd6,4'd3,4'd0,4'd1,5'd0);
        wait_success;
        store_and_verify(1,3);

        // Forward NTT with external known-answer vector and inverse roundtrip.
        issue(4'd7,4'd4,4'd0,4'd0,5'd0);
        wait_success;
        store_and_verify(0,4);
        issue(4'd8,4'd5,4'd4,4'd0,5'd0);
        wait_success;
        store_and_verify(1,5);

        // Automorphism sigma_5 in R_q[x]/(x^16+1).
        issue(4'd9,4'd6,4'd0,4'd0,5'd5);
        wait_success;
        store_and_verify(0,6);

        // Even k is invalid (automorphisms require odd k).
        issue(4'd9,4'd7,4'd0,4'd0,5'd4);
        if (done !== 1'b1 || error !== 1'b1)
            fail("invalid even automorphism key not rejected");
        checks=checks+1;
        $display("PASS: %0d core checks; load/store, add, mul, NTT, INTT, sigma_5 and errors",checks);
        // Verify the physically constrained top-level self-test as well.
        wait((board_led[0] === 1'b1) || (board_led[1] === 1'b1));
        if ((board_led[0] !== 1'b1) || (board_led[1] !== 1'b0))
            fail("KCU116 board LED self-test failed");
        if (board_led[7:4] !== 4'd12)
            fail("KCU116 board BIST did not complete all 12 stages");
        $display("PASS: KCU116 board self-test LEDs=%h",board_led);
        $display("ALL TESTS PASSED: core and board top");
        $finish;
    end
    // Guard the live control protocol against real unknowns after reset.
    // A data bus is only meaningful while its accompanying VALID is high;
    // unused internal RAM locations and idle datapaths may legitimately be X.
    always @(negedge clk) begin
        if (rst === 1'b0) begin
            if ((cmd_ready !== 1'b0 && cmd_ready !== 1'b1) ||
                (busy !== 1'b0 && busy !== 1'b1) ||
                (done !== 1'b0 && done !== 1'b1) ||
                (error !== 1'b0 && error !== 1'b1) ||
                (ch0_out_valid !== 1'b0 && ch0_out_valid !== 1'b1) ||
                (ch1_out_valid !== 1'b0 && ch1_out_valid !== 1'b1) ||
                (ch0_in_ready !== 1'b0 && ch0_in_ready !== 1'b1) ||
                (ch1_in_ready !== 1'b0 && ch1_in_ready !== 1'b1))
                fail("X/Z on an active control signal after reset");
            if (ch0_out_valid === 1'b1 && (^ch0_out_data === 1'bx))
                fail("X/Z on channel 0 data while out_valid=1");
            if (ch1_out_valid === 1'b1 && (^ch1_out_data === 1'bx))
                fail("X/Z on channel 1 data while out_valid=1");
        end
    end
    initial begin
        #250000;
        fail("global simulation watchdog timeout; run -all to finish tests");
    end
endmodule
`ifdef F1_SIM_PRIMITIVES
// Simulator-only primitive models: NEVER include these in FPGA synthesis.
module IBUFDS #(parameter DIFF_TERM="FALSE", parameter IBUF_LOW_PWR="FALSE",
                parameter IOSTANDARD="LVDS")
       (input wire I, IB, output wire O);
    assign O=I;
endmodule
module BUFGCE_DIV #(parameter integer BUFGCE_DIVIDE=4)
       (input wire I, CE, CLR, output reg O=1'b0);
    integer clk_count=0;
    always @(posedge I or posedge CLR) begin
      if (CLR) begin clk_count<=0;O<=0;end
      else if (CE) begin
        if(clk_count==0) O<=1;
        else if(clk_count==BUFGCE_DIVIDE/2) O<=0;
        if(clk_count==BUFGCE_DIVIDE-1) clk_count<=0;
        else clk_count<=clk_count+1;
      end
    end
endmodule
`endif
`default_nettype wire
