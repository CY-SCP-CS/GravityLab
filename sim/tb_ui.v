`timescale 1ns/1ps
// 检查各状态的优先级，并将渲染器的真实 RGB565 输出保存为逐行像素文件。
module tb_ui;
    reg clk=0, rst=1, mode=0, demo=0, calibrating=0, done=0;
    reg timeout_flag=0, ready=1, fault=0, offline=0, center=0, started=0;
    reg [2:0] landed=0;
    reg [23:0] scores={8'd247,8'd163,8'd101};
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
    // 模拟与地图 RAM 相同的一拍同步读，覆盖全部材质与起点。
    reg box=0;
    wire [6:0] map_addr;
    reg [2:0] sample;
    always @(posedge clk) case(map_addr)
        7'h12,7'h22,7'h32,7'h37,7'h38: sample<=1;
        7'h13,7'h14,7'h15: sample<=2;
        7'h27,7'h28: sample<=3;
        7'h44,7'h45: sample<=4;
        7'h33: sample<=5;
        default: sample<=0;
    endcase
    scene_renderer screen(.sandbox(box),.spawn(7'h24),.addr_lcd(map_addr),.tile_lcd(sample),.walls(walls),
        .maze(maze),.maze_digits(maze_digits),
        .clk(clk),.mode(mode),.demo(demo),.restart_label(started),.px(px),.py(py),.ball_x(ball_x),.ball_y(ball_y),
        .earth_y(ey),.mars_y(my),.moon_y(ly),.coord_x(coord_x),.coord_y(coord_y),
        .status(panel_status),.selection(selection),.landed(landed),
        .scores(scores),.rgb(rgb)
    );
    // 仅在仿真中读原始图块，按当前列独立检查解压后的颜色索引（包括被球遮挡的背景）。
    reg [31:0] raw_rows [0:8191];
    initial $readmemh("assets/ui_tiles.hex", raw_rows);
    wire [31:0] raw_row = raw_rows[{screen.backdrop.tile,screen.backdrop.line_q}];
    // 预览从同一台三列实验引擎按实际步数取样，不手填球坐标和成绩。
    reg launch=0, step=0;
    wire [7:0] raw_e,raw_m,raw_l;
    wire [15:0] time_e,time_m,time_l;
    wire [2:0] complete;
    drop_trials experiments(clk,rst,launch,step,maze_digits[1:0],raw_e,raw_m,raw_l,
                            time_e,time_m,time_l,complete[0],complete[1],complete[2]);
    function [7:0] scaled;
        input [7:0] raw;
        begin scaled=81+((raw-80)*146>>8); end
    endfunction
    task sample_trial;
        input integer kind, ticks;
        begin
            maze_digits=kind; launch=1; @(negedge clk); launch=0;
            repeat(ticks) begin
                repeat(2) @(negedge clk); step=1; @(negedge clk); step=0;
            end
            ey=scaled(raw_e); my=scaled(raw_m); ly=scaled(raw_l);
            scores={time_l[7:0],time_m[7:0],time_e[7:0]}; landed=complete;
        end
    endtask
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
                    if (screen.backdrop.ink !== raw_row[px[2:0]*4+:4]) begin
                        $display("FAIL tile decode %0s x=%0d y=%0d",name,i,j);
                        $finish;
                    end
                    if (^rgb===1'bx) begin $display("FAIL invalid pixel"); $finish; end
                    if (box && ((j==168 && (i==136 || i==151)) || (j==143 && i==112)) && rgb!==16'hffff) begin
                        $display("FAIL sandbox arrow %0s x=%0d y=%0d",name,i,j);
                        $finish;
                    end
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
        sample_trial(0,116);
        check_status(9);
        frame("results/running.rgb565");
        sample_trial(0,247);
        check_status(10);
        frame("results/finished.rgb565");
        selection=1;
        frame("results/mars.rgb565");
        selection=2;
        frame("results/moon.rgb565");
        selection=0;
        sample_trial(1,80);
        frame("results/spring.rgb565");
        sample_trial(2,100);
        frame("results/incline.rgb565");
        sample_trial(3,101);
        frame("results/pendulum.rgb565");
        sample_trial(3,254);
        frame("results/pendulum_done.rgb565");
        maze_digits=0; mode=0; maze=1; selection=0;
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
        maze_state=13;
        frame("results/maze4.rgb565");
        maze_state=0;
        frame("results/maze_pause.rgb565");
        maze_state=6;
        frame("results/edit.rgb565");
        maze_state=2; maze_digits=32'h00200648; ball_x=144;
        frame("results/seek.rgb565");
        maze_state=7; maze_digits=32'h00100965;
        frame("results/rank.rgb565");
        box=1; maze_state=6; ball_x=208; ball_y=72;
        maze_digits={16'd0,1'b1,1'b0,2'd0,3'd2,3'd0,3'd2,2'd0,1'b0};
        frame("results/sandbox_edit.rgb565");
        maze_digits[14]=1;
        frame("results/sandbox_adjust.rgb565");
        maze_state=13; ball_x=156; ball_y=120;
        maze_digits={16'd0,1'b0,1'b0,2'd0,3'd2,3'd4,3'd3,2'd2,1'b0};
        frame("results/sandbox_run.rgb565");
        maze_digits[13:12]=1;
        frame("results/sandbox_pause.rgb565");
        $display("PASS tb_ui checks=%0d",checks);
        $finish;
    end
endmodule
