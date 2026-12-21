`timescale 1ns/1ps
// 每次拉低一行，按下时对应列为低。连续两次扫描一致才接受状态变化。
module key_scan #(parameter integer ROW_CYCLES=36000)(
    input clk, rst,
    input [3:0] col_n,
    output [3:0] row_n,
    output reg [15:0] press
);
    reg [3:0] meta, columns;
    reg [1:0] row;
    reg [15:0] previous, held;
    wire sample;
    tick_gen #(.PERIOD(ROW_CYCLES)) scan(
        .clk(clk), .restart(rst), .tick(sample)
    );
    assign row_n = ~(4'b0001 << row);

    // 键号从 0 开始，第一行占 0 到 3，第二行占 4 到 7，以此类推。
    wire [3:0] offset = {row, 2'b00};
    integer col;
    always @(posedge clk) begin
        press <= 0;
        if (rst) begin
            row <= 0;
            meta <= 15;
            columns <= 15;
            previous <= 16'hffff;
            held <= 0;
        end else begin
            meta <= col_n;
            columns <= meta;
            if (sample) begin
                row <= row + 1'b1;
                for (col=0; col<4; col=col+1) begin
                    previous[offset+col] <= columns[col];
                    if (columns[col] == previous[offset+col]) begin
                        held[offset+col] <= !columns[col];
                        if (!columns[col] && !held[offset+col])
                            press[offset+col] <= 1;
                    end
                end
            end
        end
    end
endmodule
