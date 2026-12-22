`timescale 1ns/1ps
// 只驱动外部加速度与时钟，逐格实际滚动，检查三关均可无碰撞通关。
module tb_maze;
    reg clk=0, clear=1, tick=0;
    reg [1:0] level=0;
    reg signed [19:0] gx=0,gy=0;
    wire [8:0] x;
    wire [7:0] y;
    wire signed [11:0] vx,vy;
    wire [31:0] digits;
    wire won,trapped;
    wire signed [12:0] updated_x,updated_y;
    wire tilted;
    motion_velocity velocity(clk,clear,1'b1,1'b1,2'd1,gx,gy,
        {vx[11],vx},{vy[11],vy},updated_x,updated_y,tilted,1'b0,1'b0,7'd0,5'd0);
    maze_game dut(clk,clear,tick,level,updated_x[11:0],updated_y[11:0],x,y,vx,vy,digits,won,trapped,64'd0,tilted,4'd0,1'b0,1'b0,1'b0,,,,,
        1'b0,7'd0,12'd0,,,3'd0,3'd0,7'd0,1'b0,1'b0,1'b0,);
    always #5 clk=!clk;
    // 对外可见球心的四角独立采样，检查是否穿透地图墙体。
    wire [8:0] left=x-9'd8, right=x+9'd8;
    wire [7:0] upper=y-8'd32, lower=y-8'd16;
    wire [1:0] a1,a2,b1,b2;
    maze_tile tl(level,left[8:5],{1'b0,upper[7:5]},a1);
    maze_tile tr(level,right[8:5],{1'b0,upper[7:5]},a2);
    maze_tile bl(level,left[8:5],{1'b0,lower[7:5]},b1);
    maze_tile br(level,right[8:5],{1'b0,lower[7:5]},b2);
    integer checks=0, n, seed=8026;
    reg [31:0] final_score;
    task check;
        input good;
        begin
            checks=checks+1;
            if (good!==1) begin
                $display("FAIL maze check %0d level=%d ball=%d,%d speed=%d,%d score=%h",checks,level,x,y,vx,vy,digits);
                $finish;
            end
        end
    endtask
    task start;
        input [1:0] map;
        begin
            level=map;
            clear=1;
            @(negedge clk);
            clear=0;
            check(x==16 && y==40 && digits==0 && !trapped && !won);
        end
    endtask
    task drive;
        input integer a,b,cycles;
        begin
            gx=a;
            gy=b;
            repeat(cycles) begin
                tick=1;
                @(negedge clk);
                tick=0;
                repeat(4) @(negedge clk);
                check(x>=8 && x<=311 && y>=32 && y<=207);
                check(a1!=1 && a2!=1 && b1!=1 && b2!=1);
            end
        end
    endtask
    // 先加速再制动，32 步恰好一格。摩擦量为 8。
    task move;
        input [7:0] direction;
        begin
            case (direction)
                "R": begin drive(40,0,16); drive(-24,0,16); end
                "L": begin drive(-40,0,16); drive(24,0,16); end
                "D": begin drive(0,40,16); drive(0,-24,16); end
                "U": begin drive(0,-40,16); drive(0,24,16); end
                default: check(0);
            endcase
        end
    endtask
    task solve;
        input [1:0] map;
        input [255:0] route;
        integer i;
        begin
            start(map);
            for (i=31;i>=0;i=i-1) if (route[i*8+:8]!=0) move(route[i*8+:8]);
            check(won && x>=294 && y>=190 && vx==0 && vy==0);
            check(digits[31:20]==0 && digits[19:0]!=0);
            final_score=digits;
            drive(-64,60,100);
            check(won && digits==final_score && vx==0 && vy==0);
            $display("Solved level %0d BCD=%h",map+1,digits);
        end
    endtask
    initial begin
        repeat(3) @(negedge clk);
        start(0);
        drive(0,0,100);
        check(digits==0);
        drive(64,0,100);
        check(x<=119 && x>100 && digits[19:0]==20'h00100 && digits[31:20]!=0);
        start(0);
        drive(-64,40,20);
        check(x<=16 && y>48 && digits[31:20]==1);
        start(0);
        move("D"); move("D"); move("R");
        check(trapped && !won && x==16 && y==40 && digits[19:0]!=0);
        drive(0,0,61);
        check(!trapped && digits[19:0]==20'h00157);
        solve(0,"RRRDDDRRURRDDRRD");
        solve(1,"RDDLDDRRRUUUURRDDRRUURRDDDDD");
        solve(2,"RRDDLLDDRRDRRUUUUURRDDRRDDRD");
        start(0);
        for (n=0;n<300;n=n+1) begin
            if (n==100) start(1);
            if (n==200) start(2);
            drive($random(seed)%65,$random(seed)%65,32);
        end
        $display("PASS tb_maze checks=%0d",checks);
        $finish;
    end
endmodule

