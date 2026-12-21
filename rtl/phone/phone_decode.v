`timescale 1ns/1ps
// 手机每帧 7 字节。A5 5A、序号、控制、X、Y、前六字节累加和。
// 滑动窗口允许多个 TCP 包拼成一帧，也允许一包多帧。
module phone_decode #(parameter integer EXPIRE=6000000)(
    input clk, rst, valid,
    input [7:0] data,
    input [2:0] client,
    output reg request, active,
    output reg [2:0] owner,
    output reg [7:0] serial,
    output reg [3:0] keys,
    output reg signed [7:0] ax, ay, output reg [3:0] extra_key
);
    reg [47:0] buffer;
    reg [2:0] previous;
    reg [22:0] age;
    reg linked;
    wire [7:0] number = buffer[31:24];
    wire [7:0] control = buffer[23:16];
    wire signed [7:0] x = buffer[15:8];
    wire signed [7:0] y = buffer[7:0];
    wire [7:0] sum = 8'hff + number + control + x + y;
    wire normal = control[7:5]==0 && (control[3:0]==0 || control[3:0]==1 ||
                 control[3:0]==2 || control[3:0]==4 || control[3:0]==8);
    wire extended=control[7:5]==1 && control[3:0]>=5;
    wire legal=normal || extended;
    wire in_range = x>=-64 && x<=64 && y>=-64 && y<=64;
    always @(posedge clk) begin
        request <= 0;
        extra_key <= 0;
        keys <= 0;
        if (rst) begin
            buffer <= 0;
            serial <= 0;
            owner <= 0;
            previous <= 0;
            age <= 0;
            linked <= 0;
            active <= 0;
            ax <= 0;
            ay <= 0;
        end else begin
            if (linked) begin
                if (age==EXPIRE-1) begin
                    active <= 0;
                    linked <= 0;
                    buffer <= 0;
                end else age <= age+1'b1;
            end
            if (valid && (!linked || client==owner)) begin
                previous <= client;
                if (client!=previous) buffer <= {40'd0,data};
                else begin
                    buffer <= {buffer[39:0],data};
                    if (buffer[47:32]==16'ha55a && sum==data && legal && in_range) begin
                        buffer <= 0;
                        age <= 0;
                        linked <= 1;
                        request <= 1;
                        owner <= client;
                        active <= control[4];
                        ax <= x;
                        ay <= y;
                        serial <= number;
                        if (!linked || number!=serial) begin
                            if (extended) extra_key<=control[3:0];
                            else keys<=control[3:0];
                        end
                    end
                end
            end
        end
    end
endmodule
