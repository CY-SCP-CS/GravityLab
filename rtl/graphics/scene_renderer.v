`timescale 1ns/1ps
// 彩色界面由只读背景、状态文字和动态球面叠加。SPI 两次取色之间坐标保持稳定。
module scene_renderer(
    input clk, mode, demo, restart_label, maze,
    input [31:0] maze_digits,input [63:0] walls,
    input [8:0] px, ball_x, coord_x,
    input [7:0] py, ball_y, earth_y, mars_y, moon_y, coord_y,
    input [3:0] status,
    input [1:0] selection,
    input [2:0] landed,
    input [23:0] scores,
    output reg [15:0] rgb,
    input sandbox,input [6:0] spawn,output [6:0] addr_lcd,input [2:0] tile_lcd
);
    wire [15:0] background;
    wire [15:0] maze_color;
    maze_paint field(selection,px,py,maze_color,walls,sandbox,spawn,addr_lcd,tile_lcd);
    wire [15:0] hud_color;
    sandbox_hud strip(clk,px,py,maze_digits[15:0],hud_color);
    ui_background backdrop(
        .maze(maze), .maze_digits(maze_digits),
        .clk(clk), .mode(mode), .demo(demo), .restart_label(restart_label), .px(px), .py(py),
        .status(status), .selection(selection), .coord_x(coord_x), .coord_y(coord_y),
        .landed(landed), .scores(scores), .color(background)
    );

    // 新状态覆盖原来的迷宫标题。榜单右栏同时将“碰撞”改为“名次”。
    reg [31:0] labels [0:255];
    initial $readmemh("assets/labels.hex",labels);
    reg [31:0] strokes;
    reg [3:0] label_id;
    wire ranks=status>=7 && status<=9;
    wire rank_field=ranks && px>=224 && px<264;
    wire title=px>=8 && px<48 && (status==0 || status==2 || (status>=5 && status<=12));
    wire [3:0] line=py[3:0]-4'd4;
    reg [4:0] column;
    reg ink;
    always @* begin
        label_id=status;
        column=px[4:0]-5'd12;
        if (rank_field) begin
            label_id=1;
            column=px[4:0]-5'd4;
        end
    end
    always @(posedge clk) begin
        strokes<=labels[{label_id,line}];
        ink<=strokes[column];
    end

    // 四档明暗模拟左上方光照。三列的中心与刷新窗口共用同一组坐标。
    reg [8:0] center_x, dx;
    reg [7:0] center_y, dy;
    reg [15:0] rim, shade, mid, light;
    always @* begin
        center_x = ball_x;
        center_y = ball_y;
        rim = 16'h8fff;
        shade = 16'h0476;
        mid = 16'h06dd;
        light = 16'h57ff;
        if (mode) begin
            if (px<108) begin
                center_x = 56;
                center_y = moon_y;
                rim=16'he67f;
                shade=16'h6af3;
                mid=16'hacff;
                light=16'hce1f;
            end else if (px<212) begin
                center_x = 160;
                center_y = mars_y;
                rim=16'hfead;
                shade=16'hc9a4;
                mid=16'hfb68;
                light=16'hfd6c;
            end else begin
                center_x = 264;
                center_y = earth_y;
                rim=16'h97fc;
                shade=16'h042f;
                mid=16'h0635;
                light=16'h3f99;
            end
        end
        if (px>=center_x) dx = px-center_x;
        else dx = center_x-px;
        if (py>=center_y) dy = py-center_y;
        else dy = center_y-py;
    end
    function [6:0] square;
        input [3:0] n;
        begin
            case(n)
                0: square=0;
                1: square=1;
                2: square=4;
                3: square=9;
                4: square=16;
                5: square=25;
                6: square=36;
                7: square=49;
                8: square=64;
                default: square=65;
            endcase
        end
    endfunction
    // 沙箱才使用 LCD 数据的高 9 位，编辑预览连到起点而不是光标。
    wire [8:0] pin_x={maze_digits[26:23],5'd16};
    wire [7:0] pin_y={maze_digits[29:27],5'd0}+8'd40;
    wire [8:0] end_x=maze_digits[15] ? {spawn[3:0],5'd16} : ball_x;
    wire [7:0] end_y=maze_digits[15] ? {spawn[6:4],5'd0}+8'd40 : ball_y;
    wire signed [9:0] rx=$signed({1'b0,end_x})-$signed({1'b0,pin_x});
    wire signed [8:0] ry=$signed({1'b0,end_y})-$signed({1'b0,pin_y});
    wire signed [9:0] qx=$signed({1'b0,px})-$signed({1'b0,pin_x});
    wire signed [8:0] qy=$signed({1'b0,py})-$signed({1'b0,pin_y});
    wire signed [18:0] area=qx*ry-qy*rx;
    wire [9:0] width_x=rx<0 ? -rx : rx;
    wire [8:0] width_y=ry<0 ? -ry : ry;
    wire signed [10:0] thickness=$signed({1'b0,width_x})+$signed({2'b0,width_y});
    wire in_x=(qx>=0 && px<=end_x) || (qx<=0 && px>=end_x);
    wire in_y=(qy>=0 && py<=end_y) || (qy<=0 && py>=end_y);
    wire thread_pixel=maze_digits[30] && in_x && in_y && area<=thickness && area>=-thickness;
    wire pin_pixel=qx>=-3 && qx<=3 && qy>=-3 && qy<=3;
    wire [7:0] distance_sq = square(dx[3:0]) + square(dy[3:0]);
    wire [4:0] u = px[4:0] - center_x[4:0] + 5'd8;
    wire [4:0] v = py[4:0] - center_y[4:0] + 5'd8;
    wire [5:0] diagonal = u + v;
    always @* begin
        rgb = background;
        if (maze && py>=4 && py<20 && (title || rank_field)) begin
            rgb=16'h10e6;
            if (ink && ((px>=12 && px<44) || (px>=228 && px<260))) begin
                rgb=16'h3f99;
                if (status==12) rgb=16'hfb30;
                if (rank_field) rgb=16'hae3b;
            end
        end
        if (maze && py>=24 && py<216) rgb=maze_color;
        if (sandbox && maze_digits[31] && thread_pixel) rgb=16'hffe0;
        if (sandbox && (py<24 || py>=216)) rgb=hud_color;
        if (dx<=8 && dy<=8 && distance_sq<=64) begin
            if (distance_sq>52) rgb = rim;
            else if ((u>=4 && u<=6 && v>=4 && v<=6) || (u==7 && v==4)) rgb = 16'hffff;
            else if (diagonal<13) rgb = light;
            else if (diagonal<20) rgb = mid;
            else rgb = shade;
        end
        // 光标停在锚点格上时也能立即看到 K6 放置结果。
        if (sandbox && maze_digits[31] && pin_pixel) rgb=16'hfc60;
    end
endmodule

// 每段 32×16；状态和参数只在窗口开始时更新，底栏跟随编辑/运行切换。
module sandbox_hud(input clk,input [8:0] px,input [7:0] py,input [15:0] hud,output [15:0] color);
    wire edit,adjust,calibrating;
    wire [1:0] playback,value;
    wire [2:0] tool,gravity,item;
    assign {edit,adjust,playback,tool,gravity,item,value,calibrating}=hud;
    wire [3:0] slot=px[8:5];
    reg [5:0] label;
    always @* begin
        if (py>=216 && !edit) case(slot)
            3: label=7;   // K4 重力
            4: label=58;  // K5 暂停
            5: label=59;
            7: label=1;   // K9 编辑
            8: label=61;  // K2 重置
            9: label=60;
            default: label={2'b11,slot};
        endcase
        else if (py>=216) label={2'b11,slot};
        else case(slot)
            0: label=0;
            1: label=calibrating ? 6'd5 : edit ? (adjust ? 6'd2 : 6'd1) : playback!=0 ? 6'd4 : 6'd3;
            2: label=6;
            3: label={3'b001,tool};
            4: label=7;
            5: label={3'b010,gravity};
            6: label={3'b011,item};
            7: case(item)
                0,1: label={4'b1000,value};
                3: label={4'b1010,value};
                5: label={4'b1011,value};
                default: label={4'b1001,value};
            endcase
            8: label=30;
            default: label=31;
        endcase
    end
    wire [3:0] line=py[3:0]-(py>=216 ? 4'd12 : 4'd4);
    reg font [0:32767];
    initial $readmemb("assets/sandbox_hud.mem",font);
    reg ink;
    always @(posedge clk) ink<=font[{label,line,px[4:0]}];
    wire visible=(py>=4 && py<20) || (py>=220 && py<236);
    assign color=ink && visible ? (slot[0] ? 16'h57ff : 16'hffff) : 16'h10e6;
endmodule
