`timescale 1ns/1ps
// 12 MHz / 104 ≈ 115200 波特，8 数据位，无校验，1 停止位。
// tx_ready 与 tx_valid 同时为高时，取走一个字节。
module wifi_uart #(parameter [7:0] DIV=8'd104)(
    input clk, rst, rx, tx_valid,
    input [7:0] tx_data,
    output reg tx,
    output tx_ready,
    output reg rx_valid,
    output reg [7:0] rx_data
);
    reg [7:0] tx_timer, rx_timer, incoming;
    reg [3:0] tx_left, rx_bit;
    reg [8:0] outgoing;
    assign tx_ready = tx_left == 0;
    always @(posedge clk) begin
        if (rst) begin
            tx <= 1;
            tx_left <= 0;
            tx_timer <= 0;
            outgoing <= 0;
        end else if (tx_ready) begin
            if (tx_valid) begin
                tx <= 0;
                outgoing <= {1'b1, tx_data};
                tx_left <= 10;
                tx_timer <= DIV-1'b1;
            end
        end else if (tx_timer != 0) tx_timer <= tx_timer - 1'b1;
        else begin
            tx <= outgoing[0];
            outgoing <= {1'b1, outgoing[8:1]};
            tx_left <= tx_left - 1'b1;
            tx_timer <= DIV-1'b1;
        end
    end

    // 双触发器同步，起始位中点再次确认，停止位异常时丢弃本字节。
    reg first, sample;
    always @(posedge clk) begin
        rx_valid <= 0;
        if (rst) begin
            first <= 1;
            sample <= 1;
            rx_bit <= 0;
            rx_timer <= 0;
            incoming <= 0;
            rx_data <= 0;
        end else begin
            first <= rx;
            sample <= first;
            if (rx_bit == 0) begin
                if (!sample) begin
                    rx_timer <= DIV/8'd2-1'b1;
                    rx_bit <= 1;
                end
            end else if (rx_timer != 0) rx_timer <= rx_timer - 1'b1;
            else begin
                rx_timer <= DIV-1'b1;
                rx_bit <= rx_bit + 1'b1;
                case (rx_bit)
                    1: if (sample) rx_bit <= 0;
                    10: begin
                        rx_data <= incoming;
                        rx_valid <= sample;
                        rx_bit <= 0;
                    end
                    default: incoming <= {sample,incoming[7:1]};
                endcase
            end
        end
    end
endmodule

