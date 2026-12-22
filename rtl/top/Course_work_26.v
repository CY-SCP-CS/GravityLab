`timescale 1ns/1ps
// STEP MAX10 + BaseBoard V4.0。顶层按数据流连接各模块。
// 所有电路共享 12 MHz 时钟，运动模块每 10 ms 更新一步。
module Course_work_26 #(
    parameter integer STEP_CYCLES = 120000,
    parameter integer ROW_CYCLES = 36000,
    // 板载 ADXL345 的 Y 轴与屏幕向下方向相反。手机和拨码不经过这里。
    parameter SWAP_XY = 0, NEG_X = 0, NEG_Y = 1,
    parameter integer CAL_CYCLES = 24000000
)(
    input clk, rst_n,
    input [3:0] sw, col_n,
    output [3:0] row_n,
    inout scl, sda,
    output [7:0] led_n,
    output lcd_blk, lcd_rst_n, lcd_cs_n, lcd_sck, lcd_mosi, lcd_dc,
    output seg_sck, seg_din, seg_rck,
    input wifi_rx, output wifi_tx,
    input enc_a,enc_b,enc_n,
    output beep,dac_sync_n,dac_sclk,dac_sdi
);
    // 1. 核心板 KEY4 全局复位。矩阵键盘第一行对应 K1 至 K4。
    wire rst;
    wire [15:0] press;
    wire [3:0] rows;

    reset_sync resetter(.clk(clk), .rst_n(rst_n), .rst(rst));
    key_scan #(.ROW_CYCLES(ROW_CYCLES)) keyboard(
        .clk(clk), .rst(rst), .col_n(col_n), .row_n(rows), .press(press)
    );
    // bufif0 仅在控制端为 0 时驱动。未选中的行保持高阻。
    genvar i;
    generate
        for (i=0; i<4; i=i+1) begin: matrix
            bufif0 row_driver(row_n[i], 1'b0, rst || rows[i]);
        end
    endgenerate

    // 2. 采集、校准以及故障监视。
    wire mem_req,mem_write,mem_done,mem_error;
    wire [7:0] mem_addr,mem_out,mem_in;
    wire req, busy, done, cancel_cal;
    wire ready, fault, valid, offline, timeout_flag;
    wire signed [19:0] live_x, live_y;

    gravity_input #(.SWAP_XY(SWAP_XY), .NEG_X(NEG_X), .NEG_Y(NEG_Y)) sensor(
        .clk(clk), .rst_n(!rst), .scl(scl), .sda(sda),
        .mem_req(mem_req),.mem_write(mem_write),.mem_addr(mem_addr),.mem_out(mem_out),
        .mem_done(mem_done),.mem_error(mem_error),.mem_in(mem_in),
        .calib_req(req), .cancel_cal(cancel_cal), .calib_busy(busy), .calib_done(done),
        .ready(ready), .fault(fault), .sensor_valid(valid), .gx(live_x), .gy(live_y),
        .trial_mode(1'b0), .held(), .raw_x(), .raw_y(), .raw_z(), .raw_valid()
    );
    sensor_monitor #(.CAL_CYCLES(CAL_CYCLES)) monitor(
        .clk(clk), .rst(rst), .ready(ready), .fault(fault), .valid(valid),
        .calib_req(req), .calib_busy(busy), .calib_done(done),
        .offline(offline), .cancel_cal(cancel_cal), .timeout_flag(timeout_flag)
    );

    // 3. 运动模块只接收统一的 gx、gy 和更新信号。
    wire demo, update, board_update, phone, active;
    wire signed [19:0] board_x, board_y, vx, vy;
    wire signed [7:0] ax, ay;
    wire [3:0] keys, remote;
    wire signed [19:0] gx, gy;
    input_select source_select(
        .clk(clk), .rst(rst), .sw(sw), .live_x(live_x), .live_y(live_y),
        .valid(valid), .offline(offline), .demo(demo), .gx(board_x), .gy(board_y), .update(board_update)
    );

    // 4. 手动模式屏蔽校准键。校准超时与正常结束都会解除暂停。

    wire calibrating, mode, maze, won, trapped;
    wire [31:0] maze_digits;
    wire [1:0] selection;
    wire [8:0] x;
    wire [7:0] y, earth_y, mars_y, moon_y;
    wire [2:0] landed;
    wire [15:0] steps;
    wire [23:0] scores;
    wire started;
    wire [3:0] status, board_status,notice;
    wire [63:0] walls;
    wire [1:0] playback,gain,friction,ranking;
    wire [7:0] offset,settings,lamps,pointer_y;
    wire [8:0] pointer_x;
    wire [19:0] best;
    wire hit,impact,mute,show_lamps,left,right,hold,editing,dirty,assisted;
    wire signed [19:0] raw_gx,raw_gy;
    wire [3:0] extra_key;
    reg [15:0] actions;
    always @* begin
        actions=press;
        actions[3:0]=press[3:0] | remote;
        if (extra_key>=5 && extra_key<=15) actions[extra_key-1'b1]=1;
    end
    wire sandbox,tile_changed;
    wire [6:0] addr_a,addr_b,addr_lcd,spawn;
    wire [2:0] tile_a,tile_b,tile_lcd,gravity;
    wire [11:0] cfg;
    wire [15:0] hud;
    wire scene_active=maze || sandbox;
    wire [6:0] anchor;
    wire rope_enabled,attached;
    wire [6:0] addr_phone;
    wire [2:0] tile_phone;
    lab_panel extras(
        .anchor(anchor),.anchored(rope_enabled),
        .addr_phone(addr_phone),.tile_phone(tile_phone),
        .sandbox(sandbox),.calibrating(calibrating),.cfg(cfg),.gravity(gravity),
        .spawn(spawn),.hud(hud),.tile_changed(tile_changed),
        .addr_a(addr_a),.addr_b(addr_b),.addr_lcd(addr_lcd),
        .tile_a(tile_a),.tile_b(tile_b),.tile_lcd(tile_lcd),
        .clk(clk),.rst(rst),.maze(maze),.mode(mode),.won(won),.assisted(assisted),
        .level(selection),.playback(playback),.press(actions),
        .a(enc_a),.b(enc_b),.button_n(enc_n),.digits(maze_digits),
        .vx(vx),.vy(vy),.x(x),.y(y),.sync_n(dac_sync_n),.sclk(dac_sclk),.sdi(dac_sdi),
        .walls(walls),.gain(gain),.friction(friction),.ranking(ranking),
        .editing(editing),.mute(mute),.left(left),.right(right),.hold(hold),.redraw(dirty),
        .pointer_x(pointer_x),.pointer_y(pointer_y),.best(best),.notice(notice),
        .settings(settings),.lamps(lamps),.show_lamps(show_lamps),
        .mem_req(mem_req),.mem_write(mem_write),.mem_addr(mem_addr),.mem_out(mem_out),
        .mem_done(mem_done),.mem_error(mem_error),.mem_in(mem_in)
    );
    reg [8:0] view_x;
    reg [7:0] view_y;
    reg [31:0] view_digits;
    always @* begin
        view_x=x;
        view_y=y;
        view_digits=maze_digits;
        if (editing) begin
            view_x=pointer_x;
            view_y=pointer_y;
        end
        if (ranking!=0) view_digits={10'd0,ranking,best};
    end
    phone_control controls(
        .clk(clk), .rst(rst), .demo(demo), .mode(mode), .active(active),
        .board_update(board_update), .board_x(board_x), .board_y(board_y),
        .ax(ax), .ay(ay), .physical(press[3:0]), .remote(remote),
        .phone(phone), .update(update), .keys(keys), .gx(raw_gx), .gy(raw_gy)
    );
    gain_axis scale_x(raw_gx,gain,gx);
    gain_axis scale_y(raw_gy,gain,gy);
    reg [2:0] phone_flags;
    always @* begin
        phone_flags=landed;
        if (maze) phone_flags={editing,ranking!=0,assisted};
    end
    wire [1:0] trial_kind;
    phone_link wireless(
        .trial_kind(trial_kind),.anchor(anchor),.anchored(rope_enabled),.attached(attached),
        .sandbox(sandbox),.spawn(spawn),.cfg(cfg),.hud(hud),.addr_phone(addr_phone),.tile_phone(tile_phone),
        .walls(walls),.settings(settings),.extra_key(extra_key),
        .clk(clk), .rst(rst), .rx(wifi_rx), .tx(wifi_tx),
        .active(active), .keys(remote), .ax(ax), .ay(ay),
        .mode(mode), .started(started), .phone(phone), .demo(demo),
        .offline(offline), .calibrating(calibrating), .status(status),
        .x(view_x), .y(view_y), .gx(gx), .gy(gy), .vx(vx), .vy(vy),
        .earth(earth_y), .mars(mars_y), .moon(moon_y), .scores(scores),
        .selection(selection), .landed(phone_flags), .maze(maze), .maze_digits(view_digits)
    );
    reg [3:0] commands;
    reg [31:0] lcd_digits;
    always @* begin
        commands=actions[7:4];
        // 实验与迷宫互斥，借用 LCD 专用数据的低两位。
        lcd_digits=view_digits;
        if (mode) lcd_digits[1:0]=trial_kind;
        if (sandbox) begin
            commands={1'b0,actions[6],1'b0,actions[4]};
            lcd_digits={rope_enabled,attached && rope_enabled,anchor,7'd0,hud};
        end
    end
    gravitylab_top #(.STEP_CYCLES(STEP_CYCLES)) lab(
        .next_trial(actions[8]),.trial_kind(trial_kind),
        .anchor(anchor),.anchored(rope_enabled),.tie(actions[5]),.cut(actions[7]),.attached(attached),
        .sandbox(sandbox),.spawn(spawn),.cfg(cfg),.gravity(gravity),
        .addr_a(addr_a),.addr_b(addr_b),.tile_a(tile_a),.tile_b(tile_b),
        .walls(walls),.friction(friction),.commands(commands),
        .left(left),.right(right),.hold(hold),.editing(editing),
        .playback(playback),.offset(offset),.assisted(assisted),.impact(impact),
        .clk(clk), .rst(rst), .keys(keys), .gx(gx), .gy(gy), .sensor_valid(update),
        .calib_req(req), .calib_busy(busy), .calib_done(done || cancel_cal),
        .calibrating(calibrating), .mode(mode), .selection(selection),
        .ball_x(x), .ball_y(y), .hit(hit), .earth_y(earth_y), .mars_y(mars_y),
        .moon_y(moon_y), .landed(landed), .steps(steps), .scores(scores), .started(started), .vx(vx), .vy(vy),
        .maze(maze), .won(won), .trapped(trapped), .maze_digits(maze_digits)
    );

    // 5. 三个显示设备各自读取状态，互不等待。
    wire [7:0] plain_led;
    reg [7:0] panel_led;
    always @* begin
        panel_led=plain_led;
        if (show_lamps) panel_led=~lamps;
        if (maze && playback!=0) panel_led=~offset;
    end
    feedback sounds(clk,rst,mute,hit || impact,trapped,won || (&landed),
        |actions,panel_led,led_n,beep);
    status_led indicators(
        .mode(mode), .demo(demo), .timeout_flag(timeout_flag), .offline(offline),
        .calibrating(calibrating), .ready(ready), .negative_x(gx[19]), .negative_y(gy[19]),
        .selection(selection), .landed(landed), .led_n(plain_led)
    );
    wire [31:0] normal_digits;
    reg [31:0] digits;
    always @* begin
        digits=normal_digits;
        if (scene_active) digits=view_digits;
    end
    result_view view(
        .mode(mode), .selection(selection), .steps(steps),
        .ball_x(x), .ball_y(y), .digits(normal_digits)
    );
    seg_display display(
        .clk(clk), .rst(rst), .digits(digits), .show_decimal(mode || scene_active),
        .din(seg_din), .sck(seg_sck), .rck(seg_rck)
    );
    ui_status messages(
        .clk(clk), .rst(rst), .mode(mode), .demo(demo), .calibrating(calibrating),
        .done(done), .timeout_flag(timeout_flag), .ready(ready), .fault(fault),
        .offline(offline), .center(keys[1] && !keys[2] && !req && !calibrating),
        .started(started), .finished(&landed), .status(board_status)
    );
    // 手机接管实时运动时，LCD 的 K1 校准针对手机当前握姿。
    reg [3:0] screen_status;
    always @* begin
        screen_status = board_status;
        if (phone && !mode && !calibrating) screen_status = 12;
        if (maze) begin
            screen_status = 13;
            if (!phone && !demo && offline) screen_status = 3;
            if (!phone && !demo && timeout_flag) screen_status = 4;
            if (trapped) screen_status = 14;
            if (won) screen_status = 15;
            if (notice!=13) screen_status=notice;
            if (calibrating) screen_status = 1;
        end
    end
    assign status = screen_status;
    lcd_if panel(
        .walls(walls),.dirty(dirty),.sandbox(sandbox),.tile_changed(tile_changed),
        .spawn(spawn),.addr_lcd(addr_lcd),.tile_lcd(tile_lcd),
        .maze(scene_active), .maze_digits(lcd_digits),
        .demo(demo), .status(status), .selection(selection), .landed(landed), .scores(scores),
        .clk(clk), .rst(rst), .mode(mode), .x(view_x), .y(view_y),
        .ey(earth_y), .my(mars_y), .ly(moon_y),
        .rst_n(lcd_rst_n), .cs_n(lcd_cs_n), .sck(lcd_sck), .mosi(lcd_mosi), .dc(lcd_dc)
    );
    assign lcd_blk = lcd_rst_n;
endmodule
