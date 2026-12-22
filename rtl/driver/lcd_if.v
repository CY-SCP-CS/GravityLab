`timescale 1ns/1ps
// ST7789 控制器。屏幕空闲时锁存一份画面，窗口传输期间保持内容不变。
module lcd_if #(
    parameter integer RESET_CYCLES=240000, WAIT_CYCLES=1440000,
    parameter [7:0] MADCTL=8'h60,
    parameter [15:0] X_OFFSET=0, Y_OFFSET=0,
    parameter INVERT=1
)(
    input clk, rst, mode,
    input [8:0] x,
    input [7:0] y, ey, my, ly,
    input demo,
    input [3:0] status,
    input [1:0] selection,
    input [2:0] landed,
    input [23:0] scores,
    output reg rst_n, cs_n,
    output sck, mosi,
    output reg dc,
    input maze, input [31:0] maze_digits,input [63:0] walls,input dirty,
    input sandbox,tile_changed,input [6:0] spawn,output [6:0] addr_lcd,input [2:0] tile_lcd
);
    localparam RESET=0, RECOVER=1, INIT=2, WAKE=3, IDLE=4,
               HEADER=5, PIXEL_HIGH=6, PIXEL_LOW=7;
    reg [2:0] state;
    reg [23:0] wait_count;
    reg [3:0] index;

    // 只在空闲时检查新窗口。完成窗口头后，像素数据已稳定。
    reg [8:0] x0, x1, px;
    reg [7:0] y0, y1, py;
    wire [15:0] rgb;
    wire [8:0] left, right;
    wire [7:0] top, bottom;
    wire busy, refresh;
    lcd_window window(.walls(walls),.dirty(dirty),
        .sandbox(sandbox),.tile_changed(tile_changed),.spawn(spawn),.addr_lcd(addr_lcd),.tile_lcd(tile_lcd),
        .maze(maze),.maze_digits(maze_digits),
        .clk(clk), .rst(rst), .poll(!busy && state==IDLE),
        .mode(mode), .demo(demo), .x(x), .y(y), .ey(ey), .my(my), .ly(ly),
        .status(status), .selection(selection), .landed(landed), .scores(scores),
        .px(px), .py(py), .rgb(rgb), .refresh(refresh),
        .left(left), .right(right), .top(top), .bottom(bottom)
    );

    // 命令表。第 8 位为 DC，0 表示命令，1 表示参数或像素。
    wire [15:0] xa=X_OFFSET+x0, xb=X_OFFSET+x1;
    wire [15:0] ya=Y_OFFSET+y0, yb=Y_OFFSET+y1;
    reg [8:0] tx;
    always @* begin
        tx = 0;
        case (state)
            INIT: case (index)
                0: tx = 9'h011; // 退出睡眠
                1: tx = 9'h03a;
                2: tx = 9'h155; // RGB565
                3: tx = 9'h036;
                4: tx = {1'b1, MADCTL};
                5: begin
                    if (INVERT) tx = 9'h021;
                    else tx = 9'h020;
                end
                6: tx = 9'h029; // 打开显示
                default: tx = 0;
            endcase
            HEADER: case (index)
                0: tx = 9'h02a; // 列范围
                1: tx = {1'b1, xa[15:8]};
                2: tx = {1'b1, xa[7:0]};
                3: tx = {1'b1, xb[15:8]};
                4: tx = {1'b1, xb[7:0]};
                5: tx = 9'h02b; // 行范围
                6: tx = {1'b1, ya[15:8]};
                7: tx = {1'b1, ya[7:0]};
                8: tx = {1'b1, yb[15:8]};
                9: tx = {1'b1, yb[7:0]};
                10: tx = 9'h02c; // 开始写入像素
                default: tx = 0;
            endcase
            PIXEL_HIGH: tx = {1'b1, rgb[15:8]};
            PIXEL_LOW:  tx = {1'b1, rgb[7:0]};
            default: tx = 0;
        endcase
    end

    wire send = state==INIT || state==HEADER || state==PIXEL_HIGH || state==PIXEL_LOW;
    spi_byte transmitter(
        .clk(clk), .rst(rst), .start(send), .data(tx[7:0]),
        .busy(busy), .sck(sck), .mosi(mosi)
    );

    // SPI 接收当前字节时推进状态。发送过程中保持片选、DC 和计数不变。
    always @(posedge clk) begin
        if (rst) begin
            state <= RESET;
            rst_n <= 0;
            cs_n <= 1;
            dc <= 0;
            wait_count <= 0;
            index <= 0;
            x0 <= 0;
            x1 <= 0;
            y0 <= 0;
            y1 <= 0;
            px <= 0;
            py <= 0;
        end else if (!busy) begin
            cs_n <= !send;
            if (send) dc <= tx[8];
            case (state)
                RESET: begin
                    if (wait_count == RESET_CYCLES-1) begin
                        rst_n <= 1;
                        wait_count <= 0;
                        state <= RECOVER;
                    end else wait_count <= wait_count + 1'b1;
                end
                RECOVER, WAKE: begin
                    if (wait_count == WAIT_CYCLES-1) begin
                        wait_count <= 0;
                        state <= INIT;
                    end else wait_count <= wait_count + 1'b1;
                end
                INIT: begin
                    index <= index + 1'b1;
                    if (index==0) state <= WAKE;
                    if (index==6) state <= IDLE;
                end
                IDLE: if (refresh) begin
                    state <= HEADER;
                    index <= 0;
                    x0 <= left;
                    x1 <= right;
                    y0 <= top;
                    y1 <= bottom;
                    px <= left;
                    py <= top;
                end
                HEADER: begin
                    if (index==10) state <= PIXEL_HIGH;
                    else index <= index + 1'b1;
                end
                PIXEL_HIGH: state <= PIXEL_LOW;
                PIXEL_LOW: begin
                    if (px != x1) begin
                        px <= px + 1'b1;
                        state <= PIXEL_HIGH;
                    end else if (py != y1) begin
                        px <= x0;
                        py <= py + 1'b1;
                        state <= PIXEL_HIGH;
                    end else state <= IDLE;
                end
                default: state <= RESET;
            endcase
        end
    end
endmodule
