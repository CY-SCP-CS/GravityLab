`timescale 1ns/1ps
// 只监视传感器状态，不解析寄存器，也不改变零偏。
module sensor_monitor #(
    parameter integer STALE_CYCLES = 1200000,   // 12 MHz 下为 100 ms
    parameter integer CAL_CYCLES = 24000000    // 12 MHz 下为 2 s
)(
    input clk, rst,
    input ready, fault, valid,
    input calib_req, calib_busy, calib_done,
    output offline, cancel_cal,
    output reg timeout_flag
);
    reg [31:0] sample_age;
    reg [31:0] elapsed;

    wire stale = sample_age >= STALE_CYCLES;
    assign offline = fault || !ready || (stale && !calib_busy && !valid);
    assign cancel_cal = calib_busy && (elapsed == CAL_CYCLES - 1);

    // 使用饱和计数，避免长期断线时回绕。
    always @(posedge clk) begin
        if (rst || valid || calib_done)
            sample_age <= 0;
        else if (!stale)
            sample_age <= sample_age + 1'b1;
    end

    always @(posedge clk) begin
        if (rst || !calib_busy || cancel_cal)
            elapsed <= 0;
        else
            elapsed <= elapsed + 1'b1;

        if (rst || calib_req || calib_done)
            timeout_flag <= 0;
        else if (cancel_cal)
            timeout_flag <= 1;
    end
endmodule
