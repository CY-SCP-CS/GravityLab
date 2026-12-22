`timescale 1ns/1ps
// 固定球的位置，通过实际窗口轮询检查提示换页以及两块字模的最终像素。
module tb_hud;
    reg clk=0, rst=1, poll=0, box=0, demo=0;
    reg [3:0] status=13;
    reg [1:0] level=0;
    reg [31:0] digits=0;
    reg [8:0] px=0;
    reg [7:0] py=0;
    wire refresh;
    wire [8:0] x0,x1;
    wire [7:0] y0,y1;
    wire [15:0] rgb;
    always #5 clk=~clk;
    lcd_window dut(.clk(clk),.rst(rst),.poll(poll),.mode(1'b0),.demo(demo),.maze(1'b1),
        .maze_digits(digits),.walls(64'd0),.dirty(1'b0),.x(9'd144),.y(8'd104),.px(px),.py(py),
        .ey(8'd81),.my(8'd81),.ly(8'd81),.status(status),.selection(level),.landed(3'd0),
        .scores(24'd0),.refresh(refresh),.left(x0),.right(x1),.top(y0),.bottom(y1),.rgb(rgb),
        .sandbox(box),.tile_changed(1'b0),.spawn(7'h24),.addr_lcd(),.tile_lcd(3'd0));
    integer checks=0;
    task scan;
        input full, header, footer;
        integer i;
        reg hit_top,hit_bottom,hit_full;
        begin
            hit_full=0; hit_top=0; hit_bottom=0;
            for(i=0;i<7;i=i+1) begin
                #1;
                if (refresh) begin
                    if (x0!==0 || x1!==319) begin $display("FAIL short HUD window"); $finish; end
                    case ({y0,y1})
                        {8'd0,8'd239}: hit_full=1;
                        {8'd0,8'd23}: hit_top=1;
                        {8'd216,8'd239}: hit_bottom=1;
                        default: begin $display("FAIL unexpected HUD window"); $finish; end
                    endcase
                end
                poll=1; @(negedge clk); poll=0;
            end
            if ({hit_full,hit_top,hit_bottom}!=={full,header,footer}) begin
                $display("FAIL refresh %b expected %b status=%d digits=%h",{hit_full,hit_top,hit_bottom},{full,header,footer},status,digits);
                $finish;
            end
            checks=checks+1;
        end
    endtask
    // 字模编号对应 tools/build_sandbox.py；独立于布局表，逐点比对整对提示和留白。
    reg glyph [0:40959];
    initial begin
        $readmemb("assets/sandbox_hud.mem",glyph,0,32767);
        $readmemb("assets/hud_extra.mem",glyph,32768,40959);
    end
    task pair;
        input bottom;
        input integer group,first,second;
        input rope;
        integer x,y,id;
        reg [15:0] expected;
        begin
            for(y=0;y<24;y=y+1) for(x=0;x<64;x=x+1) begin
                px=group*64+x; py=(bottom ? 216 : 0)+y;
                repeat(3) @(negedge clk);
                id=x<32 ? first : second;
                expected=16'h10e6;
                if (y>=4 && y<20 && glyph[id*512+(y-4)*32+(x%32)])
                    expected=rope ? 16'hfead : x<32 ? 16'h3f99 : 16'hffff;
                if (rgb!==expected) begin
                    $display("FAIL pair %d/%d at %d,%d expected=%h got=%h",first,second,px,py,expected,rgb);
                    $finish;
                end
            end
            checks=checks+1;
        end
    endtask
    initial begin
        repeat(3) @(negedge clk); rst=0;
        scan(1,0,0); pair(1,4,52,71,0); // K6 回溯
        digits=32'h00000123; scan(0,1,0); // 计时不应重绘底栏
        demo=1; scan(0,0,1); pair(1,0,78,79,0);
        level=3; scan(1,0,0); pair(1,4,55,1,0); // 第四关 K9 编辑
        status=6; scan(0,1,1); pair(1,2,21,22,0); pair(1,3,23,75,0); pair(1,4,55,76,0);
        status=0; scan(0,1,1); pair(1,2,51,63,0); pair(1,4,56,72,0);
        status=2; scan(0,1,1); pair(1,2,21,73,0); pair(1,3,53,63,0); pair(1,4,54,74,0);
        status=7; scan(0,1,1); pair(1,4,56,77,0);
        status=9; scan(0,1,1); pair(1,4,56,57,0);
        box=1; digits=32'h0000841c; scan(1,0,0); // 冰面、弹性 75%
        pair(0,1,6,10,0); pair(0,2,21,22,0); pair(0,3,23,30,0);
        pair(1,2,52,58,1); pair(1,3,15,15,0);
        digits[14]=1; scan(0,1,1); pair(0,1,21,67,0); pair(0,3,27,42,0); pair(1,3,56,61,0);
        digits[2:1]=3; scan(0,1,0); pair(0,3,27,43,0);
        digits[14]=0; scan(0,1,1);
        digits[31:30]=3; scan(1,0,0); pair(1,2,52,59,1); pair(1,3,54,60,1);
        digits[15]=0; scan(1,0,0); pair(0,4,54,65,1); pair(1,2,51,4,0);
        digits[12]=1; scan(0,1,1); pair(1,2,51,63,0); pair(1,3,53,64,0);
        digits[30]=0; scan(1,0,0); pair(0,4,52,66,1);
        digits[12]=0; scan(0,1,1); pair(1,3,21,67,0);
        digits[31]=0; scan(1,0,0); pair(0,4,23,31,0);
        scan(0,0,0);
        $display("PASS tb_hud checks=%0d",checks); $finish;
    end
endmodule
