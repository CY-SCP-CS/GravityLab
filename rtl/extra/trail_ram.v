`timescale 1ns/1ps
// 每四个运动步记一帧。256 帧覆盖 10.24 秒，读写都在 12 MHz 域。
// 读指针距最新帧的偏移为 back。继续游戏时丢弃选中帧之后的分支。
module trail_ram(
    input clk, clear, tick, won, hold,
    input pause_key, seek_key, resume_key, play_key, left, right,
    input [99:0] snapshot,
    output [99:0] history,
    output reg restore, assisted,
    output reg [1:0] state,
    output [7:0] offset
);
    localparam [1:0] RUN=0, PAUSE=1, SEEK=2, PLAY=3;
    reg [99:0] frames [0:255];
    reg [99:0] saved;
    reg [7:0] newest,back,span;
    reg [1:0] divider;
    reg valid, pending;
    wire sample=tick && divider==0;
    wire capture=state==RUN && !hold && !restore && !pending && !won && !clear &&
                 (sample || pause_key || seek_key || play_key);
    wire [7:0] next_addr=newest+1'b1;
    assign offset=back;
    always @(posedge clk) begin
        if (capture) frames[next_addr]<=snapshot;
        saved<=frames[newest-back];
    end
    assign history=saved;
    always @(posedge clk) begin
        pending<=0;
        restore<=pending;
        if (clear) begin
            newest<=0;
            back<=0;
            span<=0;
            divider<=0;
            valid<=0;
            state<=RUN;
            restore<=0;
            assisted<=0;
        end else if (!hold) begin
            if (tick) divider<=divider+1'b1;
            if (capture) begin
                newest<=next_addr;
                valid<=1;
                if (valid && span!=255) span<=span+1'b1;
            end
            if (state==RUN) begin
                if (pause_key) state<=PAUSE;
                if (seek_key || play_key) begin
                    back<=0;
                    state<=SEEK;
                    if (play_key && valid) begin
                        state<=PLAY;
                        // 本拍也会保存当前位置，未写满时最老记录的偏移随之增加。
                        back<=span;
                        if (capture && span!=255) back<=span+1'b1;
                        pending<=1;
                        assisted<=1;
                    end
                end
            end else if (!pending && !restore) begin
                if (resume_key || pause_key) begin
                    state<=RUN;
                    newest<=newest-back;
                    span<=span-back;
                    back<=0;
                end else if (play_key && valid) begin
                    state<=PLAY;
                    back<=span;
                    pending<=1;
                    assisted<=1;
                end else if (seek_key) state<=SEEK;
                else if (state==PLAY && sample) begin
                    if (back==0) state<=PAUSE;
                    else begin
                        back<=back-1'b1;
                        pending<=1;
                    end
                end else if (state==SEEK) begin
                    if (left && back<span) begin
                        back<=back+1'b1;
                        pending<=1;
                        assisted<=1;
                    end else if (right && back!=0) begin
                        back<=back-1'b1;
                        pending<=1;
                    end
                end
            end
        end
    end
endmodule
