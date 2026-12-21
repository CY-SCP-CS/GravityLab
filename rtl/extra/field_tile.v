`timescale 1ns/1ps
// 第四关为可编辑墙图。起点与终点始终保留。
module field_tile(
    input [1:0] level, input [3:0] col,row, input [63:0] walls,
    output reg [1:0] kind
);
    wire [1:0] preset;
    wire [5:0] cell_index=row*6'd10+{2'd0,col};
    maze_tile original(level,col,row,preset);
    always @* begin
        kind=preset;
        if (level==3) begin
            kind=0;
            if (walls[cell_index]) kind=1;
            if (col==0 && row==0) kind=0;
            if (col==9 && row==5) kind=3;
            if (col>=10 || row>=6) kind=1;
        end
    end
endmodule
