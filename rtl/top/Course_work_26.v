`timescale 1ns/1ps
// STEP MAX10 + BaseBoard V4.0。顶层按数据流连接各模块。
// 所有电路共享 12 MHz 时钟，运动模块每 10 ms 更新一步。
module Course_work_26 #(
    parameter integer STEP_CYCLES = 120000,
    parameter integer ROW_CYCLES = 36000,
    parameter SWAP_XY = 0, NEG_X = 0, NEG_Y = 0,
    parameter integer CAL_CYCLES = 24000000
)(
    input clk, rst_n,
    input [3:0] sw, col_n,
    output [3:0] row_n,
    inout scl, sda,
    output [7:0] led_n,
    output lcd_blk, lcd_rst_n, lcd_cs_n, lcd_sck, lcd_mosi, lcd_dc,
    output seg_sck, seg_din, seg_rck,
    input wifi_rx, output wifi_tx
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
    wire req, busy, done, cancel_cal;
    wire ready, fault, valid, offline, timeout_flag;
    wire signed [19:0] live_x, live_y;

    gravity_input #(.SWAP_XY(SWAP_XY), .NEG_X(NEG_X), .NEG_Y(NEG_Y)) sensor(
        .clk(clk), .rst_n(!rst), .scl(scl), .sda(sda),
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
    wire [3:0] status, board_status;
    phone_control controls(
        .clk(clk), .rst(rst), .demo(demo), .mode(mode), .active(active),
        .board_update(board_update), .board_x(board_x), .board_y(board_y),
        .ax(ax), .ay(ay), .physical(press[3:0]), .remote(remote),
        .phone(phone), .update(update), .keys(keys), .gx(gx), .gy(gy)
    );
    phone_link wireless(
        .clk(clk), .rst(rst), .rx(wifi_rx), .tx(wifi_tx),
        .active(active), .keys(remote), .ax(ax), .ay(ay),
        .mode(mode), .started(started), .phone(phone), .demo(demo),
        .offline(offline), .calibrating(calibrating), .status(status),
        .x(x), .y(y), .gx(gx), .gy(gy), .vx(vx), .vy(vy),
        .earth(earth_y), .mars(mars_y), .moon(moon_y), .scores(scores),
        .selection(selection), .landed(landed), .maze(maze), .maze_digits(maze_digits)
    );
    gravitylab_top #(.STEP_CYCLES(STEP_CYCLES)) lab(
        .clk(clk), .rst(rst), .keys(keys), .gx(gx), .gy(gy), .sensor_valid(update),
        .calib_req(req), .calib_busy(busy), .calib_done(done || cancel_cal),
        .calibrating(calibrating), .mode(mode), .selection(selection),
        .ball_x(x), .ball_y(y), .hit(), .earth_y(earth_y), .mars_y(mars_y),
        .moon_y(moon_y), .landed(landed), .steps(steps), .scores(scores), .started(started), .vx(vx), .vy(vy),
        .maze(maze), .won(won), .trapped(trapped), .maze_digits(maze_digits)
    );

    // 5. 三个显示设备各自读取状态，互不等待。
    status_led indicators(
        .mode(mode), .demo(demo), .timeout_flag(timeout_flag), .offline(offline),
        .calibrating(calibrating), .ready(ready), .negative_x(gx[19]), .negative_y(gy[19]),
        .selection(selection), .landed(landed), .led_n(led_n)
    );
    wire [31:0] normal_digits;
    reg [31:0] digits;
    always @* begin
        digits=normal_digits;
        if (maze) digits=maze_digits;
    end
    result_view view(
        .mode(mode), .selection(selection), .steps(steps),
        .ball_x(x), .ball_y(y), .digits(normal_digits)
    );
    seg_display display(
        .clk(clk), .rst(rst), .digits(digits), .show_decimal(mode || maze),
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
            if (calibrating) screen_status = 1;
        end
    end
    assign status = screen_status;
    lcd_if panel(
        .maze(maze), .maze_digits(maze_digits),
        .demo(demo), .status(status), .selection(selection), .landed(landed), .scores(scores),
        .clk(clk), .rst(rst), .mode(mode), .x(x), .y(y),
        .ey(earth_y), .my(mars_y), .ly(moon_y),
        .rst_n(lcd_rst_n), .cs_n(lcd_cs_n), .sck(lcd_sck), .mosi(lcd_mosi), .dc(lcd_dc)
    );
    assign lcd_blk = lcd_rst_n;
endmodule
