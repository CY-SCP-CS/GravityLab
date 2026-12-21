`timescale 1ns/1ps
// 四档输入灵敏度。乘法前先扩展符号，仍保留 8 位小数。
module gain_axis(
    input signed [19:0] raw,input [1:0] gain,
    output reg signed [19:0] adjusted
);
    wire signed [9:0] value=raw[9:0];
    always @* begin
        case(gain)
            0: adjusted=value/20'sd2;
            1: adjusted=value;
            2: adjusted=value+value/20'sd2;
            default: adjusted=value*20'sd2;
        endcase
    end
endmodule
