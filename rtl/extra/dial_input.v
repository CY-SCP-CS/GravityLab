`timescale 1ns/1ps
// 两级同步后每约 0.34ms 检查一次，连续三次稳定才接受。
// 仅在 A 相下降沿判断方向，按下开关只产生一个脉冲。
module dial_input(
    input clk,rst,sample,a,b,button_n,
    output reg left,right,click
);
    reg [2:0] meta,sync,prev,older,stable;
    always @(posedge clk) begin
        left<=0;
        right<=0;
        click<=0;
        if (rst) begin
            meta<=7;
            sync<=7;
            prev<=7;
            older<=7;
            stable<=7;
        end else begin
            meta<={button_n,b,a};
            sync<=meta;
            if (sample) begin
                prev<=sync;
                older<=prev;
                if (sync==prev && prev==older) begin
                    stable<=sync;
                    click<=stable[2] && !sync[2];
                    if (stable[0] && !sync[0]) begin
                        right<=sync[1];
                        left<=!sync[1];
                    end
                end
            end
        end
    end
endmodule
