`timescale 1ns/1ps
// 实时模式运行单球。实验模式暂停单球，三组落体计算共用起跑信号和节拍。
module gravity_b(
    input clk, rst, mode, reset_ball, start_trial, physics_tick, sensor_valid,
    input signed [19:0] gx, gy,
    output signed [19:0] x, y, vx, vy,
    output hit, hit_right,
    output [7:0] earth_y, mars_y, moon_y,
    output [15:0] earth_steps, mars_steps, moon_steps,
    output earth_done, mars_done, moon_done
);
    physics_core live(
        .clk(clk), .rst(rst), .reset_ball(reset_ball || mode),
        .physics_tick(physics_tick && !mode), .sensor_valid(sensor_valid),
        .gx(gx), .gy(gy), .x(x), .y(y), .vx(vx), .vy(vy),
        .hit(hit), .hit_right(hit_right)
    );

    // 每个实验独立停表，退出模式后统一清零。加速度常数用 Q16 表示。
    wire clear_trial = rst || !mode;
    drop_trial #(.A(1468)) earth(
        .clk(clk), .rst(clear_trial), .start(start_trial), .tick(physics_tick),
        .y(earth_y), .steps(earth_steps), .done(earth_done)
    );
    drop_trial #(.A(558)) mars(
        .clk(clk), .rst(clear_trial), .start(start_trial), .tick(physics_tick),
        .y(mars_y), .steps(mars_steps), .done(mars_done)
    );
    drop_trial #(.A(242)) moon(
        .clk(clk), .rst(clear_trial), .start(start_trial), .tick(physics_tick),
        .y(moon_y), .steps(moon_steps), .done(moon_done)
    );
endmodule
