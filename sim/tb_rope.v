`timescale 1ns/1ps
// 走真实矩阵扫描、控制面板和顶层接线。仅缩短按键和物理节拍，不强制内部状态。
module tb_rope;
    reg clk=0,rst_n=0;
    always #5 clk=~clk;
    reg [3:0] sw=8;
    reg [1:0] key_row=0;
    reg [3:0] keys=0;
    tri1 [3:0] rows;
    tri1 scl,sda;
    wire [3:0] columns={4{rows[key_row]}} | ~keys;
    Course_work_26 #(.STEP_CYCLES(512),.ROW_CYCLES(10)) dut(
        .clk(clk),.rst_n(rst_n),.sw(sw),.col_n(columns),.row_n(rows),.scl(scl),.sda(sda),
        .led_n(),.lcd_blk(),.lcd_rst_n(),.lcd_cs_n(),.lcd_sck(),.lcd_mosi(),.lcd_dc(),
        .seg_sck(),.seg_din(),.seg_rck(),.wifi_tx(),.beep(),.dac_sync_n(),.dac_sclk(),.dac_sdi(),
        .wifi_rx(1'b1),.enc_a(1'b1),.enc_b(1'b1),.enc_n(1'b1));
    integer checks=0;
    task check;
        input ok;
        input [639:0] what;
        begin
            if (ok!==1'b1) begin
                $display("FAIL %0s x=%d y=%d v=(%d,%d) cfg=%h hud=%h t=%t",what,dut.x,dut.y,dut.vx,dut.vy,dut.cfg,dut.hud,$time);
                $finish;
            end
            checks=checks+1;
        end
    endtask
    task push;
        input integer k;
        begin
            @(negedge clk); key_row=(k-1)/4; keys=1<<((k-1)%4);
            repeat(110) @(negedge clk); keys=0; repeat(110) @(negedge clk);
        end
    endtask
    task advance;
        begin
            @(posedge dut.lab.scene_tick); repeat(32) @(negedge clk);
        end
    endtask
    // 同一份顶层显示数据，用独立 poll 检查 LCD 快照、刷新范围和实际 RGB565。
    reg poll=0;
    reg [8:0] px=0;
    reg [7:0] py=0;
    wire [15:0] rgb;
    wire [8:0] left,right;
    wire [7:0] top,bottom;
    lcd_window display(.clk(clk),.rst(dut.rst),.poll(poll),.mode(dut.mode),.demo(dut.demo),
        .maze(dut.scene_active),.maze_digits(dut.lcd_digits),.walls(dut.walls),.dirty(dut.dirty),
        .x(dut.view_x),.y(dut.view_y),.px(px),.py(py),.ey(8'd0),.my(8'd0),.ly(8'd0),
        .status(dut.status),.selection(dut.selection),.landed(dut.landed),.scores(dut.scores),
        .left(left),.right(right),.top(top),.bottom(bottom),.rgb(rgb),.refresh(),
        .sandbox(dut.sandbox),.tile_changed(dut.tile_changed),.spawn(dut.spawn),.addr_lcd(),.tile_lcd(3'd0));
    task refresh_all;
        begin
            check(display.full,"full redraw on rope change");
            poll=1; @(negedge clk); poll=0; repeat(3) @(negedge clk);
        end
    endtask
    always @(negedge clk) if (dut.sandbox && (dut.mem_write || dut.mem_req)) begin
        $display("FAIL rope touched EEPROM"); $finish;
    end
    wire [16:0] x=dut.lab.challenge.x,y=dut.lab.challenge.y;
    wire signed [11:0] vx=dut.lab.challenge.vx,vy=dut.lab.challenge.vy;
    wire [33:0] len2=dut.lab.challenge.tether.length2;
    wire [57:0] state={x,y,vx,vy};
    reg [57:0] saved;
    integer i,dx,dy,err,maxerr=0,crossings=0;
    integer ox,oy,ux,uy;
    reg on_right=1;
    initial begin
        repeat(5) @(negedge clk); rst_n=1; repeat(160) @(negedge clk);
        push(9); push(11); push(11); push(6);
        check(dut.rope_enabled && dut.anchor==3 && dut.spawn==7'h24,"K6 anchor independent of spawn");
        px=112; py=40; refresh_all; check(rgb==16'hfc60,"orange pin visible through cursor");
        px=128; py=72; repeat(3) @(negedge clk); check(rgb==16'hffe0,"preview to spawn, not cursor");
        push(8); check(!dut.rope_enabled,"K8 delete in editor");
        refresh_all; check(rgb!=16'hffe0,"clear preview");
        push(6); push(9); push(4); push(4); push(2);
        check(!dut.editing && dut.gravity==2 && dut.attached && len2==335544320,"moon, L^2=(32^2+64^2)*256^2");
        refresh_all; check(rgb==16'hffe0,"running rope");
        for(i=0;i<620;i=i+1) begin
            advance;
            dx=x-112*256; dy=y-16*256;
            err=dx*dx+dy*dy-335544320;
            if (err<0) err=-err;
            if (err>maxerr) maxerr=err;
            check(err<150000 && dy>0 && dut.attached,"radius drift below 0.02 px");
            if (on_right!=(dx>=0)) begin
                crossings=crossings+1; on_right=dx>=0;
            end
        end
        $display("rope: 620 steps, center crossings=%0d, max squared error=%0d Q16",crossings,maxerr);
        check(crossings>=4 && dut.maze_digits==32'h620,"repeated swing, no impact");
        check(display.refresh && left<=112 && right>=152 && top<=40 && bottom>=112,"dirty window includes old segment");
        push(5); saved=state; repeat(2) advance;
        check(dut.playback==1 && state==saved,"pause");
        push(7); check(dut.maze_digits==32'h621 && state!=saved && dut.playback==1,"single constrained step");
        saved=state; ox=x; oy=y; ux=vx; uy=vy;
        push(8); check(!dut.attached && dut.rope_enabled && state==saved && ux!=0,"cut preserves moving state");
        refresh_all; check(rgb!=16'hffe0,"cut clears old segment");
        px=112; py=40; repeat(3) @(negedge clk); check(rgb==16'hfc60,"cut retains anchor");
        push(7); check(x==ox+ux && y==oy+uy+8 && vx==ux && vy==uy+8,"ballistic after cut");
        repeat(14) push(7); saved=state;
        dx=x-112*256; dy=y-16*256;
        push(6); check(dut.attached && state==saved && len2==dx*dx+dy*dy && len2!=335544320,"retie at new radius");
        push(8); push(2);
        check(dut.attached && x==144*256 && y==80*256 && vx==0 && vy==0 && len2==335544320,"restart restores original length");
        push(9); push(11); push(6); push(9); push(2);
        repeat(100) advance;
        check(dut.attached && x==144*256 && y>=80*256 && y<=80*256+1 && vy==0,"vertical static equilibrium");
        push(3); check(!dut.sandbox && !dut.attached,"leave sandbox");
        push(9); check(dut.rope_enabled && dut.attached,"editor retains pin");
        repeat(5) push(4); push(7);
        check(!dut.rope_enabled && dut.spawn==4,"moving spawn onto anchor removes it");
        push(6); check(!dut.rope_enabled,"no zero-length rope");
        // 锚点在起点正下方：靠近锚点时绳松，不应把球向上推。
        repeat(10) push(11); push(6); push(9); push(2);
        repeat(45) advance;
        check(dut.attached && y==16*256+8*45*46/2 && vy==360,"slack rope exerts no force");
        push(5); push(8); push(6); check(!dut.attached,"reject retie inside 8 px");
        repeat(8) push(7); push(6); check(dut.attached,"retie outside 8 px");
        // 同格放墙不删除锚点，碰撞仍由逐轴检测负责。
        push(9); push(4); push(4); push(7); push(9); push(2);
        repeat(24) advance;
        check(dut.attached && dut.maze_digits[31:20]==1 && y<24*256 && vy<0,"wall bounce while tied");
        // 从左上角到右下角，长度平方超过 32 位，两个径向分量均为负。
        push(9); repeat(14) push(10); repeat(5) push(4); push(7); push(10); push(6);
        px=160; py=120; refresh_all;
        check(dut.anchor==7'h59 && dut.spawn==0 && rgb==16'hffe0,"long reverse diagonal preview");
        push(9); push(2);
        check(dut.attached && len2==34'd7113539584,"full field length does not wrap");
        push(3); push(3); push(3); check(dut.maze && !dut.attached,"maze isolated");
        $display("PASS tb_rope %0d checks",checks); $finish;
    end
    initial begin #10000000; $display("FAIL timeout"); $finish; end
endmodule
