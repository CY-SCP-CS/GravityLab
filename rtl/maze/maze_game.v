`timescale 1ns/1ps
// 迷宫局部坐标从 (0,0) 开始。LCD 顶栏 24 像素，输出时加回偏移。
// 速度采用 Q8，水平、竖直两拍复用同一套墙体检测。
module maze_game(
    input clk, clear, tick,
    input [1:0] level,
    input signed [19:0] gx, gy,
    output [8:0] ball_x,
    output [7:0] ball_y,
    output reg signed [11:0] vx,vy,
    output [31:0] digits,
    output reg won,
    output trapped
);
    localparam IDLE=0, MOVE_X=1, MOVE_Y=2, CHECK=3;
    reg [1:0] phase;
    reg [16:0] x,y;
    reg [5:0] pause_ticks;
    reg moving;
    assign ball_x=x[16:8];
    assign ball_y=y[15:8]+8'd24;
    assign trapped=pause_ticks!=0;

    // 每步摩擦 8/256，限速 3 像素，便于在弯道前停下。
    function signed [11:0] accelerate;
        input signed [11:0] v;
        input signed [19:0] a;
        reg signed [20:0] next_speed;
        begin
            next_speed=v+a;
            if (next_speed>8) next_speed=next_speed-21'sd8;
            else if (next_speed< -8) next_speed=next_speed+21'sd8;
            else next_speed=0;
            if (next_speed>768) next_speed=768;
            if (next_speed< -768) next_speed=-21'sd768;
            accelerate=next_speed[11:0];
        end
    endfunction

    reg [16:0] along,across;
    reg signed [11:0] speed;
    always @* begin
        along=x;
        across=y;
        speed=vx;
        if (phase==MOVE_Y) begin
            along=y;
            across=x;
            speed=vy;
        end
    end
    wire [16:0] next_position;
    wire signed [11:0] next_speed;
    wire blocked;
    maze_axis axis(level,phase==MOVE_Y,along,across,speed,next_position,next_speed,blocked);
    wire impact=blocked && (phase==MOVE_X || phase==MOVE_Y);
    wire tilted=gx>8 || gx< -8 || gy>8 || gy< -8;
    wire timing=(moving || tilted) && !won;
    maze_score counter(clk,clear,tick,timing,impact,digits);

    wire [1:0] tile;
    maze_tile marker(level,x[16:13],y[16:13],tile);
    // 球心进入标志的中央 20×20 区域才触发，不因擦边误判。
    wire inside_pad=x[12:8]>=6 && x[12:8]<26 && y[12:8]>=6 && y[12:8]<26;
    wire fall=phase==CHECK && inside_pad && tile==2;
    always @(posedge clk) begin
        if (clear || fall) begin
            phase<=IDLE;
            x<=17'd4096;
            y<=17'd4096;
            vx<=0;
            vy<=0;
            won<=0;
            if (clear) begin
                moving<=0;
                pause_ticks<=0;
            end else pause_ticks<=60;
        end else begin
            case (phase)
                IDLE: if (tick && !won) begin
                    if (trapped) pause_ticks<=pause_ticks-1'b1;
                    else begin
                        vx<=accelerate(vx,gx);
                        vy<=accelerate(vy,gy);
                        phase<=MOVE_X;
                        if (tilted) moving<=1;
                    end
                end
                MOVE_X: begin
                    x<=next_position;
                    vx<=next_speed;
                    phase<=MOVE_Y;
                end
                MOVE_Y: begin
                    y<=next_position;
                    vy<=next_speed;
                    phase<=CHECK;
                end
                CHECK: begin
                    if (inside_pad && tile==3) begin
                        won<=1;
                        vx<=0;
                        vy<=0;
                    end
                    phase<=IDLE;
                end
            endcase
        end
    end
endmodule

