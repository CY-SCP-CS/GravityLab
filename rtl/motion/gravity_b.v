`timescale 1ns/1ps
// 实时模式运行单球。实验模式暂停单球，三组实验计算共用起跑信号和节拍。
// 独立调用时不假定 tick 间隔；整机传入 tick_gen 的周期。
module gravity_b #(parameter integer STEP_CYCLES=1)(
    input clk, rst, mode, reset_ball, start_trial, physics_tick,
    input signed [12:0] updated_x, updated_y,
    output signed [19:0] x, y, vx, vy,
    output hit, hit_right,
    output [7:0] earth_y, mars_y, moon_y,
    output [15:0] earth_steps, mars_steps, moon_steps,
    output earth_done, mars_done, moon_done,
    input [1:0] kind
);
    physics_core live(
        .clk(clk), .rst(rst), .reset_ball(reset_ball || mode),
        .physics_tick(physics_tick && !mode),
        .updated_x(updated_x), .updated_y(updated_y), .x(x), .y(y), .vx(vx), .vy(vy),
        .hit(hit), .hit_right(hit_right)
    );

    // 每个实验独立停表，退出模式后统一清零。加速度常数用 Q16 表示。
    wire clear_trial = rst || !mode;
    generate
    if (STEP_CYCLES >= 3) begin : shared
        drop_trials trials(.kind(kind),
            .clk(clk), .rst(clear_trial), .start(start_trial), .tick(physics_tick),
            .earth_y(earth_y), .mars_y(mars_y), .moon_y(moon_y),
            .earth_steps(earth_steps), .mars_steps(mars_steps), .moon_steps(moon_steps),
            .earth_done(earth_done), .mars_done(mars_done), .moon_done(moon_done)
        );
    end else begin : fast_ticks
        // 仅兼容原落体每 1 或 2 拍更新的独立调用，板级编译不生成这三路。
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
    end
    endgenerate
endmodule
