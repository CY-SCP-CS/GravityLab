`timescale 1ns/1ps
// 320×192 的地图直接使用物理坐标。蓝色起点、红色交叉陷阱、绿色方格旗。
module maze_paint(
    input [1:0] level, input [8:0] px, input [7:0] py,
    output reg [15:0] color,input [63:0] walls,
    input sandbox,input [6:0] spawn,output [6:0] addr_lcd,input [2:0] tile_lcd
);
    wire [7:0] y=py-8'd24;
    wire [4:0] u=px[4:0], v=y[4:0];
    assign addr_lcd={y[7:5],px[8:5]};
    wire [1:0] kind;
    field_tile field(level,px[8:5],{1'b0,y[7:5]},walls,kind);
    wire pad=u>=6 && u<26 && v>=6 && v<26;
    wire [5:0] diagonal={1'b0,u}+{1'b0,v};
    wire [5:0] other={1'b0,u}+{1'b0,~v};
    always @* begin
        color=16'h0884;
        if (u[3:0]==0 && v[3:0]==0) color=16'h2a2b;
        case (kind)
            1: begin
                color=16'h1a0a;
                if (v<2 || u<2) color=16'h432f;
                if (v>=29 || u>=30) color=16'h1127;
                if (u==0 || v==0) color=16'h08c5;
                if (u==5 && v==5) color=16'h53d2;
            end
            2: if (pad) begin
                color=16'h5806;
                if ((diagonal>=29 && diagonal<=33) || (other>=29 && other<=33))
                    color=16'hfaec;
            end
            3: begin
                color=16'h0226;
                if (pad) begin
                    color=16'h04ae;
                    if (u[2]^v[2]) color=16'h57f2;
                end
            end
            default: if (px<32 && y<32) begin
                color=16'h0969;
                if (u==3 || u==28 || v==3 || v==28) color=16'h55ff;
                if (u<3 || u>28 || v<3 || v>28) color=16'h0884;
            end
        endcase
        if (sandbox) begin
            // 材质色块、网格、起点金边；不绘制迷宫的旗帜和陷阱。
            case(tile_lcd)
                1: color=16'h52eb;
                2: color=16'h05bc;
                3: color=16'h9224;
                4: color=16'h930f;
                5: color=16'h0347;
                default: color=16'h0884;
            endcase
            // 两条对角线在上端/右端相交，箭头方向与速度冲量一致。
            if (tile_lcd==4 && pad && (diagonal[5:1]==12 || other[5:1]==19) && v<17) color=16'hffff;
            if (tile_lcd==5 && pad && (diagonal[5:1]==19 || other[5:1]==19) && u>=16) color=16'hffff;
            if (u==0 || v==0) color=16'h1967;
            if (addr_lcd==spawn && (u==3 || v==3 || u==28 || v==28) &&
                u>=3 && v>=3 && u<=28 && v<=28) color=16'hfe40;
        end
    end
endmodule
