`timescale 1ns/1ps
// 先按 1 表示亮灯构造状态，最后统一转换成板上的低电平有效信号。
module status_led(
    input mode, demo, timeout_flag, offline, calibrating, ready,
    input negative_x, negative_y,
    input [1:0] selection,
    input [2:0] landed,
    output [7:0] led_n
);
    reg [7:0] lights;
    always @* begin
        lights = 0;
        if (mode) begin
            lights[7] = 1;
            lights[6:4] = 3'b001 << selection;
            lights[2:0] = landed;
        end else begin
            lights[6] = demo;
            lights[5] = timeout_flag;
            lights[4] = offline;
            lights[3] = calibrating;
            lights[2] = ready;
            lights[1] = negative_y;
            lights[0] = negative_x;
        end
    end
    assign led_n = ~lights;
endmodule
