`timescale 1ns/1ps
// 可选的向右倾角锁存。顶层没有启用此选项，平时每次都传递实时输入。
module input_hold(
    input clk, rst_n, trial_mode, live_valid,
    input signed [19:0] live_x, live_y,
    output reg signed [19:0] gx, gy,
    output reg sensor_valid, held
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            gx <= 0;
            gy <= 0;
            sensor_valid <= 0;
            held <= 0;
        end else begin
            sensor_valid <= 0;
            if (!trial_mode) held <= 0;
            if (live_valid) begin
                if (trial_mode && held) begin
                    sensor_valid <= 1;
                end else if (!trial_mode || live_x > 0) begin
                    gx <= live_x;
                    gy <= live_y;
                    sensor_valid <= 1;
                    held <= trial_mode;
                end
            end
        end
    end
endmodule
