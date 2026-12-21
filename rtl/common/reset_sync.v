`timescale 1ns/1ps
module reset_sync(input clk,rst_n, output rst);
    reg [2:0] release_pipe = 3'b000;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) release_pipe <= 0;
        else release_pipe <= {release_pipe[1:0],1'b1};
    assign rst = !release_pipe[2];
endmodule
