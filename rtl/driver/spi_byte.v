`timescale 1ns/1ps
// SPI 模式 0。空闲时接受一个字节，先发最高位，下降沿切换数据。
module spi_byte(
    input clk, rst, start,
    input [7:0] data,
    output busy, mosi,
    output reg sck
);
    reg [7:0] shift;
    reg [3:0] remaining;
    assign busy = remaining != 0;
    assign mosi = shift[7];

    always @(posedge clk) begin
        if (rst) begin
            remaining <= 0;
            shift <= 0;
            sck <= 0;
        end else if (busy) begin
            sck <= !sck;
            if (sck) begin
                shift <= shift << 1;
                remaining <= remaining - 1'b1;
            end
        end else if (start) begin
            shift <= data;
            remaining <= 8;
        end
    end
endmodule
