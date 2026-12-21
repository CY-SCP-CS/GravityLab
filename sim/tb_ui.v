`timescale 1ns/1ps
// 检查各状态的优先级，并将渲染器的真实 RGB565 输出保存为逐行像素文件。
module tb_ui;
    reg clk=0, rst=1, mode=0, demo=0, calibrating=0, done=0;
    reg timeout_flag=0, ready=1, fault=0, offline=0, center=0, started=0;
    reg [2:0] landed=0;
    reg [1:0] selection=0;
    reg [8:0] px=0, ball_x=160, coord_x=160;
    reg [7:0] py=0, ball_y=107, coord_y=120;
    reg [7:0] ey=81, my=81, ly=81;
    wire [3:0] status;
    wire [15:0] rgb;
    integer fd, i, j, checks=0;
    always #5 clk=!clk;
    ui_status #(.HOLD_CYCLES(5)) messages(
        .clk(clk),.rst(rst),.mode(mode),.demo(demo),.calibrating(calibrating),
        .done(done),.timeout_flag(timeout_flag),.ready(ready),.fault(fault),.offline(offline),
        .center(center),.started(started),.finished(&landed),.status(status)
    );
    reg mobile=0, maze=0;
    reg [3:0] maze_state=13;
    reg [31:0] maze_digits=0;
    reg [3:0] panel_status;
    always @* begin
        panel_status=status;
        if (mobile) panel_status=12;
        if (maze) panel_status=maze_state;
    end
    reg [63:0] walls=0;
    scene_renderer screen(.walls(walls),
        .maze(maze),.maze_digits(maze_digits),
        .clk(clk),.mode(mode),.demo(demo),.restart_label(started),.px(px),.py(py),.ball_x(ball_x),.ball_y(ball_y),
        .earth_y(ey),.mars_y(my),.moon_y(ly),.coord_x(coord_x),.coord_y(coord_y),
        .status(panel_status),.selection(selection),.landed(landed),
        .scores({8'd247,8'd163,8'd101}),.rgb(rgb)
    );
    task check_status;
        input [3:0] expected;
        begin
            @(negedge clk);
            if (status!==expected) begin
                $display("FAIL status %0d, expected %0d",status,expected);
                $finish;
            end
            checks=checks+1;
        end
    endtask
    task frame;
        input [511:0] name;
        begin
            fd=$fopen(name,"w");
            if (!fd) begin $display("FAIL open"); $finish; end
            for (j=0;j<240;j=j+1) begin
                for (i=0;i<320;i=i+1) begin
                    px=i;
                    py=j;
                    repeat (3) @(negedge clk);
                    if (^rgb===1'bx) begin $display("FAIL invalid pixel"); $finish; end
                    $fwrite(fd,"%04h",rgb);
                end
                $fwrite(fd,"\n");
            end
            $fclose(fd);
        end
    endtask
    initial begin
        check_status(7);
        rst=0;
        repeat(5) @(negedge clk);
        check_status(0);
        frame("results/live.rgb565");
        mobile=1;
        frame("results/phone.rgb565");
        mobile=0;
        center=1;
        check_status(6);
        center=0;
        calibrating=1;
        check_status(1);
        frame("results/calibration.rgb565");
        done=1;
        check_status(1);
        calibrating=0;
        done=0;
        check_status(2);
        timeout_flag=1;
        check_status(4);
        frame("results/timeout.rgb565");
        timeout_flag=0;
        fault=1;
        check_status(3);
        frame("results/error.rgb565");
        demo=1;
        check_status(5);
        ball_x=311; ball_y=175; coord_x=311; coord_y=231;
        frame("results/demo.rgb565");
        demo=0; fault=0; ready=0;
        check_status(11);
        mode=1;
        check_status(8);
        frame("results/ready.rgb565");
        started=1;
        landed=1;
        ey=144; my=116; ly=96;
        check_status(9);
        frame("results/running.rgb565");
        landed=7; my=144; ly=144;
        check_status(10);
        frame("results/finished.rgb565");
        selection=1;
        frame("results/mars.rgb565");
        selection=2;
        frame("results/moon.rgb565");
        mode=0; maze=1; selection=0;
        ball_x=16; ball_y=40;
        frame("results/maze1.rgb565");
        demo=1;
        frame("results/maze_demo.rgb565");
        demo=0; maze_state=3;
        frame("results/maze_offline.rgb565");
        selection=1; maze_state=14; maze_digits=32'h00301234;
        frame("results/maze2.rgb565");
        selection=2; maze_state=15; maze_digits=32'h01204628;
        ball_x=304; ball_y=200;
        frame("results/maze3.rgb565");
        selection=3; maze_state=6; maze_digits=0; walls=64'h002002082080208e;
        ball_x=48; ball_y=40;
        frame("results/edit.rgb565");
        maze_state=2; maze_digits=32'h00200648; ball_x=144;
        frame("results/seek.rgb565");
        maze_state=7; maze_digits=32'h00100965;
        frame("results/rank.rgb565");
        $display("PASS tb_ui checks=%0d",checks);
        $finish;
    end
endmodule
