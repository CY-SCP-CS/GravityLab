`timescale 1ns/1ps
// 先校正零偏和方向，再计算最近四个样本的均值，最后消除抖动并缩放。
module gravity_filter #(
    parameter SWAP_XY=0, NEG_X=0, NEG_Y=0,
    parameter integer DEAD=4, GAIN_Q8=64
)(
    input clk, rst_n, clear, raw_valid,
    input signed [15:0] raw_x, raw_y, bias_x, bias_y,
    output reg signed [19:0] gx, gy,
    output reg sensor_valid
);
    wire signed [16:0] dx = raw_x - bias_x;
    wire signed [16:0] dy = raw_y - bias_y;
    reg signed [16:0] x, y;

    // 横向右为正，纵向下为正。先换轴再反向。
    always @* begin
        x = dx;
        y = dy;
        if (SWAP_XY) begin
            x = dy;
            y = dx;
        end
        if (NEG_X) x = -x;
        if (NEG_Y) y = -y;
    end

    reg signed [16:0] x1, x2, x3, y1, y2, y3;
    wire signed [18:0] sum_x = x + x1 + x2 + x3;
    wire signed [18:0] sum_y = y + y1 + y2 + y3;

    // 1g 约等于 256 个计数。四样本和除以 1024，再乘以 Q8 增益。
    // 正负半格均向远离零的方向舍入。
    function signed [19:0] scale;
        input signed [18:0] total;
        reg signed [31:0] magnitude, scaled;
        begin
            // 板级增益为 64：有符号除 16，半格向远离零方向舍入。
            // 四个 17 位差值的和不会溢出 20 位；保留通用增益路径。
            if (GAIN_Q8==64) begin
                if (total>=-4*DEAD && total<=4*DEAD) scale=0;
                else scale=($signed(total) + (total[18] ? 20'sd7 : 20'sd8)) >>> 4;
            end else begin
                magnitude = total;
                if (total < 0) magnitude = -total;
                scaled = (magnitude * GAIN_Q8 + 512) / 1024;
                if (magnitude <= 4*DEAD) scaled = 0;
                if (total < 0) scaled = -scaled;
                if (scaled > 524287) scaled = 524287;
                if (scaled < -524288) scaled = -524288;
                scale = scaled[19:0];
            end
        end
    endfunction

    // clear 是同步清空，校准期间不能把旧读数带入下一轮平均。
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x1 <= 0;
            x2 <= 0;
            x3 <= 0;
            y1 <= 0;
            y2 <= 0;
            y3 <= 0;
            gx <= 0;
            gy <= 0;
            sensor_valid <= 0;
        end else if (clear) begin
            x1 <= 0;
            x2 <= 0;
            x3 <= 0;
            y1 <= 0;
            y2 <= 0;
            y3 <= 0;
            gx <= 0;
            gy <= 0;
            sensor_valid <= 0;
        end else begin
            sensor_valid <= raw_valid;
            if (raw_valid) begin
                x1 <= x;
                x2 <= x1;
                x3 <= x2;
                y1 <= y;
                y2 <= y1;
                y3 <= y2;
                gx <= scale(sum_x);
                gy <= scale(sum_y);
            end
        end
    end
endmodule
