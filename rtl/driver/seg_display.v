`timescale 1ns/1ps
// 组合扫描器和 74HC595 发送器。小数点在从右数第三位，表示秒。
module seg_display(
    input clk, rst,
    input [31:0] digits,
    input show_decimal,
    output din, sck, rck
);
    wire [7:0] dots = {5'b0, show_decimal, 2'b0};
    wire [7:0] digit_n, segments;

    seg_scan scan(
        .clk(clk), .rst(rst), .digits(digits), .dots(dots),
        .digit_n(digit_n), .segments(segments)
    );
    seg_serial serial(
        .clk(clk), .rst(rst), .digit_n(digit_n), .segments(segments),
        .din(din), .sck(sck), .rck(rck)
    );
endmodule
