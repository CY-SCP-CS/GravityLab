`timescale 1ns/1ps
// 直接用十进制计数，每位占四位二进制。三位碰撞次数和五位百分秒。
// 连续贴墙时，离开墙面至少 10 步后才记录下一次碰撞。
module maze_score(
    input clk, clear, tick, running, impact,
    output [31:0] digits,
    input restore, input [35:0] history, output reg [3:0] quiet
);
    reg [19:0] elapsed;
    reg [11:0] hits;

    assign digits={hits,elapsed};
    function [19:0] increment;
        input [19:0] value;
        integer i;
        reg carry;
        begin
            increment=value;
            carry=1;
            for (i=0;i<5;i=i+1) begin
                if (carry) begin
                    if (value[i*4+:4]==9) increment[i*4+:4]=0;
                    else begin
                        increment[i*4+:4]=value[i*4+:4]+1'b1;
                        carry=0;
                    end
                end
            end
        end
    endfunction
    wire [19:0] next_hits=increment({8'd0,hits});
    always @(posedge clk) begin
        if (clear) begin
            elapsed<=0;
            hits<=0;
            quiet<=0;
        end else if (restore) begin
            {hits,elapsed,quiet}<=history;
        end else begin
            if (tick && running && elapsed!=20'h99999) elapsed<=increment(elapsed);
            if (impact) begin
                if (quiet==0 && hits!=12'h999) hits<=next_hits[11:0];
                quiet<=10;
            end else if (tick && quiet!=0) quiet<=quiet-1'b1;
        end
    end
endmodule
