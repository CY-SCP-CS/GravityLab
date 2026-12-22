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
    action_hud strip(.clk(clk), .px(px), .py(py), .digits(maze_digits), .status(status),
                     .sandbox(sandbox), .demo(demo), .fourth(&selection), .color(hud_color));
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
    reg [8:0] center_x;
    reg [7:0] center_y;
    reg [15:0] rim, shade, mid, light;
    // 每列共用一套器材。取色期间 px/py 不变，第一拍查显示坐标。
    wire [1:0] kind=maze_digits[1:0];
    wire [1:0] lane=px<108 ? 2'd0 : px<212 ? 2'd1 : 2'd2;
    wire [8:0] origin=lane==0 ? 9'd56 : lane==1 ? 9'd160 : 9'd264;
    wire [7:0] progress=lane==0 ? moon_y : lane==1 ? mars_y : earth_y;
    wire [2:0] page=kind==1 ? {1'b1,lane} : {1'b0,kind};
    reg [15:0] apparatus [0:511];
    initial $readmemh("assets/apparatus.hex",apparatus);
    reg [15:0] pose;
    always @(posedge clk) pose<=apparatus[{page,progress[5:0]}];
    wire signed [7:0] factor=pose[15:8];
    always @* begin
        center_x = ball_x;
        center_y = ball_y;
        rim = 16'h8fff;
        shade = 16'h0476;
        mid = 16'h06dd;
        light = 16'h57ff;
        if (mode) begin
            center_x = kind[1] ? origin+{factor[7],factor} : origin;
            center_y = kind==0 ? progress : pose[7:0];
            if (lane==0) begin
                rim=16'he67f;
                shade=16'h6af3;
                mid=16'hacff;
                light=16'hce1f;
            end else if (lane==1) begin
                rim=16'hfead;
                shade=16'hc9a4;
                mid=16'hfb68;
                light=16'hfd6c;
            end else begin
                rim=16'h97fc;
                shade=16'h042f;
                mid=16'h0635;
                light=16'h3f99;
            end
        end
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
    // 先变换到 17×17 球框，负坐标下溢后必在框外；只对框内低位求绝对值。
    wire [8:0] u = px - center_x + 9'd8;
    wire [7:0] v = py - center_y + 8'd8;
    wire [3:0] dx = u[3] ? u[2:0] : 4'd8-u[2:0];
    wire [3:0] dy = v[3] ? v[2:0] : 4'd8-v[2:0];
    wire [7:0] distance_sq = square(dx) + square(dy);
    wire [5:0] diagonal = u[4:0] + v[4:0];
    // 三列相距 104，列内有符号 X 范围 -56..55。弹簧与摆线共用一只乘法器。
    wire signed [6:0] local_x=px[6:0]-origin[6:0];
    wire signed [8:0] height=$signed({1'b0,py})-9'sd74;
    wire signed [16:0] trace=height * factor;
    wire [3:0] triangle=trace[7] ? ~trace[6:3] : trace[6:3];
    wire [6:0] wire_x=kind==1 ? {3'd0,triangle}-7'd8 : trace[12:6];
    wire [6:0] gap=local_x-wire_x;
    // 弹簧越短，相邻两行横移越大，补足间距使折线保持连通。
    wire [2:0] stroke=kind==1 ? factor[5:3] : 3'd1;
    wire [7:0] ramp=py-{local_x[6],local_x};
    wire equipment=mode && kind!=0 && py>=68 && py<=155 && local_x>=-41 && local_x<=41;
    always @* begin
        rgb = background;
        if (equipment) begin
            rgb=16'h10e6;
            if (kind==2) begin
                if (local_x>=-36 && local_x<=32 && ramp>=124 && ramp<=125) rgb=light;
                if (py==155 && local_x>=-36 && local_x<=32) rgb=16'h426e;
            end else begin
                if (py>=74 && py<=center_y && gap<={4'd0,stroke}) rgb=light;
                if (py>=71 && py<=74 && local_x>=-10 && local_x<=10) rgb=rim;
            end
        end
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
        if ((sandbox && py<24) || (maze && py>=216)) rgb=hud_color;
        if (u<=16 && v<=16 && distance_sq<=64) begin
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

// 迷宫底栏与沙箱上下栏共用。像素坐标保持不变，两拍依次查布局、字模。
// 页号和动态槽编码与 tools/build_sandbox.py 对应，不改手机 HUD 数据格式。
module action_hud(
    input clk, input [8:0] px, input [7:0] py, input [31:0] digits,
    input [3:0] status, input sandbox, demo, fourth, output [15:0] color
);
    wire edit=digits[15];
    wire sub=edit ? digits[14] : |digits[13:12];  // 调参或暂停
    wire footer=py[7]; // 只在 0..23 和 216..239 取色
    wire [5:0] page=sandbox ? {1'b1,footer,edit,sub,digits[31:30]} : {1'b0,fourth,status};
    wire [3:0] slot=px[8:5];
    wire [3:0] address=(!sandbox && demo && px<64) ? {3'b101,slot[0]} : slot;
    reg [7:0] layout [0:1023];
    reg [7:0] token;
    initial $readmemh("assets/hud_layout.hex",layout);
    always @(posedge clk) token<=layout[{page,address}];

    wire [2:0] item=digits[5:3];
    reg [6:0] label;
    always @* begin
        case(token[6:0])
            120: label={4'd1,digits[11:9]};
            121: label={4'd2,digits[8:6]};
            122: label={4'd3,item};
            123: case(item)
                0,1: label={5'd8,digits[2:1]};
                3: label={5'd10,digits[2:1]};
                5: label={5'd11,digits[2:1]};
                default: label={5'd9,digits[2:1]};
            endcase
            default: label=token[6:0];
        endcase
        if (sandbox && !footer && slot==1 && digits[0]) label=5;
    end
    wire [3:0] line=py[3:0]-(footer ? 4'd12 : 4'd4);
    reg font [0:32767];
    reg extra [0:8191];
    initial $readmemb("assets/sandbox_hud.mem",font);
    initial $readmemb("assets/hud_extra.mem",extra);
    reg main_ink,tail_ink,tail;
    always @(posedge clk) begin
        main_ink<=font[{label[5:0],line,px[4:0]}];
        tail_ink<=extra[{label[3:0],line,px[4:0]}];
        tail<=label[6];
    end
    wire visible=(py>=4 && py<20) || (py>=220 && py<236);
    wire [15:0] fg=token[7] ? 16'hfead : slot[0] ? 16'hffff : 16'h3f99;
    assign color=visible && (tail ? tail_ink : main_ink) ? fg : 16'h10e6;
endmodule
