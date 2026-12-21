`timescale 1ns/1ps
// DAC081S101：SYNC 拉低期间恰好 16 个下降沿，先发最高位。
// 速度零点在 128。位置模式直接给出屏幕坐标的缩放值。
module wave_out(
    input clk,rst,send,
    input [1:0] channel,
    input signed [19:0] vx,vy,
    input [8:0] x,
    input [7:0] y,
    output reg sync_n,sclk,
    output sdi
);
    reg [7:0] code;
    reg [15:0] frame;
    reg [4:0] count;
    assign sdi=frame[15];
    function [7:0] velocity;
        input signed [19:0] v;
        begin
            velocity=v[11:4]+8'd128;
            if (v>=2048) velocity=255;
            if (v<= -2048) velocity=0;
        end
    endfunction
    always @* begin
        case(channel)
            0: code=velocity(vx);
            1: code=velocity(vy);
            2: code=x[8:1];
            default: code=y;
        endcase
    end
    always @(posedge clk) begin
        if (rst) begin
            sync_n<=1;
            sclk<=0;
            count<=0;
            frame<=0;
        end else if (sync_n) begin
            if (send) begin
                frame<={4'b0000,code,4'b0000};
                sync_n<=0;
                count<=0;
            end
        end else if (count==16) sync_n<=1;
        else if (sclk) begin
            sclk<=0;
            count<=count+1'b1;
        end else begin
            sclk<=1;
            if (count!=0) frame<={frame[14:0],1'b0};
        end
    end
endmodule
