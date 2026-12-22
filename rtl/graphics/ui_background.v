`timescale 1ns/1ps
// 只读图块地图。每个单元 8x8，依次查图块号、行索引和行字典。
// 外部给出的每个像素维持 34 个时钟，本模块在前几拍内完成查表。
module ui_background(
    input clk, mode, demo, restart_label, maze,
    input [31:0] maze_digits,
    input [8:0] px,
    input [7:0] py,
    input [3:0] status,
    input [1:0] selection,
    input [8:0] coord_x,
    input [7:0] coord_y,
    input [2:0] landed,
    input [23:0] scores,
    output [15:0] color
);
    wire [5:0] col = px[8:3];
    wire [4:0] row = py[7:3];
    reg [11:0] address;
    reg [9:0] value;
    reg [1:0] place;
    reg show_digit, missing;
    reg [5:0] local_col;

    // 取三位十进制数中的某一位。最大值为 319。
    function [3:0] decimal_digit;
        input [9:0] number;
        input [1:0] position;
        reg [11:0] bcd;
        integer i,j;
        begin
            bcd = 0;
            for (i=9; i>=0; i=i-1) begin
                for (j=0; j<3; j=j+1)
                    if (bcd[j*4+:4]>=5) bcd[j*4+:4]=bcd[j*4+:4]+4'd3;
                bcd={bcd[10:0],number[i]};
            end
            case(position)
                0: decimal_digit=bcd[11:8];
                1: decimal_digit=bcd[7:4];
                default: decimal_digit=bcd[3:0];
            endcase
        end
    endfunction

    // 实时显示 X/Y，实验区显示各自的秒和百分之一秒。未完成用横线。
    always @* begin
        value = 0;
        place = 0;
        missing = 0;
        show_digit = 0;
        local_col = col;
        if (!mode && py>=188 && py<204) begin
            if (col>=4 && col<=6) begin
                value = {1'b0,coord_x};
                place = col[1:0];
                show_digit = 1;
            end else if (col>=14 && col<=16) begin
                value = {2'b0,coord_y};
                place = col[1:0] - 2'd2;
                show_digit = 1;
            end
        end else if (mode && py>=160 && py<176) begin
            if (col<13) begin
                value = {2'b0,scores[23:16]};
                missing = !landed[2];
            end else if (col<26) begin
                local_col = col - 6'd13;
                value = {2'b0,scores[15:8]};
                missing = !landed[1];
            end else begin
                local_col = col - 6'd26;
                value = {2'b0,scores[7:0]};
                missing = !landed[0];
            end
            case (local_col)
                3,4: begin place=0; show_digit=1; end
                6,7: begin place=1; show_digit=1; end
                8,9: begin place=2; show_digit=1; end
                default: show_digit=0;
            endcase
        end
    end

    // 顶栏复用现有 8×16 数字，分数已由迷宫模块转成十进制。
    reg [3:0] maze_digit;
    reg [11:0] caption;
    always @* begin
        case (col)
            7: maze_digit={2'd0,selection}+4'd1;
            17: maze_digit=maze_digits[19:16];
            18: maze_digit=maze_digits[15:12];
            19: maze_digit=maze_digits[11:8];
            21: maze_digit=maze_digits[7:4];
            22: maze_digit=maze_digits[3:0];
            34: maze_digit=maze_digits[31:28];
            35: maze_digit=maze_digits[27:24];
            36: maze_digit=maze_digits[23:20];
            default: maze_digit=15;
        endcase
        case (status)
            1: caption=3348;
            3,4: caption=3934;
            14: caption=4074;
            15: caption=4084;
            default: caption=4064;
        endcase
    end
    reg [3:0] digit;
    reg [2:0] line;
    reg half;
    always @* begin
        digit = decimal_digit(value,place);
        if (missing) digit = 10;
        line = py[2:0];
        half = local_col[0];
        if (local_col==3 || local_col==4) half = !local_col[0];

        address = row*12'd40 + {6'b0,col};
        if (mode) address = address + 12'd1200;
        if (maze) begin
            address=0;
            if (py<24) begin
                address=3824;
                if (py>=4 && py<20) begin
                    line=py[2:0]-3'd4;
                    address=12'd3824+{6'd0,col};
                    if (py>=12) address=address+12'd40;
                end
                if (py>=4 && py<20 && maze_digit!=15) begin
                    line=py[2:0]-3'd4;
                    address=12'd3520+{7'd0,maze_digit,(py>=12)};
                end else if (col>=1 && col<=5 && py>=4 && py<20) begin
                    line=py[2:0]-3'd4;
                    address=caption+{6'd0,col}-12'd1;
                    if (py>=12) address=address+12'd5;
                end
            end
        end else if (py<32 && px>=192 && status==12)
            address = 12'd3760 + {6'b0,py[4:3],!px[6],px[5:3]};
        else if (py<32 && px>=192)
            address = 12'd2400 + {2'b0,status,py[4:3],!px[6],px[5:3]};
        else if (mode && py>=184 && py<208 && px<160)
            address = 12'd3168 + selection*12'd60 + (row-5'd23)*12'd20 + {6'b0,col};
        else if (mode && py>=188 && py<204 && col>=22 && col<38) begin
            line=py[2:0]-3'd4;
            address=12'd3600+{5'b0,maze_digits[1:0],(py>=196),4'd0}+{6'b0,col}-12'd22;
        end else if (!mode && demo && py>=208)
            address = 12'd3360 + (row-5'd26)*12'd40 + {6'b0,col};
        else if (mode && restart_label && py>=208 && col<10)
            address = 12'd3944 + (row-5'd26)*12'd10 + {6'b0,col};
        else if (show_digit && mode)
            address = 12'd3552 + {6'b0,digit,py[3],half};
        else if (show_digit) begin
            line = py[2:0] - 3'd4;
            address = 12'd3520 + {7'b0,digit,(py>=196)};
        end
    end

    reg [9:0] tile_map [0:4095];
    reg [11:0] row_index [0:8191];
    // 字典拆为 2048 行和 512 行，每行 8 个像素；按列寻址，仅读出一个颜色。
    reg [3:0] row_dict [0:16383];
    reg [3:0] row_tail [0:4095];
    reg [15:0] palette [0:15];
    // 每个图块号精确占 10 位，避免十六进制文件中多出的两个填充位。
    initial $readmemb("assets/ui_map.mem", tile_map);
    initial $readmemh("assets/ui_row_index.hex", row_index);
    initial $readmemh("assets/ui_row_dict.hex", row_dict);
    initial $readmemh("assets/ui_row_tail.hex", row_tail);
    initial $readmemh("assets/palette.hex", palette);
    reg [9:0] tile;
    reg [11:0] row_id;
    reg [3:0] main_ink, tail_ink;
    reg use_tail;
    // 列号延迟两拍与行号对齐，第三个上升沿后像素有效。
    reg [2:0] line_q, offset_q, offset_qq;
    always @(posedge clk) begin
        tile <= tile_map[address];
        line_q <= line;
        offset_q <= px[2:0];
        row_id <= row_index[{tile,line_q}];
        main_ink <= row_dict[{row_id[10:0],offset_qq}];
        tail_ink <= row_tail[{row_id[8:0],offset_qq}];
        use_tail <= row_id[11];
        offset_qq <= offset_q;
    end
    wire [3:0] ink = use_tail ? tail_ink : main_ink;
    assign color = palette[ink];
endmodule

