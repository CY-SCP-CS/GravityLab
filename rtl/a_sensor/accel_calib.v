`timescale 1ns/1ps
// 收集 64 次有效采样后，同时更新两个轴的零偏。中途取消保留原值。
module accel_calib(
    input clk, rst_n, calib_req, cancel_cal, raw_valid,
    input signed [15:0] raw_x, raw_y,
    output reg signed [15:0] bias_x, bias_y,
    output reg calib_busy, calib_done
);
    reg signed [21:0] sum_x, sum_y;
    reg [5:0] count;
    wire signed [21:0] next_x = sum_x + raw_x;
    wire signed [21:0] next_y = sum_y + raw_y;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum_x <= 0;
            sum_y <= 0;
            count <= 0;
            bias_x <= 0;
            bias_y <= 0;
            calib_busy <= 0;
            calib_done <= 0;
        end else begin
            calib_done <= 0;
            if (cancel_cal) begin
                calib_busy <= 0;
            end else if (calib_req && !calib_busy) begin
                sum_x <= 0;
                sum_y <= 0;
                count <= 0;
                calib_busy <= 1;
            end else if (calib_busy && raw_valid) begin
                sum_x <= next_x;
                sum_y <= next_y;
                count <= count + 1'b1;
                // count 从 0 开始。丢弃低 6 位等价于算术右移 6 位。
                if (count == 63) begin
                    bias_x <= next_x[21:6];
                    bias_y <= next_y[21:6];
                    calib_busy <= 0;
                    calib_done <= 1;
                end
            end
        end
    end
endmodule
