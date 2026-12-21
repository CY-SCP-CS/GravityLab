`timescale 1ns/1ps
// 处理一条轴。SIZE 是画面尺寸，R 是球半径，REST=128 表示保留一半速度。
module collision_unit #(
    parameter integer SIZE=320, R=8, REST=128
)(
    input signed [19:0] pos, vel,
    output reg signed [19:0] next_pos, next_vel,
    output reg hit, hit_high
);
    localparam integer LOW_EDGE = R << 8;
    localparam integer HIGH_EDGE = (SIZE - 1 - R) << 8;
    wire signed [20:0] predicted = pos + vel;

    // 有符号整数除法向零取整，正负速度的反弹大小相同。
    wire signed [31:0] product = vel * REST;
    wire signed [31:0] reflected = -product / 256;

    always @* begin
        next_pos = predicted[19:0];
        next_vel = vel;
        hit = 0;
        hit_high = 0;
        if (predicted <= LOW_EDGE) begin
            next_pos = LOW_EDGE[19:0];
            if (vel < 0) begin
                next_vel = reflected[19:0];
                hit = 1;
            end
        end else if (predicted >= HIGH_EDGE) begin
            next_pos = HIGH_EDGE[19:0];
            if (vel > 0) begin
                next_vel = reflected[19:0];
                hit = 1;
                hit_high = 1;
            end
        end
    end
endmodule
