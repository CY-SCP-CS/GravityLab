`timescale 1ns/1ps
// 迷宫局部坐标从 (0,0) 开始。LCD 顶栏 24 像素，输出时加回偏移。
// 速度采用 Q8，水平、竖直两拍复用同一套墙体检测。
module maze_game(
    input clk, clear, step,
    input [1:0] level,
    input signed [19:0] gx, gy,
    output [8:0] ball_x,
    output [7:0] ball_y,
    output reg signed [11:0] vx,vy,
    output [31:0] digits,
    output reg won,
    output trapped,
    input [63:0] walls, input [1:0] friction,
    input [3:0] commands, input left,right,hold,
    output [1:0] playback, output [7:0] offset,
    output assisted,output impact
);
    localparam IDLE=0, MOVE_X=1, MOVE_Y=2, CHECK=3;
    reg [1:0] phase;
    reg [16:0] x,y;
    reg [5:0] pause_ticks;
    reg moving;
    assign ball_x=x[16:8];
    assign ball_y=y[15:8]+8'd24;
    assign trapped=pause_ticks!=0;

    wire [3:0] quiet;
    wire [99:0] history;
    wire restore;
    wire tick=step && !hold && playback==0 && commands==0 && !restore;
    wire [99:0] snapshot={x,y,vx,vy,digits,quiet,pause_ticks};
    trail_ram trace(
        .clk(clk),.clear(clear),.tick(step),.won(won),.hold(hold),
        .pause_key(commands[0]),.seek_key(commands[1]),.resume_key(commands[2]),
        .play_key(commands[3]),.left(left),.right(right),.snapshot(snapshot),
        .history(history),.restore(restore),.assisted(assisted),.state(playback),.offset(offset)
    );
    // 四档摩擦，默认每步摩擦 8/256，限速 3 像素，便于在弯道前停下。
    function signed [11:0] accelerate;
        input signed [11:0] v;
        input signed [19:0] a;
        input [1:0] drag;
        reg signed [13:0] next_speed;
        reg signed [13:0] loss;
        begin
            case(drag)
                0: loss=4;
                1: loss=8;
                2: loss=12;
                default: loss=16;
            endcase
            next_speed=v+$signed(a[12:0]);
            if (next_speed>loss) next_speed=next_speed-loss;
            else if (next_speed< -loss) next_speed=next_speed+loss;
            else next_speed=0;
            if (next_speed>768) next_speed=768;
            if (next_speed< -768) next_speed=-14'sd768;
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
    maze_axis axis(level,walls,phase==MOVE_Y,along,across,speed,next_position,next_speed,blocked);
    assign impact=blocked && (phase==MOVE_X || phase==MOVE_Y);
    wire tilted=accelerate(0,gx,friction)!=0 || accelerate(0,gy,friction)!=0;
    wire timing=(moving || tilted) && !won;
    maze_score counter(clk,clear,tick,timing,impact,digits,restore,history[41:6],quiet);

    wire [1:0] tile;
    reg [1:0] marker;
    always @* begin
        marker=tile;
        if (level==3) begin
            marker=0;
            if (x[16:13]==9 && y[16:13]==5) marker=3;
        end
    end
    maze_tile center_tile(level,x[16:13],y[16:13],tile);
    // 球心进入标志的中央 20×20 区域才触发，不因擦边误判。
    wire inside_pad=x[12:8]>=6 && x[12:8]<26 && y[12:8]>=6 && y[12:8]<26;
    wire fall=phase==CHECK && inside_pad && marker==2;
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
        end else if (restore) begin
            {x,y,vx,vy}<=history[99:42];
            pause_ticks<=history[5:0];
            moving<=history[29:10]!=0;
            won<=0;
            phase<=IDLE;
        end else begin
            case (phase)
                IDLE: if (tick && !won) begin
                    if (trapped) pause_ticks<=pause_ticks-1'b1;
                    else begin
                        vx<=accelerate(vx,gx,friction);
                        vy<=accelerate(vy,gy,friction);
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
                    if (inside_pad && marker==3) begin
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

