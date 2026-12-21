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
    output reg [15:0] rgb
);
    wire [15:0] background;
    wire [15:0] maze_color;
    maze_paint field(selection,px,py,maze_color,walls);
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
        if (dx<=8 && dy<=8 && distance_sq<=64) begin
            if (distance_sq>52) rgb = rim;
            else if ((u>=4 && u<=6 && v>=4 && v<=6) || (u==7 && v==4)) rgb = 16'hffff;
            else if (diagonal<13) rgb = light;
            else if (diagonal<20) rgb = mid;
            else rgb = shade;
        end
    end
endmodule
