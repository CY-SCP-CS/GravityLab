`timescale 1ns/1ps
// 状态编号与 tools/build_ui.py 中 states 的顺序一致。
// 短脉冲延长到 1.2 秒，保证屏幕能读到校准成功、复位和回中反馈。
module ui_status #(parameter [23:0] HOLD_CYCLES=14400000)(
    input clk, rst, mode, demo, calibrating, done, timeout_flag,
    input ready, fault, offline, center, started, finished,
    output reg [3:0] status
);
    localparam [3:0] ONLINE=0, CALIBRATING=1, SUCCESS=2, ERROR=3, TIMEOUT=4,
               DEMO=5, CENTER=6, RESET=7, WAITING=8, RUNNING=9, FINISHED=10, CONNECT=11;
    reg [23:0] remaining;
    reg [3:0] notice;
    always @(posedge clk) begin
        if (rst) begin
            notice <= RESET;
            remaining <= HOLD_CYCLES;
        end else if (mode || (calibrating && !done)) begin
            remaining <= 0;
        end else if (done) begin
            notice <= SUCCESS;
            remaining <= HOLD_CYCLES;
        end else if (center) begin
            notice <= CENTER;
            remaining <= HOLD_CYCLES;
        end else if (remaining != 0) remaining <= remaining - 1'b1;
    end

    always @* begin
        if (mode) begin
            if (finished) status = FINISHED;
            else if (started) status = RUNNING;
            else status = WAITING;
        end else if (calibrating) status = CALIBRATING;
        else if (timeout_flag && !demo) status = TIMEOUT;
        else if (!demo && (fault || (offline && ready))) status = ERROR;
        else if (remaining != 0) status = notice;
        else if (demo) status = DEMO;
        else if (!ready) status = CONNECT;
        else status = ONLINE;
    end
endmodule

