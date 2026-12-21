`timescale 1ns/1ps
// Logical parallel interface: digit 0 is rightmost. Blank while changing segments.
module seg_scan #(parameter integer SLOT=12000)(
    input clk,rst, input [31:0] digits, input [7:0] dots,
    output reg [7:0] digit_n,segments
);
    wire next;
    reg [2:0] index;
    reg load;
    wire [6:0] abc;
    // 每位占 4 比特。0 号从最右边开始，切换前先关闭位选。
    wire [3:0] digit = digits[index*4 +: 4];
    tick_gen #(.PERIOD(SLOT)) timer(.clk(clk), .restart(rst), .tick(next));
    seg_decode decode(.digit(digit), .abc(abc));
    always @(posedge clk) begin
        if (rst) begin index<=0; digit_n<=8'hff; segments<=0; load<=1; end
        else if (next) begin
            digit_n<=8'hff; index<=index+1'b1; load<=1;
        end else if (load) begin
            segments<={dots[index],abc}; load<=0;
        end else digit_n<=~(8'b1<<index);
    end
endmodule
