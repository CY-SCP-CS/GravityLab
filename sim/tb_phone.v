`timescale 1ns/1ps
// 模拟 ESP 的串口引脚，不直接改动被测模块内部寄存器。
module tb_phone;
    reg clk=0, rst=1, rx=1, demo=0;
    always #5 clk=!clk;
    wire tx, active, phone, update;
    reg test_maze=0,test_box=0,test_trial=0;
    reg [1:0] test_kind=0;
    reg anchored=1,attached=1;
    integer trial_fd,round_no;
    wire [6:0] map_addr;
    reg [2:0] map_data;
    // 同步读口模型。序号 1 读第 0 行的第 5..9 列。
    always @(posedge clk) map_data<=map_addr[2:0]-3'd4;
    reg [3:0] test_status=12;
    wire [3:0] remote, keys;
    wire signed [7:0] ax, ay;
    wire signed [19:0] gx, gy;
    reg [3:0] physical=0;
    localparam DIV=10;
    phone_control controls(clk,rst,demo,1'b0,active,1'b0,20'sd7,-20'sd5,
        ax,ay,physical,remote,phone,update,keys,gx,gy);
    phone_link #(.DIV(DIV),.BOOT(1600),.TIMEOUT(25000),.EXPIRE(30000)) dut(
        clk,rst,rx,tx,active,remote,ax,ay,test_trial,1'b0,phone,demo,1'b0,1'b0,
        test_status,9'd301,8'd120,gx,gy,-20'sd384,20'sd768,
        8'd192,8'd150,8'd90,24'hf7a365,2'd1,3'd3,test_maze,32'h01204628,64'd0,8'd0,,test_box,7'h24,12'h840,16'h8210,map_addr,map_data,test_kind,7'h12,anchored,attached);
    // 同一条 RX 也送入真实整机。仅缩短等待时间与仿真步长。
    tri1 scl,sda;
    wire [3:0] rows;
    wire [7:0] lights;
    wire bl,rn,cs,ck,mosi,dc,ss,sd,sr,board_tx;
    Course_work_26 #(.STEP_CYCLES(40)) board(
        clk,!rst,4'd0,4'hf,rows,scl,sda,lights,bl,rn,cs,ck,mosi,dc,ss,sd,sr,rx,board_tx,1'b1,1'b1,1'b1,,,,);
    defparam board.wireless.DIV=10;
    defparam board.wireless.BOOT=1600;
    defparam board.wireless.EXPIRE=30000;
    integer count=0, pulses=0, checks=0, cursor=0, i, fd;
    reg [7:0] logdata[0:1023];
    reg [7:0] value, sum;
    always @(posedge clk) if (remote==4) pulses=pulses+1;
    task check;
        input yes;
        begin
            checks=checks+1;
            if (yes!==1) begin
                $display("mode %b started %b landed %b scores %h sel %d status %d gx %d",board.mode,board.started,board.landed,board.scores,board.selection,board.status,board.gx);
                $display("FAIL phone check %d time=%t",checks,$time);
                $finish;
            end
        end
    endtask
    // 独立采样 UART 输出，核对起始位、数据和停止位。
    integer bit_index;
    initial forever begin
        @(negedge tx);
        repeat(DIV+DIV/2) @(negedge clk);
        for(bit_index=0;bit_index<8;bit_index=bit_index+1) begin
            value[bit_index]=tx;
            repeat(DIV) @(negedge clk);
        end
        check(tx);
        logdata[count]=value;
        count=count+1;
    end
    task put;
        input [7:0] b;
        integer n;
        begin
            rx=0;
            repeat(DIV) @(negedge clk);
            for(n=0;n<8;n=n+1) begin
                rx=b[n];
                repeat(DIV) @(negedge clk);
            end
            rx=1;
            repeat(DIV) @(negedge clk);
        end
    endtask
    task send_text;
        input [511:0] s;
        integer n;
        begin
            for(n=63;n>=0;n=n-1) if(s[n*8+:8]!=0) put(s[n*8+:8]);
        end
    endtask
    // 二进制数据可以含有零字节，必须发送完整的七个字节。
    task send_frame;
        input [55:0] s;
        integer n;
        begin
            for(n=6;n>=0;n=n-1) put(s[n*8+:8]);
        end
    endtask
    task expect_line;
        input [511:0] s;
        integer n;
        begin
            for(n=63;n>=0;n=n-1) if(s[n*8+:8]!=0) begin
                wait(count>cursor);
                check(logdata[cursor]==s[n*8+:8]);
                cursor=cursor+1;
            end
            repeat(12) @(negedge clk);
        end
    endtask
    localparam EOL=16'h0d0a;
    task ack;
        begin send_text({"OK",EOL}); end
    endtask
    task reply;
        begin
            expect_line({"AT+CIPSEND=2,22",EOL});
            ack;
            put(">");
            wait(count>=cursor+22);
            sum=0;
            for(i=0;i<21;i=i+1) sum=sum+logdata[cursor+i];
            check(sum==logdata[cursor+21]);
            check(logdata[cursor]=="G" && logdata[cursor+1]=="L");
            check(logdata[cursor+2]==1);
            if (test_trial) begin
                check(logdata[cursor+3]==5);
                check(logdata[cursor+8]==test_kind && logdata[cursor+9]==128);
                fd=trial_fd;
            end else if (test_box) begin
                check(logdata[cursor+3]==132);
                check(logdata[cursor+11][3:0]==14 && logdata[cursor+13][3:0]==3);
                check(logdata[cursor+11][7:4]==9 && logdata[cursor+13][7:4]==2);
                check(logdata[cursor+6]==8'h49);
                check({logdata[cursor+19],logdata[cursor+18]}==16'h58d1);
                check(logdata[cursor+4]==8'h81 && logdata[cursor+20]==8'h40);
                fd=$fopen("results/sandbox_frame.hex","w");
            end else begin
            if (test_maze) check(logdata[cursor+3]==68);
            else check(logdata[cursor+3]==4);
            check(logdata[cursor+5]==45 && logdata[cursor+6]==1);
            check(logdata[cursor+8]==8'he0 && logdata[cursor+9]==16);
            if (test_maze) fd=$fopen("results/maze_frame.hex","w");
            else fd=$fopen("results/telemetry.hex","w");
            end
            for(i=0;i<22;i=i+1) $fdisplay(fd,"%02x",logdata[cursor+i]);
            if (!test_trial) $fclose(fd);
            cursor=cursor+22;
            repeat(10) @(negedge clk);
            send_text({"SEND OK",EOL});
        end
    endtask
    initial begin
        repeat(5) @(negedge clk);
        rst=0;
        expect_line({"AT+RST",EOL});
        send_text({"ready",EOL});
        expect_line({"ATE0",EOL}); ack;
        expect_line({"AT+SYSSTORE=0",EOL}); send_text({"ERROR",EOL});
        expect_line({"AT+CWMODE_CUR=2",EOL}); ack;
        expect_line({"AT+CWSAP_CUR=",8'h22,"GravityLab-08",8'h22,",",8'h22,"GL8n7Q4m29",8'h22,",6,3,1",EOL}); ack;
        expect_line({"AT+CIPMODE=0",EOL}); ack;
        expect_line({"AT+CIPMUX=1",EOL}); ack;
        expect_line({"AT+CIPSERVER=1,8765",EOL}); ack;
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0114e01005);
        check(!phone && pulses==0);
        send_text("+IPD,2,3:");
        send_text(24'ha55a01);
        send_text("+IPD,2,4:");
        send_text(32'h14e01004);
        check(phone && gx==-32 && gy==16 && pulses==1);
        check(board.mode && board.phone);
        reply;
        test_maze=1; test_status=15;
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0114e01004);
        reply;
        test_maze=0; test_box=1;
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0114e01004);
        reply;
        test_box=0;
        test_trial=1; test_status=8;
        trial_fd=$fopen("results/trial_frames.hex","w");
        for (round_no=0;round_no<4;round_no=round_no+1) begin
            test_kind=round_no[1:0];
            send_text("+IPD,2,7:");
            send_frame(56'ha55a0114e01004);
            reply;
        end
        $fclose(trial_fd);
        test_trial=0; test_status=12;
        send_text("+IPD,2,14:");
        send_frame(56'ha55a0114e01004);
        send_frame(56'ha55a0114e01004);
        check(pulses==1);
        check(board.mode);
        // 手机 K9 依次切换四项实验。每次换项应当清零。
        for (round_no=0;round_no<4;round_no=round_no+1) begin
            send_text("+IPD,2,7:");
            send_frame({16'ha55a,8'd32+round_no[7:0],24'h390000,8'h58+round_no[7:0]});
            check(board.trial_kind==((round_no+1)%4) && !board.started);
        end
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0212000013);
        repeat(10000) @(negedge clk);
        check(board.started && board.landed==7 && board.scores==24'hf7a365);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a031800001a);
        check(board.selection==1);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0414000017);
        check(!board.mode && board.maze && board.status==13);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0918000020);
        check(board.selection==1 && board.maze);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0b3500003f);
        check(board.playback==1);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0c37000042);
        check(board.playback==0);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0d3e00004a);
        check(board.mute);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0a1400001d);
        check(!board.mode && !board.maze && board.status==12);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0510200034);
        repeat(600) @(negedge clk);
        check(board.x>160 && board.gx==32);
        send_text("+IPD,2,7:");
        send_frame(56'ha55a0610e01005);
        physical=1;
        repeat(3) @(negedge clk);
        physical=0;
        check(gx==0 && gy==0);
        demo=1;
        repeat(3) @(negedge clk);
        check(!phone && gx==7);
        demo=0;
        repeat(3) @(negedge clk);
        check(phone && gx==-32);
        send_text("+IPD,2,7:"); send_frame(56'ha55a1039000048);
        check(board.sandbox && board.editing);
        send_text("+IPD,2,7:"); send_frame(56'ha55a1137000047);
        check(board.extras.world.cells_b[1]==1);
        send_text("+IPD,2,7:"); send_frame(56'ha55a1436000049);
        check(board.rope_enabled && board.anchor==1);
        send_text("+IPD,2,7:"); send_frame(56'ha55a123900004a);
        check(board.sandbox && !board.editing && board.attached);
        send_text("+IPD,2,7:"); send_frame(56'ha55a153800004c);
        check(!board.attached && board.rope_enabled);
        send_text("+IPD,2,7:"); send_frame(56'ha55a163600004b);
        check(board.attached);
        send_text("+IPD,2,7:"); send_frame(56'ha55a1314000026);
        check(!board.sandbox && !board.mode);
        repeat(30100) @(negedge clk);
        check(!active && !phone && gx==7 && gy==-5);
        check(!board.phone && board.gx==0 && board.gy==0);
        $display("PASS tb_phone UART AT IPD keys watchdog telemetry checks=%0d",checks);
        $finish;
    end
    initial begin
        #4000000;
        $display("FAIL phone timeout count=%0d cursor=%0d",count,cursor);
        $finish;
    end
endmodule



