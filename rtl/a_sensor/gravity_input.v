`timescale 1ns/1ps
// A 的数据通路。总线采集、校准、滤波、可选锁存通过有效脉冲交接。
module gravity_input #(
    parameter integer CLK_HZ=12000000, I2C_HZ=100000,
    parameter [6:0] ADDR=7'h53,
    parameter SWAP_XY=0, NEG_X=0, NEG_Y=0,
    parameter integer DEAD=4, GAIN_Q8=64
)(
    input clk, rst_n, calib_req, cancel_cal, trial_mode,
    inout scl, sda,
    output calib_busy, calib_done, ready, fault, held,
    output signed [19:0] gx, gy,
    output sensor_valid,
    output signed [15:0] raw_x, raw_y, raw_z,
    output raw_valid,
    input mem_req,mem_write,
    input [7:0] mem_addr,mem_out,
    output mem_done,mem_error,
    output [7:0] mem_in
);
    wire signed [15:0] bx, by;
    wire signed [19:0] filtered_x, filtered_y;
    wire filtered_valid;
    wire clear = calib_req || calib_busy || calib_done;

    accel_if #(.CLK_HZ(CLK_HZ), .I2C_HZ(I2C_HZ), .ADDR(ADDR)) sensor(
        .clk(clk), .rst_n(rst_n), .scl(scl), .sda(sda),
        .mem_req(mem_req), .mem_write(mem_write), .mem_addr(mem_addr), .mem_out(mem_out),
        .mem_done(mem_done), .mem_error(mem_error), .mem_in(mem_in),
        .raw_x(raw_x), .raw_y(raw_y), .raw_z(raw_z), .raw_valid(raw_valid),
        .ready(ready), .fault(fault)
    );
    accel_calib offsets(
        .clk(clk), .rst_n(rst_n), .calib_req(calib_req), .cancel_cal(cancel_cal),
        .raw_valid(raw_valid), .raw_x(raw_x), .raw_y(raw_y),
        .bias_x(bx), .bias_y(by), .calib_busy(calib_busy), .calib_done(calib_done)
    );
    gravity_filter #(
        .SWAP_XY(SWAP_XY), .NEG_X(NEG_X), .NEG_Y(NEG_Y), .DEAD(DEAD), .GAIN_Q8(GAIN_Q8)
    ) filter_xy(
        .clk(clk), .rst_n(rst_n), .clear(clear), .raw_valid(raw_valid),
        .raw_x(raw_x), .raw_y(raw_y), .bias_x(bx), .bias_y(by),
        .gx(filtered_x), .gy(filtered_y), .sensor_valid(filtered_valid)
    );
    // 当前三球实验使用固定常数，顶层将 trial_mode 接 0，始终传递实时值。
    input_hold select_input(
        .clk(clk), .rst_n(rst_n), .trial_mode(trial_mode),
        .live_valid(filtered_valid && !clear), .live_x(filtered_x), .live_y(filtered_y),
        .gx(gx), .gy(gy), .sensor_valid(sensor_valid), .held(held)
    );
endmodule
