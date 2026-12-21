`timescale 1ns/1ps
// U13 管位选，U14 管段选。逻辑上第 0 位在右边，硬件 DIG1 在左边，因此翻转位选顺序。
// 先发段码再发位选。每个字节高位先发，最后给 RCK 一个锁存脉冲。
module seg_serial(
    input clk,rst, input [7:0] digit_n,segments,
    output wire din, output reg sck,rck
);
    wire [7:0] physical;
    genvar j;
    generate for(j=0;j<8;j=j+1) begin: rev
        assign physical[j]=digit_n[7-j];
    end endgenerate
    reg [15:0] bits;
    reg [5:0] phase;
    reg [7:0] previous;
    assign din=bits[15];
    always @(posedge clk) begin
        if(rst) begin
            phase<=0; sck<=0; rck<=0; bits<=0; previous<=8'hff;
        end else begin
            previous<=digit_n;
            if(phase==0) begin
                if(digit_n!=8'hff && previous==8'hff) begin
                    bits<={segments,physical}; phase<=1;
                end
            end else if(phase<=32) begin
                sck<=phase[0];
                if(!phase[0]) bits<={bits[14:0],1'b0};
                phase<=phase+1'b1;
            end else begin
                rck<=phase==33;
                if (phase == 33) phase <= 34;
                else phase <= 0;
            end
        end
    end
endmodule
