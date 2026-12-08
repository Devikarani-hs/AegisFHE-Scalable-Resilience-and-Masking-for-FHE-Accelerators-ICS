`timescale 1ns/1ps
`default_nettype none
// Self-checking reference bench. Vivado simulation top CraterLake_KCU116_tb.
// Add ONLY as Simulation Source. Run -all (default 1000ns is too short).
// Independent O(N^2) DFT oracle, integer CRT search, scatter automorphism.
module CraterLake_KCU116_tb;
    reg clk=0;always #5 clk=~clk;
    reg rst=1,cmd_valid=0;reg [31:0] cmd=0;
    wire cmd_ready,busy,done,error;
    reg ch0_in_valid=0,ch1_in_valid=0,ch0_out_ready=0,ch1_out_ready=0;
    reg [31:0] ch0_in_data=0,ch1_in_data=0;
    wire ch0_in_ready,ch1_in_ready,ch0_out_valid,ch1_out_valid;
    wire [31:0] ch0_out_data,ch1_out_data;
    craterlake_kintex_top dut(
        .clk(clk),.rst(rst),.cmd_valid(cmd_valid),.cmd_ready(cmd_ready),.cmd(cmd),
        .ch0_in_valid(ch0_in_valid),.ch0_in_ready(ch0_in_ready),.ch0_in_data(ch0_in_data),
        .ch1_in_valid(ch1_in_valid),.ch1_in_ready(ch1_in_ready),.ch1_in_data(ch1_in_data),
        .ch0_out_valid(ch0_out_valid),.ch0_out_ready(ch0_out_ready),.ch0_out_data(ch0_out_data),
        .ch1_out_valid(ch1_out_valid),.ch1_out_ready(ch1_out_ready),.ch1_out_data(ch1_out_data),
        .busy(busy),.done(done),.error(error));
    reg clk300=0;always #1.666667 clk300=~clk300;
    reg board_reset=1;wire [7:0] led;
    craterlake_kcu116_demo board_dut(.SYSCLK_300_P(clk300),.SYSCLK_300_N(~clk300),
                                   .CPU_RESET(board_reset),.GPIO_LED(led));
    initial begin #300;board_reset=0;end
    reg [31:0] a[0:15],b[0:15],c[0:15],expected[0:15],saved[0:15];
    integer checks=0,trial,i,j,z,op,n,t,board_passes;
    reg [31:0] acc,tmp,rs,random_state=32'h391ad217;
    reg [4:0] exponent;
    function [31:0] mm;
        input [31:0] x,y;reg [63:0] p,r;
        begin p=x*y;r=p%64'd12289;mm=r[31:0];end
    endfunction
    function [31:0] power;
        input [31:0] x;input integer e;
        integer k;reg [31:0] r;
        begin r=1;for(k=0;k<e;k=k+1) r=mm(r,x);power=r;end
    endfunction
    function [31:0] step;
        input [31:0] s;reg [31:0] r;
        begin r=s^(s<<13);r=r^(r>>17);step=r^(r<<5);end
    endfunction
    task fail;
        input [511:0] why;
        begin $display("FAIL: %0s t=%0t",why,$time);$fatal(1,"self-test failed");end
    endtask
    task issue;
        input [3:0] o,d,s0,s1;input [4:0] k;
        begin
            @(negedge clk);t=0;
            while(!cmd_ready && t<1000) begin @(negedge clk);t=t+1;end
            if(cmd_ready!==1'b1) fail("command timeout");
            cmd={o,d,s0,s1,k,11'd0};cmd_valid=1;
            @(negedge clk);cmd_valid=0;
        end
    endtask
    task complete;
        input integer want_error;
        begin
            t=0;while(done!==1'b1 && t<2000) begin @(negedge clk);t=t+1;end
            if(done!==1'b1) fail("completion timeout");
            if(error !== (want_error!=0)) fail("incorrect error status");
            checks=checks+1;
        end
    endtask
    task load_vector;
        input integer bank,channel,which;
        integer x;reg [31:0] v;
        begin
            issue(channel==0?4'd1:4'd2,bank[3:0],0,0,0);
            for(x=0;x<16;x=x+1) begin
                repeat(x%3+1) @(negedge clk);
                case(which) 0:v=a[x];1:v=b[x];default:v=c[x];endcase
                if(channel==0) begin ch0_in_valid=1;ch0_in_data=v;end
                else begin ch1_in_valid=1;ch1_in_data=v;end
                t=0;
                while((channel==0?ch0_in_ready:ch1_in_ready)!==1'b1 && t<1000) begin
                    @(negedge clk);t=t+1;
                end
                if(t==1000) fail("load timeout");
                @(negedge clk);ch0_in_valid=0;ch1_in_valid=0;
            end
            complete(0);
        end
    endtask
    task check_vector;
        input integer bank,channel;
        integer x,stall;reg [31:0] held,got;
        begin
            issue(channel==0?4'd3:4'd4,0,bank[3:0],0,0);
            for(x=0;x<16;x=x+1) begin
                t=0;
                while((channel==0?ch0_out_valid:ch1_out_valid)!==1'b1 && t<1000) begin
                    @(negedge clk);t=t+1;
                end
                if(t==1000) fail("store timeout");
                held=channel==0?ch0_out_data:ch1_out_data;
                for(stall=0;stall<x%4+1;stall=stall+1) begin
                    @(negedge clk);
                    if((channel==0?ch0_out_valid:ch1_out_valid)!==1'b1) fail("valid dropped while stalled");
                    if((channel==0?ch0_out_data:ch1_out_data)!==held) fail("payload changed while stalled");
                end
                got=channel==0?ch0_out_data:ch1_out_data;
                if(got!==expected[x]) begin
                    $display("bank=%0d index=%0d got=%0d expected=%0d",bank,x,got,expected[x]);
                    fail("reference mismatch");
                end
                if(channel==0) ch0_out_ready=1;else ch1_out_ready=1;
                @(negedge clk);ch0_out_ready=0;ch1_out_ready=0;checks=checks+1;
            end
            complete(0);
        end
    endtask
    task dft_reference;
        integer x,y;
        begin
            for(x=0;x<16;x=x+1) begin
                acc=0;
                for(y=0;y<16;y=y+1) acc=(acc+mm(a[y],power(5860,((2*x+1)*y)%32)))%12289;
                expected[x]=acc;saved[x]=acc;
            end
        end
    endtask
    task reset_core;
        begin
            @(negedge clk);rst=1;cmd_valid=0;ch0_in_valid=0;ch1_in_valid=0;
            ch0_out_ready=0;ch1_out_ready=0;
            repeat(4) @(negedge clk);rst=0;
            @(negedge clk);
            if(busy!==0 || cmd_ready!==1) fail("reset recovery");
        end
    endtask
    initial begin
        reset_core;
        for(trial=0;trial<5;trial=trial+1) begin
            for(i=0;i<16;i=i+1) begin
                random_state=step(random_state);a[i]=random_state%12289;
                random_state=step(random_state);b[i]=random_state%12289;
                random_state=step(random_state);c[i]=random_state%12289;
                if(trial==0) begin a[i]=i[31:0];b[i]=32'd2*i[31:0]+32'd3;c[i]=i[31:0];end
                if(trial==1) begin a[i]=12288;b[i]=12288;c[i]=12288;end
                if(trial==2) begin a[i]=0;b[i]=0;c[i]=0;end
            end
            load_vector(0,0,0);load_vector(1,1,1);load_vector(2,0,2);
            issue(5,3,0,1,0);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=(a[i]+b[i])%12289;
            check_vector(3,0);
            issue(6,3,0,1,0);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=mm(a[i],b[i]);
            check_vector(3,1);
            // Third bank=2 encodes command[15:12]=2 -> k field value4.
            issue(0,3,0,1,4);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=(mm(a[i],b[i])+c[i])%12289;
            check_vector(3,trial%2);
            for(n=0;n<2;n=n+1) begin
                issue(n==0?7:12,4,0,0,0);complete(0);dft_reference;check_vector(4,n);
                // NTT and inverse share the same vector register (alias test).
                issue(n==0?8:13,4,4,0,0);complete(0);
                for(i=0;i<16;i=i+1) expected[i]=a[i];
                check_vector(4,1-n);
            end
            // All 16 valid automorphism exponents, including zero coefficients.
            for(z=1;z<32;z=z+2) begin
                exponent=z[4:0];issue(9,5,0,0,exponent);complete(0);
                for(i=0;i<16;i=i+1) begin
                    j=(i*z)%32;expected[j%16]=(j>=16 && a[i]!=0)?12289-a[i]:a[i];
                end
                check_vector(5,trial%2);
            end
            issue(11,6,0,0,0);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=a[(i%4)*4+i/4];
            check_vector(6,0);
            issue(11,6,6,0,0);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=a[i];
            check_vector(6,1);
            // In-place addition reads all four elements before the batch write.
            issue(5,0,0,1,0);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=(a[i]+b[i])%12289;
            check_vector(0,0);
            $display("PASS vector trial %0d",trial);
        end
        // CRT checked against an integer with exactly the given residues.
        for(trial=0;trial<4;trial=trial+1) begin
            for(i=0;i<16;i=i+1) begin
                random_state=step(random_state);tmp=random_state%1649;
                a[i]=tmp%17;b[i]=tmp%97;c[i]=tmp;
            end
            load_vector(0,0,0);load_vector(1,1,1);
            issue(10,0,0,1,0);complete(0);
            for(i=0;i<16;i=i+1) expected[i]=c[i];
            check_vector(0,trial%2);
        end
        for(trial=0;trial<3;trial=trial+1) begin
            issue(14,7,0,0,trial[4:0]);complete(0);
            rs=(trial==0)?32'd1:(trial[31:0]<<11);
            for(i=0;i<16;i=i+1) begin rs=step(rs);expected[i]=rs%12289;end
            check_vector(7,trial%2);
        end
        issue(15,0,0,0,0);complete(1);
        issue(9,0,0,0,0);complete(1);
        issue(9,0,0,0,2);complete(1);
        // Abort partial LOAD, NTT compute, and a stalled STORE, then recover.
        issue(1,0,0,0,0);ch0_in_valid=1;ch0_in_data=3;
        repeat(5) @(negedge clk);reset_core;
        for(i=0;i<16;i=i+1) a[i]=i[31:0];
        load_vector(0,0,0);issue(7,1,0,0,0);
        repeat(25) @(negedge clk);reset_core;
        load_vector(0,0,0);issue(3,0,0,0,0);
        repeat(5) @(negedge clk);reset_core;
        load_vector(0,0,0);
        for(i=0;i<16;i=i+1) expected[i]=a[i];
        check_vector(0,0);
        // Check physical wrapper self-test and button-driven rerun.
        for(board_passes=0;board_passes<2;board_passes=board_passes+1) begin
            t=0;
            while(led[0]!==1'b1 && led[1]!==1'b1 && t<100000) begin
                @(negedge clk);t=t+1;
            end
            if(led[0]!==1'b1 || led[1]!==1'b0) fail("board BIST failed/timed out");
            if(board_passes==0) begin
                board_reset=1;repeat(30) @(negedge clk);board_reset=0;
                repeat(30) @(negedge clk);
            end
        end
        $display("ALL TESTS PASSED: %0d checks; board BIST passed twice",checks);
        $finish;
    end
    initial begin #5000000;fail("global watchdog");end
    // Valid stream data and status must be known after reset, RF can be uninitialized.
    always @(negedge clk) if(!rst) begin
        if((^{cmd_ready,busy,done,error,ch0_in_ready,ch1_in_ready,ch0_out_valid,ch1_out_valid})===1'bx)
            fail("unknown control signal");
        if(ch0_out_valid && (^ch0_out_data===1'bx)) fail("unknown channel0 payload");
        if(ch1_out_valid && (^ch1_out_data===1'bx)) fail("unknown channel1 payload");
    end
endmodule
`default_nettype wire
