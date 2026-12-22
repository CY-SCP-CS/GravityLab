`timescale 1ns/1ps
// 轮询各个独立区域。只有真正发送的区域才能更新其快照。
// 0、1、2 刷球；3 状态；4 坐标或当前星球；5 按键；6 用时或周期。
module lcd_window(
    input clk, rst, poll, mode, demo, maze,
    input [31:0] maze_digits,input [63:0] walls,input dirty,
    input [8:0] x, px,
    input [7:0] y, ey, my, ly, py,
    input [3:0] status,
    input [1:0] selection,
    input [2:0] landed,
    input [23:0] scores,
    output reg refresh,
    output reg [8:0] left, right,
    output reg [7:0] top, bottom,
    output [15:0] rgb,
    input sandbox,tile_changed,input [6:0] spawn,output [6:0] addr_lcd,input [2:0] tile_lcd
);
    reg old_maze;
    reg [31:0] old_digits;
    reg first, old_mode, old_demo, old_restart;
    wire restart_label = mode && status>=9;
    reg [2:0] lane;
    reg [3:0] old_status;
    reg [1:0] old_selection;
    reg [2:0] old_landed;
    reg [23:0] old_scores;
    reg [8:0] old_x, coord_x;
    reg [7:0] old_y, old_earth, old_mars, old_moon, coord_y;

    // 保留原来的物理坐标和计时，仅把画面高度缩到文字栏之间。
    // 用有符号 9×9 乘法保留减法下溢时的低 16 位，不增加显示流水延迟。
    wire signed [8:0] dy = $signed({1'b0,y}) - 9'sd8;
    wire signed [8:0] de = $signed({1'b0,ey}) - 9'sd80;
    wire signed [8:0] dm = $signed({1'b0,my}) - 9'sd80;
    wire signed [8:0] dl = $signed({1'b0,ly}) - 9'sd80;
    wire [17:0] scaled, product_e, product_m, product_l;
    lcd_scale #(.FACTOR(155)) live_scale(dy,scaled);
    lcd_scale earth_scale(de,product_e);
    lcd_scale mars_scale(dm,product_m);
    lcd_scale moon_scale(dl,product_l);
    wire [7:0] earth = 8'd81 + product_e[15:8];
    wire [7:0] mars  = 8'd81 + product_m[15:8];
    wire [7:0] moon  = 8'd81 + product_l[15:8];
    wire [7:0] screen_y = maze ? y : 8'd40 + scaled[15:8];
    // 一次编辑只重绘一个 32×32 格。起点移动涉及两格，或写入积压时整场兜底。
    wire full;
    reg old_sandbox, pending_cell;
    // lane 3 锁存标题和场景，lane 5 只在实际发送底栏时确认这份快照。
    // 绳索标志和关卡改变已有全屏刷新，不必重复保存。
    reg [3:0] old_footer;
    wire [3:0] footer_state=sandbox ? old_digits[15:12] : old_status;
    reg [3:0] changed_col;
    reg [2:0] changed_row;
    wire [7:0] local_y=y-8'd24;
    always @(posedge clk) begin
        if (rst || !sandbox) pending_cell<=0;
        else if (tile_changed) begin
            pending_cell<=1;
            changed_col<=x[8:5];
            changed_row<=local_y[7:5];
        end else if (poll && (full || lane==4)) pending_cell<=0;
    end
    reg redraw;
    always @(posedge clk) begin
        if (rst) redraw<=0;
        else if (dirty || (tile_changed && (pending_cell || maze_digits[11:9]==6))) redraw<=1;
        else if (poll) redraw<=0;
    end
    // 连接、剪断、换锚点或切换编辑模式时，清除旧线段；其余帧只扩展球的刷新框。
    wire rope_change=sandbox && (maze_digits[31:23]!=old_digits[31:23] ||
                     (maze_digits[31] && maze_digits[15]!=old_digits[15]));
    wire [8:0] pin_x={old_digits[26:23],5'd16};
    wire [7:0] pin_y={old_digits[29:27],5'd0}+8'd40;
    wire [1:0] trial=maze_digits[1:0];
    wire new_trial=mode && trial!=old_digits[1:0];
    assign full = new_trial || rope_change || redraw || sandbox!=old_sandbox || first || mode!=old_mode || maze!=old_maze || (maze && selection!=old_selection);
    reg [8:0] from_x, to_x;
    reg [7:0] from_y, to_y;
    always @* begin
        from_x = old_x;
        to_x = x;
        from_y = old_y;
        to_y = screen_y;
        if (mode) begin
            case(lane)
                0: begin from_x=264; from_y=old_earth; to_y=earth; end
                1: begin from_x=160; from_y=old_mars; to_y=mars; end
                default: begin from_x=56; from_y=old_moon; to_y=moon; end
            endcase
            to_x = from_x;
        end
    end

    always @* begin
        left=0;
        right=319;
        top=0;
        bottom=239;
        refresh=full;
        if (!full) begin
            case(lane)
                0,1,2: begin
                    refresh=(mode || lane==0) && (from_x!=to_x || from_y!=to_y);
                    if (from_x<to_x) begin
                        left=from_x-9'd8;
                        right=to_x+9'd8;
                    end else begin
                        left=to_x-9'd8;
                        right=from_x+9'd8;
                    end
                    if (from_y<to_y) begin
                        top=from_y-8'd8;
                        bottom=to_y+8'd8;
                    end else begin
                        top=to_y-8'd8;
                        bottom=from_y+8'd8;
                    end
                    // 水平位移、弹簧和摆线也要擦除。每次仅更新一列器材区。
                    if (mode && trial!=0) begin
                        left=from_x-9'd41;
                        right=from_x+9'd41;
                        top=68;
                        bottom=155;
                    end
                    if (sandbox && old_digits[30] && !old_digits[15]) begin
                        if (left>pin_x) left=pin_x;
                        if (right<pin_x) right=pin_x;
                        if (top>pin_y) top=pin_y;
                        if (bottom<pin_y) bottom=pin_y;
                    end
                end
                3: begin
                    refresh=status!=old_status;
                    left=192;
                    bottom=31;
                    if (maze) begin
                        refresh=refresh || maze_digits!=old_digits;
                        left=0;
                        bottom=23;
                    end
                end
                4: begin
                    if (maze) refresh=0;
                    else if (mode) refresh=selection!=old_selection;
                    else refresh=x!=coord_x || y!=coord_y;
                    if (mode) begin
                        top=184;
                        bottom=207;
                        right=159;
                    end else begin
                        top=188;
                        bottom=203;
                        left=32;
                        right=135;
                    end
                    if (sandbox && pending_cell) begin
                        refresh=1;
                        left={changed_col,5'd0};
                        right={changed_col,5'd31};
                        top={changed_row,5'd0}+8'd24;
                        bottom={changed_row,5'd0}+8'd55;
                    end
                end
                5: begin
                    if (mode) refresh=restart_label!=old_restart;
                    else refresh=demo!=old_demo;
                    top=208;
                    right=111;
                    if (maze) begin
                        top=216;
                        refresh=footer_state!=old_footer || (!sandbox && demo!=old_demo);
                        right=319;
                    end
                end
                6: begin
                    refresh=mode && landed!=old_landed;
                    top=160;
                    bottom=175;
                end
                default: refresh=0;
            endcase
        end
    end

    // 刷新期间不修改图层，避免同一个窗口出现两个不同时间的球心。
    always @(posedge clk) begin
        if (rst) begin
            first<=1;
            lane<=0;
            old_mode<=0;
            old_maze<=0;
            old_sandbox<=0;
            old_footer<=0;
            old_digits<=0;
            old_demo<=0;
            old_restart<=0;
            old_status<=0;
            old_selection<=0;
            old_landed<=0;
            old_scores<=0;
            old_x<=0;
            old_y<=0;
            old_earth<=0;
            old_mars<=0;
            old_moon<=0;
            coord_x<=0;
            coord_y<=0;
        end else if (poll) begin
            if (lane==6 || full) lane<=0;
            else lane<=lane+1'b1;
            if (refresh) begin
                first<=0;
                old_mode<=mode;
                old_maze<=maze;
                old_sandbox<=sandbox;
                if (full || lane==0) begin
                    old_x<=x;
                    old_y<=screen_y;
                    old_earth<=earth;
                end
                if (full || lane==1) old_mars<=mars;
                if (full || lane==2) old_moon<=moon;
                if (full || lane==3) begin
                    old_status<=status;
                    old_digits<=maze_digits;
                end
                if (full || lane==4) begin
                    coord_x<=x;
                    coord_y<=y;
                    old_selection<=selection;
                end
                if (full || lane==5) begin
                    old_footer<=full ? (sandbox ? maze_digits[15:12] : status) : footer_state;
                    old_demo<=demo;
                    old_restart<=restart_label;
                end
                if (full || lane==6) begin
                    old_landed<=landed;
                    old_scores<=scores;
                end
            end
        end
    end

    scene_renderer scene(.walls(walls),
        .sandbox(old_sandbox),.spawn(spawn),.addr_lcd(addr_lcd),.tile_lcd(tile_lcd),
        .maze(old_maze), .maze_digits(old_digits),
        .clk(clk), .mode(old_mode), .demo(old_demo), .restart_label(old_restart), .px(px), .py(py),
        .ball_x(old_x), .ball_y(old_y), .earth_y(old_earth),
        .mars_y(old_mars), .moon_y(old_moon), .coord_x(coord_x), .coord_y(coord_y),
        .status(old_status), .landed(old_landed), .scores(old_scores),
        .selection(old_selection), .rgb(rgb)
    );
endmodule

// Quartus 18.1 会把普通常数乘法折回 LE，显式指定使用专用乘法器。
module lcd_scale #(parameter signed [8:0] FACTOR=9'sd146)(
    input signed [8:0] delta, output signed [17:0] product
);
    lpm_mult #(.lpm_widtha(9), .lpm_widthb(9), .lpm_widthp(18),
               .lpm_representation("SIGNED"), .lpm_pipeline(0),
               .lpm_hint("DEDICATED_MULTIPLIER_CIRCUITRY=YES")) scale(
        .dataa(delta), .datab(FACTOR), .result(product),
        .aclr(1'b0), .sclr(1'b0), .clock(1'b0), .clken(1'b1), .sum(1'b0)
    );
endmodule
