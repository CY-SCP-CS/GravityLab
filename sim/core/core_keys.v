`timescale 1ns/1ps
module core_keys #(parameter integer DEBOUNCE=120000)(
    input clk, input [3:0] key_n, output rst, output reg [2:0] press
);
    wire sample;
    reset_sync resetter(clk,key_n[3],rst);
    reg [2:0] meta,sync,prev,held;
    tick_gen #(.PERIOD(DEBOUNCE)) timer(clk,rst,sample);
    always @(posedge clk) begin
        press <= 0;
        if (rst) begin meta<=0; sync<=0; prev<=0; held<=0; end
        else begin
            meta <= ~key_n[2:0]; sync <= meta;
            if (sample) begin
                prev <= sync;
                held <= (sync & prev) | (held & (prev ^ sync));
                press <= sync & prev & ~held;
            end
        end
    end
endmodule
