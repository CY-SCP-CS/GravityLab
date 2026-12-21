`timescale 1ns/1ps
// 从 y=80 静止释放，到达 y=192 时停表。每次 tick 为 0.01 秒。
module drop_trial #(parameter integer A=1468)(
    input clk, rst, start, tick,
    output [7:0] y,
    output reg [15:0] steps,
    output reg done
);
    // 速度保留 16 位小数。保存两倍位移以免 A/2 的小数被舍去。
    // 由 s' = s + v + A/2 得 2s' = 2s + 2v + A。
    reg running;
    reg signed [31:0] velocity, twice_distance;
    wire signed [31:0] next_distance = twice_distance + 2*velocity + A;
    localparam signed [31:0] TARGET = (192-80) << 17;
    assign y = 8'd80 + twice_distance[24:17];

    always @(posedge clk) begin
        if (rst || start) begin
            running <= start && !rst;
            velocity <= 0;
            twice_distance <= 0;
            steps <= 0;
            done <= 0;
        end else if (tick && running) begin
            steps <= steps + 1'b1;
            if (next_distance >= TARGET) begin
                twice_distance <= TARGET;
                done <= 1;
                running <= 0;
            end else begin
                twice_distance <= next_distance;
                velocity <= velocity + A;
            end
        end
    end
endmodule
