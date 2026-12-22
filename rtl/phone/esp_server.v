`timescale 1ns/1ps
// ESP8266 AT 控制。启动 TCP 服务后，收到一次请求只回复一帧。
// 背景运行，任何等待和重试都不会阻塞物理模块或 LCD。
module esp_server #(
    parameter [25:0] BOOT=26'd24000000, TIMEOUT=26'd36000000
)(
    input clk, rst, ok, error, prompt, reboot, request, tx_ready,
    input [2:0] owner,
    input [167:0] snapshot,
    output reg tx_valid,
    output reg [7:0] tx_data,
    output online
);
    localparam BOOT_WAIT=0, COMMAND=1, ACK=2, LISTEN=3,
               PROMPT=4, PACKET=5, SENT=6, FETCH=7;
    reg [2:0] state;
    reg [25:0] timer;
    reg [3:0] command;
    reg [5:0] position;
    reg [2:0] client;
    reg [167:0] packet;
    reg [7:0] sum;
    reg pending;
    wire [7:0] ascii;
    assign online = command==10;
    esp_commands rom(clk,command,client,position,ascii);

    always @* begin
        tx_valid = 0;
        tx_data = ascii;
        if (state==COMMAND && ascii!=0) tx_valid = 1;
        if (state==PACKET) begin
            tx_valid = 1;
            tx_data = packet[7:0];
            if (position==0) tx_data = sum;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            timer <= BOOT;
            command <= 0;
            state <= BOOT_WAIT;
            position <= 55;
            pending <= 0;
            sum <= 0;
            packet <= 0;
            client <= 0;
        end else begin
            if (timer!=0) timer <= timer-1'b1;
            if (request && online) pending <= 1;
            case (state)
                BOOT_WAIT: if (timer==0) begin
                    position <= 55;
                    state <= FETCH;
                end
                // ROM 同步读：地址更新后一拍再检查当前字节。
                FETCH: state <= COMMAND;
                COMMAND: if (ascii==0 || tx_ready) begin
                    if (position!=0) begin
                        position <= position-1'b1;
                        state <= FETCH;
                    end
                    else if (command==0) begin
                        command <= 1;
                        timer <= BOOT;
                        state <= BOOT_WAIT;
                    end else begin
                        timer <= TIMEOUT;
                        if (command==10) state <= PROMPT;
                        else state <= ACK;
                    end
                end
                ACK: begin
                    if (ok || (error && (command==2 || command==3 || command==5))) begin
                        position <= 55;
                        state <= FETCH;
                        command <= command+1'b1;
                        if (ok && command==3) command <= 5;
                        if (ok && command==5) command <= 7;
                        if (command==9) state <= LISTEN;
                    end else if (error || timer==0) begin
                        command <= 0;
                        state <= BOOT_WAIT;
                        timer <= BOOT;
                    end
                end
                LISTEN: if (pending) begin
                    pending <= 0;
                    client <= owner;
                    position <= 55;
                    state <= FETCH;
                end
                PROMPT: begin
                    if (prompt) begin
                        packet <= snapshot;
                        position <= 21;
                        sum <= 0;
                        state <= PACKET;
                    end else if (error || timer==0) state <= LISTEN;
                end
                PACKET: if (tx_ready) begin
                    if (position==0) begin
                        state <= SENT;
                        timer <= TIMEOUT;
                    end else begin
                        position <= position-1'b1;
                        packet <= {8'd0,packet[167:8]};
                        sum <= sum + packet[7:0];
                    end
                end
                SENT: if (ok || error || timer==0) state <= LISTEN;
                default: state <= BOOT_WAIT;
            endcase
            if (reboot && online) begin
                pending <= 0;
                command <= 1;
                state <= BOOT_WAIT;
                timer <= BOOT;
            end
        end
    end
endmodule

