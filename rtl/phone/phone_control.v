`timescale 1ns/1ps
// SW4 优先，其次是已授权的手机，最后是底板。手机 K1 单独记录零点。
module phone_control(
    input clk, rst, demo, mode, active, board_update,
    input signed [19:0] board_x, board_y,
    input signed [7:0] ax, ay,
    input [3:0] physical, remote,
    output phone, update,
    output reg [3:0] keys,
    output reg signed [19:0] gx, gy
);
    reg was_phone;
    reg signed [7:0] zero_x, zero_y;
    wire [3:0] pressed = physical | remote;
    assign phone = active && !demo;
    assign update = phone || was_phone || board_update;
    wire set_zero = phone && !mode && pressed[0] && !pressed[2];
    always @(posedge clk) begin
        was_phone <= phone;
        if (rst || !phone) begin
            zero_x <= 0;
            zero_y <= 0;
            was_phone <= 0;
        end else if (set_zero) begin
            zero_x <= ax;
            zero_y <= ay;
        end
    end
    always @* begin
        gx = board_x;
        gy = board_y;
        keys = pressed;
        if (demo) keys[0] = 0;
        if (phone) begin
            gx = ax - zero_x;
            gy = ay - zero_y;
            keys[0] = 0;
            if (set_zero) keys[1] = 1;
        end
    end
endmodule
