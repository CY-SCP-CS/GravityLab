`timescale 1ns/1ps
// Exercise board-level I2C, key scanning, motion, LCD and the two cascaded 595s.
// Use the real 12 MHz bus clock; shorten only key scanning and physics intervals.
module tb_board;
    reg clk=0,rst_n=0;
    always #41.667 clk=~clk;
    reg [3:0] sw=0, keys=0;
    reg [1:0] key_row=0;
    tri1 scl,sda;
    reg pull_data=0;
    bufif1 data_pin(sda, 1'b0, pull_data);
    tri1 [3:0] rows;
    wire [3:0] columns = {4{rows[key_row]}} | ~keys;
    wire [7:0] leds;
    wire bl,rn,cs,ck,mosi,dc,ss,sd,sr;
    Course_work_26 #(.STEP_CYCLES(1200),.ROW_CYCLES(10)) dut(
        clk,rst_n,sw,columns,rows,scl,sda,leds,bl,rn,cs,ck,mosi,dc,ss,sd,sr,1'b1,,1'b1,1'b1,1'b1,,,,);
    wire ready=dut.ready,fault=dut.fault;
    wire signed [15:0] rx=dut.sensor.raw_x,ry=dut.sensor.raw_y,rz=dut.sensor.raw_z;
    integer samples=0,pulses=0,words=0,spi=0;
    always @(posedge clk) if (dut.sensor.raw_valid) samples=samples+1;
    reg [15:0] serial;
    always @(posedge ss) begin serial={serial[14:0],sd}; pulses=pulses+1; end
    always @(posedge sr) begin
        if (pulses!=16 || (words==0 && serial!==16'h3f7f) ||
            (words==1 && serial!==16'h5bbf)) begin
            $display("FAIL 595: %h at %d",serial,words); $finish;
        end
        pulses=0; words=words+1;
    end
    always @(posedge ck) begin
        if (cs!==0 || bl!==1 || rn!==1) begin $display("FAIL LCD"); $finish; end
        spi=spi+1;
    end
    task push;
        input [3:0] k;
        begin
            @(negedge clk); keys=k; repeat(110) @(negedge clk);
            keys=0; repeat(110) @(negedge clk);
        end
    endtask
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

    // 用四组读数填满滑动平均，再按 K2 清除上一次测试的惯性。
    // 仿真中设置的零偏是 (8,-6)，每轴偏离 80 个计数对应 Q8 的 20。
    task check_tilt;
        input signed [15:0] raw_x,raw_y;
        input signed [19:0] expected_x,expected_y;
        begin
            repeat(4) sample(raw_x,raw_y);
            push(2);
            repeat(6500) @(negedge clk);
            if (dut.gx!==expected_x || dut.gy!==expected_y ||
                (expected_x==0 && dut.lab.vx!==0) ||
                (expected_x>0 && dut.lab.vx<=0) || (expected_x<0 && dut.lab.vx>=0) ||
                (expected_y==0 && dut.lab.vy!==0) ||
                (expected_y>0 && dut.lab.vy<=0) || (expected_y<0 && dut.lab.vy>=0)) begin
                $display("FAIL board tilt: raw=(%0d,%0d) g=(%0d,%0d) v=(%0d,%0d)",
                         raw_x,raw_y,dut.gx,dut.gy,dut.lab.vx,dut.lab.vy);
                $finish;
            end
            $display("Board tilt: raw=(%0d,%0d) g=(%0d,%0d) v=(%0d,%0d)",
                     raw_x,raw_y,dut.gx,dut.gy,dut.lab.vx,dut.lab.vy);
        end
    endtask

    initial begin
        #2000 rst_n=1;
        configure;
        push(1);
        if (!dut.busy || !dut.calibrating) begin $display("FAIL K1"); $finish; end
        repeat(64) sample(8,-6);
        if (dut.calibrating || dut.sensor.bx!==8 || dut.sensor.by!==-6 ||
            dut.x!==160 || dut.y!==120) begin $display("FAIL calibration"); $finish; end
        sample(8,-6);
        if (dut.lab.vx!==0 || dut.lab.vy!==0) begin $display("FAIL drift"); $finish; end
        check_tilt(88,-6,20,0);    // 右
        check_tilt(-72,-6,-20,0);  // 左
        check_tilt(8,74,0,-20);    // 上
        check_tilt(8,-86,0,20);    // 下
        // 传感器两次轮询之间实际检查 EEPROM 器件地址、指针、重复 START 和 NACK。
        push(4);
        fork
            push(4);
            begin
                start_bit; receive_byte('ha0,0); receive_byte('hc9,0);
                start_bit; receive_byte('ha1,0); send_byte(0,1); stop_bit;
            end
        join
        if (dut.hold || dut.fault) begin $display("FAIL EEPROM load"); $finish; end
        push(8); push(8); push(8);
        if (dut.selection!==3) begin $display("FAIL level 4"); $finish; end
        key_row=2; push(1);
        if (!dut.editing) begin $display("FAIL K9"); $finish; end
        key_row=1; push(4);
        if (dut.walls!==2) begin $display("FAIL K7"); $finish; end
        key_row=2; push(1);
        key_row=3; push(4);
        key_row=2; push(4);
        if (dut.friction!=2 || dut.gain!=1) begin $display("FAIL K15 K11"); $finish; end
        key_row=3; push(4);
        key_row=2; push(2);
        if (dut.gain!=0 || dut.friction!=2) begin $display("FAIL K10"); $finish; end
        push(4);
        key_row=3; push(1);
        if (dut.settings[3:2]!=1) begin $display("FAIL K13"); $finish; end
        fork
            push(8);
            begin
                start_bit; receive_byte('ha0,0); receive_byte('hc9,0);
                receive_byte(0,1); stop_bit;
            end
        join
        if (dut.status!=12 || dut.hold || dut.fault) begin $display("FAIL EEPROM NACK"); $finish; end
        key_row=0; push(4);
        sample(8,-6);
        start_bit; receive_byte('ha6,1); stop_bit;
        if (!fault || dut.gx!==0 || !dut.update) begin $display("FAIL disconnect"); $finish; end
        push(2);
        if (dut.x!==160 || dut.lab.vx!==0 || dut.sensor.bx!==8)
            begin $display("FAIL K2"); $finish; end
        sw=9; repeat(12000) @(negedge clk);
        if (dut.x<=160) begin $display("FAIL switches"); $finish; end
        push(4); push(2);
        repeat(1200*248) @(negedge clk);
        if (dut.landed!==7 || dut.digits!==32'h01000101)
            begin $display("FAIL Earth"); $finish; end
        push(8);
        if (dut.digits!==32'h00380163) begin $display("FAIL Mars"); $finish; end
        push(8);
        if (dut.digits!==32'h00170247) begin $display("FAIL Moon"); $finish; end
        push(4);
        if (!dut.maze || dut.status!=12) begin $display("FAIL maze"); $finish; end
        push(8);
        if (dut.selection!=1 || dut.digits!=0) begin $display("FAIL maze level"); $finish; end
        push(4);
        if (dut.maze || dut.mode!==0 || spi<100000 || words<300)
            begin $display("FAIL outputs"); $finish; end
        // 自定义关第一行第二格已被堵住。先向下再向右，验证通关和查榜。
        push(4); push(4); push(8); push(8); push(8);
        sw=13;
        repeat(1200*100) @(negedge clk);
        sw=9;
        repeat(1200*170) @(negedge clk);
        if (!dut.won || dut.assisted) begin $display("FAIL custom win %d,%d",dut.x,dut.y); $finish; end
        key_row=2; push(8);
        if (dut.ranking!=1 || dut.best!==dut.maze_digits[19:0] || dut.best==0)
            begin $display("FAIL custom ranking"); $finish; end
        // Timeout and bias retention are tested separately in tb_inputs.
        sw=0;
        repeat(5) @(negedge clk);
        if (dut.gx!==0 || dut.gy!==0 || !dut.offline)
            begin $display("FAIL leave switches"); $finish; end
        $display("PASS tb_board samples=%d frames595=%d SPIbits=%d",samples,words,spi);
        $finish;
    end
    initial begin #1000000000; $display("FAIL timeout"); $finish; end
endmodule
