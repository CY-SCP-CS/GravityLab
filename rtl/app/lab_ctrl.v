`timescale 1ns/1ps
// 第一行按键。按键事件均为单周期脉冲，优先级为切换模式、校准、回中。
module lab_ctrl #(parameter integer STEP_CYCLES=120000)(
    input clk, rst,
    input [3:0] keys,
    input calib_busy, calib_done,
    output calib_req, calibrating, reset_ball, start_trial, physics_tick,
    output reg mode, maze,
    output reg [1:0] selection
);
    reg pending;
    assign calibrating = !mode && (pending || calib_busy);
    wire change_mode = keys[2] && !calibrating;
    assign calib_req = keys[0] && !mode && !change_mode && !calibrating;
    wire action = keys[1] && !change_mode && !calibrating && !calib_req;
    assign start_trial = mode && action;
    wire next_level = maze && keys[3] && !change_mode && !calibrating && !calib_req;
    assign reset_ball = !mode && (action || next_level || (pending && calib_done));

    // 重新起跑后等待完整一步才计时。
    wire restart = rst || calibrating || calib_req || action || next_level || change_mode;
    tick_gen #(.PERIOD(STEP_CYCLES)) step(
        .clk(clk), .restart(restart), .tick(physics_tick)
    );

    // 等待期间禁止重复请求，覆盖请求发出到传感器应答之间的间隔。
    always @(posedge clk) begin
        if (rst) pending <= 0;
        else if (calib_req) pending <= 1;
        else if (calib_done) pending <= 0;
    end

    always @(posedge clk) begin
        if (rst) begin
            mode <= 0;
            maze <= 0;
            selection <= 0;
        end else if (change_mode) begin
            // mode 专指三星球实验。两个标志均为零时是实时模式。
            mode <= !mode && !maze;
            maze <= mode;
            selection <= 0;
        end else if ((mode && keys[3]) || next_level) begin
            // K4 在实验中只切换查看对象，在迷宫中换关并重置成绩。
            if (mode && selection == 2) selection <= 0;
            else selection <= selection + 1'b1;
        end
    end
endmodule
