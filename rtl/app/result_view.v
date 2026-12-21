`timescale 1ns/1ps
module result_view(
    input mode, input [1:0] selection, input [15:0] steps,
    input [8:0] ball_x, input [7:0] ball_y,
    output reg [31:0] digits
);
    // 二进制转十进制。每次移入一位前，给所有大于等于 5 的十进制位加 3。
    // 每位用四个比特保存。当前坐标和计时值不超过 319。
    function [15:0] bcd;
        input [9:0] value;
        integer i,j;
        begin
            bcd=0;
            for (i=9;i>=0;i=i-1) begin
                for (j=0;j<3;j=j+1)
                    if (bcd[j*4+:4]>=5) bcd[j*4+:4]=bcd[j*4+:4]+4'd3;
                bcd={bcd[14:0],value[i]};
            end
        end
    endfunction
    // 左四位显示 X 或档位百分比，右四位显示 Y 或百分之一秒。
    always @* begin
        if (mode) begin
            case (selection)
                0: digits[31:16] = 16'h0100;
                1: digits[31:16] = 16'h0038;
                default: digits[31:16] = 16'h0017;
            endcase
            digits[15:0] = bcd(steps[9:0]);
        end else begin
            digits[31:16] = bcd({1'b0, ball_x});
            digits[15:0] = bcd({2'b00, ball_y});
        end
    end
endmodule
