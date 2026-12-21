`timescale 1ns/1ps
// 选择送给运动模块的加速度。输入、输出均为带 8 位小数的有符号数。
module input_select(
    input clk, rst,
    input [3:0] sw,
    input signed [19:0] live_x, live_y,
    input valid, offline,
    output demo,
    output reg signed [19:0] gx, gy,
    output reg update
);
    // 拨码开关来自芯片外部，先用两级寄存器同步。
    reg [3:0] first_sample, switches;
    reg was_demo;
    assign demo = switches[3];

    always @(posedge clk) begin
        if (rst) begin
            first_sample <= 0;
            switches <= 0;
            was_demo <= 0;
        end else begin
            first_sample <= sw;
            switches <= first_sample;
            was_demo <= demo;
        end
    end

    // SW1 单独接通为正，SW2 单独接通为负。32 / 256 = 0.125 像素/步²。
    reg signed [19:0] manual;
    always @* begin
        case (switches[1:0])
            2'b01: manual = 20'sd32;
            2'b10: manual = -20'sd32;
            default: manual = 0;
        endcase
    end

    always @* begin
        gx = 0;
        gy = 0;
        update = 1;
        if (demo) begin
            if (switches[2])
                gy = manual;
            else
                gx = manual;
        end else if (!offline) begin
            gx = live_x;
            gy = live_y;
            // 退出拨码模式的第一拍，用最近一次实测值覆盖手动输入。
            update = valid || was_demo;
        end
        // 离线时主动送出有效零值，清除运动模块中缓存的倾角。
    end
endmodule
