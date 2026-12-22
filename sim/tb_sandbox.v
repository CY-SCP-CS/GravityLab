`timescale 1ns/1ps
// 走真实矩阵扫描、控制面板和顶层接线。仅缩短按键和物理节拍，不强制内部状态。
module tb_sandbox;
    reg clk=0,rst_n=0;
    always #5 clk=~clk;
    reg [3:0] sw=8;
    reg [1:0] key_row=0;
    reg [3:0] keys=0;
    tri1 [3:0] rows;
    tri1 scl,sda;
    wire [3:0] columns={4{rows[key_row]}} | ~keys;
    Course_work_26 #(.STEP_CYCLES(1024),.ROW_CYCLES(10)) dut(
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
            @(posedge dut.lab.scene_tick); repeat(8) @(negedge clk);
        end
    endtask
    always @(negedge clk) if (dut.sandbox) begin
        if (dut.mem_write || dut.mem_req || dut.won || dut.trapped || dut.maze || dut.mode) begin
            $display("FAIL sandbox leaked into game or EEPROM"); $finish;
        end
        if (dut.x<8 || dut.x>311 || dut.y<32 || dut.y>207) begin
            $display("FAIL escaped field"); $finish;
        end
    end
    integer i;
    reg [31:0] elapsed;
    initial begin
        repeat(5) @(negedge clk); rst_n=1; repeat(160) @(negedge clk);
        push(9); check(dut.sandbox && dut.editing && dut.hold,"K9 enter");
        push(7); push(16);
        check(dut.extras.world.cells_a[1]==1 && dut.extras.world.cells_b[1]==1 &&
              dut.extras.world.cells_lcd[1]==1 && dut.walls==0,"wall copies, K16 isolated");
        push(10); repeat(5) push(4); push(7);
        check(dut.spawn==0 && dut.x==16 && dut.y==40,"move spawn");
        push(4); push(4); push(7);
        check(dut.extras.world.cells_a[0]==0,"wall cannot cover spawn");
        repeat(4) push(15); push(11);
        check(dut.cfg[1:0]==1 && dut.pointer_x==16 && dut.gain==1 && dut.friction==1,"initial vx and parameter isolation");
        push(9); push(4); push(2);
        check(!dut.editing && dut.gravity==1 && dut.vx==256,"launch in zero gravity");
        repeat(7) advance;
        check(dut.x==23 && dut.vx==256 && dut.maze_digits==7,"advance to wall");
        advance;
        check(dut.x==23 && dut.vx==-128 && dut.maze_digits[31:20]==1,"synchronous wall half bounce");
        push(5); elapsed=dut.maze_digits;
        repeat(3) advance;
        check(dut.playback==1 && elapsed==dut.maze_digits && dut.vx==-128,"pause");
        push(7); check(dut.x==22 && dut.playback==1 && dut.maze_digits==elapsed+1,"paused single step");
        push(5); push(4); sw=9; push(2); advance;
        check(dut.vy==8 && dut.vx==256,"moon ignores tilted board");
        push(4); push(2); advance; check(dut.vy==18,"mars");
        push(4); push(2); advance; check(dut.vy==48,"earth");
        push(4); push(2); advance; check(dut.vx==288 && dut.vy==0,"tilt");
        push(4); sw=8;
        // 回编辑，在起点依次放材质；各次开始都从同一个初态发射。
        push(9); push(4); push(7); push(12); push(15); push(15); push(11);
        push(9); push(2); advance;
        check(dut.cfg[5:4]==1 && dut.vx==256,"ice overrides friction");
        push(9); push(4); push(7); push(9); push(2); advance;
        check(dut.vx==228,"mud increases friction");
        push(9); push(4); push(7); push(9); push(2); advance;
        check(dut.vy==-768,"launch pad");
        advance; check(dut.vy==-764,"pad triggers on entry only");
        push(9); push(4); push(7); push(9); push(2); advance;
        check(dut.vx==768,"boost");
        push(9); push(4); push(4); push(7); push(9); push(2); advance;
        check(dut.vx==252 && dut.extras.world.cells_lcd[0]==0,"erase and normal friction");
        push(15); push(11); push(15); push(11); push(2); advance;
        check(dut.vx==248,"air drag toward zero");
        push(15); push(11); push(2);
        repeat(4096) @(negedge clk); check(dut.maze_digits[19:0]==8,"double time");
        push(11); push(2); repeat(4096) @(negedge clk);
        check(dut.maze_digits[19:0]==1,"quarter time");
        push(11); push(2); repeat(4096) @(negedge clk);
        check(dut.maze_digits[19:0]==2,"half time");
        push(3); check(!dut.sandbox && !dut.mode && !dut.maze && dut.x==160 && dut.y==120,"K3 back to live");
        push(9); check(dut.editing && dut.spawn==0 && dut.extras.world.cells_a[1]==1,"scene retained");
        push(3); push(3); push(9); check(dut.mode && !dut.sandbox,"K3 drop; K9 ignored");
        push(3); push(9); check(dut.maze && !dut.sandbox && !dut.editing,"K3 maze");
        push(3); check(!dut.maze && !dut.mode && !dut.sandbox,"K3 live");
        rst_n=0; repeat(5) @(negedge clk); rst_n=1; repeat(160) @(negedge clk);
        for(i=0;i<128;i=i+1) check(dut.extras.world.cells_lcd[i]==0,"volatile map reset");
        $display("PASS tb_sandbox %0d checks",checks); $finish;
    end
    initial begin #10000000; $display("FAIL timeout"); $finish; end
endmodule
