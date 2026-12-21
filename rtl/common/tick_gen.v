`timescale 1ns/1ps
// Clock enable, never a second clock. Restart the interval on a new trial.
module tick_gen #(parameter integer PERIOD=120000)(
    input clk, restart, output tick
);
    // 多保留一位以兼容 PERIOD=1。
    localparam W = $clog2(PERIOD+1);
    reg [W-1:0] count;
    assign tick = !restart && count == PERIOD-1;
    always @(posedge clk)
        if (restart || tick) count <= 0;
        else count <= count + 1'b1;
endmodule
