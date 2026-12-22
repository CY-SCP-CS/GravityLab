`timescale 1ns/1ps
// 迷宫局部坐标从 (0,0) 开始。LCD 顶栏 24 像素，输出时加回偏移。
// 速度采用 Q8，水平、竖直两拍复用同一套墙体检测。
module maze_game(
    input clk, clear, step,
    input [1:0] level,
    input signed [11:0] updated_x, updated_y,
    output [8:0] ball_x,
    output [7:0] ball_y,
    output reg signed [11:0] vx,vy,
    output [31:0] digits,
    output reg won,
    output trapped,
    input [63:0] walls, input tilted,
    input [3:0] commands, input left,right,hold,
    output [1:0] playback, output [7:0] offset,
    output assisted,output impact,
    input sandbox, input [6:0] spawn, input [11:0] cfg,
    output [6:0] addr_a,addr_b, input [2:0] tile_a,tile_b,
    input [6:0] anchor, input anchored,tie,cut, output attached
);
    localparam IDLE=0, MOVE_X=1, MOVE_Y=2, CHECK=3, ROPE=4;
    reg [2:0] phase;
    reg [16:0] x,y;
    reg [5:0] pause_ticks;
    reg moving;
    assign ball_x=x[16:8];
    assign ball_y=y[15:8]+8'd24;
    assign trapped=pause_ticks!=0;

    wire [3:0] quiet;
    wire [99:0] history;
    wire restore;
    // 沙箱暂停时 K7 单步，不移动历史指针，也不解除暂停。
    wire single_step=sandbox && playback==1 && commands==4'b0100;
    wire tick=!hold && !restore && (single_step || (step && playback==0 && commands==0));
    wire rope_done;
    wire signed [11:0] constrained_x,constrained_y;
    rope_constraint tether(
        .clk(clk),.clear(clear),.enabled(sandbox && anchored),.anchor(anchor),
        .tie(tie),.cut(cut),.idle(phase==IDLE),.solving(phase==ROPE),
        .x(x),.y(y),.vx(vx),.vy(vy),.attached(attached),.done(rope_done),
        .out_x(constrained_x),.out_y(constrained_y));
    wire [99:0] snapshot={x,y,vx,vy,digits,quiet,pause_ticks};
    trail_ram trace(
        .clk(clk),.clear(clear),.tick(step),.won(won),.hold(hold),
        .pause_key(commands[0]),.seek_key(commands[1]),.resume_key(commands[2] && !sandbox),
        .play_key(commands[3]),.left(left),.right(right),.snapshot(snapshot),
        .history(history),.restore(restore),.assisted(assisted),.state(playback),.offset(offset)
    );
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
    // 沙箱材质 RAM 为同步读：每轴先发地址、下一拍提交；原迷宫仍每轴一拍。
    wire [6:0] corner_a;
    wire [6:0] center={y[15:13],x[16:13]};
    wire on_axis=phase==MOVE_X || phase==MOVE_Y;
    assign addr_a=on_axis ? corner_a : center;
    reg probed;
    always @(posedge clk)
        if (clear || !on_axis || probed) probed<=0;
        else probed<=sandbox;
    wire ready=!sandbox || probed;
    maze_axis axis(level,walls,phase==MOVE_Y,along,across,speed,next_position,next_speed,blocked,
                   sandbox,cfg[9:6],corner_a,addr_b,tile_a==1 || tile_b==1);
    assign impact=blocked && on_axis && ready;
    wire timing=(sandbox || moving || tilted) && !won;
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
    wire fall=!sandbox && phase==CHECK && inside_pad && marker==2;
    reg [2:0] prior_material;
    wire enter_pad=sandbox && prior_material!=tile_a;
    always @(posedge clk) begin
        if (clear || fall) begin
            phase<=IDLE;
            prior_material<=0;
            x<=sandbox ? {spawn[3:0],13'd4096} : 17'd4096;
            y<=sandbox ? {1'b0,spawn[6:4],13'd4096} : 17'd4096;
            vx<=sandbox ? {{2{cfg[1]}},cfg[1:0],8'd0} : 12'sd0;
            vy<=sandbox ? {{2{cfg[3]}},cfg[3:2],8'd0} : 12'sd0;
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
                        prior_material<=tile_a;
                        vx<=enter_pad && tile_a==5 ? 12'sd768 : updated_x;
                        vy<=enter_pad && tile_a==4 ? -12'sd768 : updated_y;
                        // K6 恰逢步进时也要用本步起点取长，不能多走一步自由运动。
                        phase<=(attached || (sandbox && anchored && tie)) && !cut ? ROPE : MOVE_X;
                        if (tilted) moving<=1;
                    end
                end
                // 约束先修正本步位移，再执行原来的两轴墙体检测，绝不直接改写坐标。
                ROPE: if (rope_done) begin
                    vx<=constrained_x;
                    vy<=constrained_y;
                    phase<=MOVE_X;
                end
                MOVE_X: if (ready) begin
                    x<=next_position;
                    vx<=next_speed;
                    phase<=MOVE_Y;
                end
                MOVE_Y: if (ready) begin
                    y<=next_position;
                    vy<=next_speed;
                    phase<=CHECK;
                end
                CHECK: begin
                    if (!sandbox && inside_pad && marker==3) begin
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

