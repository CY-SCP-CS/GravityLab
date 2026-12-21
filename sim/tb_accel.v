`timescale 1ns/1ps
// Simulation only. Run tb_accel until $finish. No vendor libraries.
module tb_accel;
    reg clk=0, rst_n=0, req=0, trial=0;
    always #250 clk=~clk;
    tri1 scl,sda;
    reg pull_data=0, stall=0;
    bufif1 data_pin(sda, 1'b0, pull_data);
    bufif1 clock_pin(scl, 1'b0, stall);
    wire busy,done,ready,fault,held,valid,rv;
    wire signed [19:0] gx,gy;
    wire signed [15:0] rx,ry,rz;
    gravity_input #(.CLK_HZ(2000000)) dut(clk,rst_n,req,1'b0,trial,scl,sda,
        busy,done,ready,fault,held,gx,gy,valid,rx,ry,rz,rv,1'b0,1'b0,8'd0,8'd0,,,);
    integer samples=0, updates=0;
    reg prev=0;
    always @(negedge clk) if (rst_n) begin
        if (rv) samples=samples+1;
        if (valid) updates=updates+1;
        if ((prev && valid) || (busy && valid)) begin
            $display("FAIL valid timing"); $finish;
        end
        prev=valid;
    end
    task start_bit;
        begin
            @(negedge sda);
            if (scl!==1) begin $display("FAIL START"); $finish; end
            @(negedge scl);
        end
    endtask
    task receive_byte;
        input [7:0] expected;
        input nack;
        integer i;
        reg [7:0] b;
        begin
            for (i=7;i>=0;i=i-1) begin
                @(posedge scl); b[i]=sda; @(negedge scl);
            end
            if (b!==expected) begin
                $display("FAIL register transfer %h expected %h",b,expected); $finish;
            end
            #50 pull_data=!nack;
            @(posedge scl); @(negedge scl); #50 pull_data=0;
        end
    endtask
    task send_byte;
        input [7:0] b;
        input last;
        integer i;
        begin
            for (i=7;i>=0;i=i-1) begin
                #50 pull_data=!b[i]; @(posedge scl); @(negedge scl);
            end
            #50 pull_data=0; @(posedge scl);
            if (sda!==last) begin $display("FAIL master ACK"); $finish; end
            @(negedge scl);
        end
    endtask
    task stop_bit;
        begin
            @(posedge scl); @(posedge sda); #10000;
            if (scl!==1) begin $display("FAIL STOP"); $finish; end
        end
    endtask
    task header;
        input [7:0] a;
        begin
            start_bit; receive_byte(8'ha6,0); receive_byte(a,0);
            start_bit; receive_byte(8'ha7,0);
        end
    endtask
    task write_reg;
        input [7:0] a,d;
        begin
            start_bit; receive_byte(8'ha6,0); receive_byte(a,0);
            receive_byte(d,0); stop_bit;
        end
    endtask
    task configure;
        begin
            header(0); send_byte(8'he5,1); stop_bit;
            write_reg('h2d,0); write_reg('h31,0);
            write_reg('h2c,'h0a); write_reg('h2d,8);
            if (ready!==1) begin $display("FAIL init"); $finish; end
        end
    endtask
    task burst;
        begin
            header('h30); send_byte('h80,1); stop_bit; header('h32);
        end
    endtask
    task sample;
        input signed [15:0] x,y;
        integer old;
        begin
            old=samples;
            burst;
            send_byte(x[7:0],0); send_byte(x[15:8],0);
            send_byte(y[7:0],0); send_byte(y[15:8],0);
            send_byte(0,0); send_byte(1,1); stop_bit;
            if (samples!=old+1 || rx!==x || ry!==y || rz!==256 || fault!==0)
                begin $display("FAIL XYZ"); $finish; end
        end
    endtask
    task pose;
        input signed [15:0] x,y;
        input signed [19:0] ex,ey;
        integer old;
        begin
            old=updates;
            repeat(4) sample(x,y);
            $display("raw=(%d,%d,%d) Q8=(%d,%d)",rx,ry,rz,gx,gy);
            if (gx!==ex || gy!==ey || updates!=old+4)
                begin $display("FAIL pose"); $finish; end
        end
    endtask
    task rejected;
        begin
            if (fault!==1 || samples!=0 || updates!=0)
                begin $display("FAIL invalid frame"); $finish; end
        end
    endtask
    initial begin
        #2000 rst_n=1;
        start_bit; receive_byte('ha6,1); stop_bit; rejected;
        header(0); send_byte('h00,1); stop_bit; rejected;
        configure;
        header('h30); send_byte(0,1); stop_bit;
        // Missing tail: SCL stuck after the first byte.
        burst; send_byte(5,0); stall=1; #1200000 stall=0; rejected;
        configure;
        // Invalid sign extension in Y.
        burst; send_byte(1,0); send_byte(0,0); send_byte(0,0);
        send_byte(8'h44,0); send_byte(0,0); send_byte(1,1); stop_bit; rejected;
        configure;
        @(negedge clk); req=1; @(negedge clk); req=0;
        repeat(63) sample(9,-7);
        if (busy!==1 || updates!=0) begin $display("FAIL busy"); $finish; end
        fork
            sample(-55,57);
            begin
                @(posedge done); @(negedge clk);
                if (busy!==0 || dut.bx!==16'sd8 || dut.by!==-16'sd6)
                    begin $display("FAIL offsets"); $finish; end
            end
        join
        if (done!==0 || updates!=0) begin $display("FAIL done"); $finish; end
        pose(11,-9,0,0); pose(88,-6,20,0); pose(-72,-6,-20,0);
        pose(8,74,0,20); pose(8,-86,0,-20);
        repeat(4) sample(-72,-6);
        trial=1; sample(-72,-6);
        if (held!==0) begin $display("FAIL left capture"); $finish; end
        repeat(4) sample(88,-6);
        if (held!==1 || gx!==10 || gy!==0) begin $display("FAIL capture"); $finish; end
        pose(-72,74,10,0);
        trial=0; pose(-72,74,-20,20);
        $display("PASS tb_accel"); $finish;
    end
    initial begin #1500000000; $display("FAIL timeout"); $finish; end
endmodule
