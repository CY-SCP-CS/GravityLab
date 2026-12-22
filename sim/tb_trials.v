`timescale 1ns/1ps
// 走真实矩阵扫描、控制面板和顶层接线。仅缩短按键和物理节拍，不强制内部状态。
module tb_trials;
    reg clk=0,rst_n=0;
    always #5 clk=~clk;
    reg [3:0] sw=8;
    reg [1:0] key_row=0;
    reg [3:0] keys=0;
    tri1 [3:0] rows;
    tri1 scl,sda;
    wire [3:0] columns={4{rows[key_row]}} | ~keys;
    Course_work_26 #(.STEP_CYCLES(256),.ROW_CYCLES(10)) dut(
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
    // 用连续物理公式独立核对各列的归一化进度，允许一格定点量化误差。
    task compare;
        input integer elapsed, gravity, actual;
        real g, distance;
        integer expected;
        begin
            g=gravity/65536.0;
            case (dut.trial_kind)
                0: distance=elapsed*elapsed*g/2.0;
                1: distance=112.0*elapsed/160.0;
                2: distance=elapsed*elapsed*g/$sqrt(2.0);
                3: distance=112.0*elapsed*$sqrt(g/6.0)/(2.0*3.14159265);
            endcase
            expected=distance>=112.0 ? 192 : 80+$rtoi(distance);
            check(actual>=expected-1 && actual<=expected+1,"trajectory differs from physical model");
        end
    endtask
    task advance;
        begin
            @(posedge dut.lab.physics_tick); @(posedge clk); @(negedge clk);
        end
    endtask
    task run_trial;
        input integer kind, earth, mars, moon;
        integer n;
        reg [7:0] e,m,l;
        begin
            check(dut.mode && !dut.maze && !dut.sandbox && !dut.started && dut.scores==0 &&
                  dut.trial_kind==kind && dut.lcd_digits[1:0]==kind && dut.landed==0,"K9 ready/reset");
            push(2);
            check(dut.started && dut.scores==0,"K2 starts without an early step");
            for (n=1;n<=moon+3;n=n+1) begin
                advance;
                e=n<earth ? n : earth;
                m=n<mars ? n : mars;
                l=n<moon ? n : moon;
                check(dut.scores=={l,m,e} && dut.landed=={n>=moon,n>=mars,n>=earth},"independent stops");
                compare(n,1468,dut.earth_y);
                compare(n,558,dut.mars_y);
                compare(n,242,dut.moon_y);
                if (n==8) push(4);
                if (n==9) check(dut.selection==1 && dut.steps==9,"K4 preserves timing");
            end
            $display("trial=%0d earth=%0d mars=%0d moon=%0d",kind,dut.scores[7:0],dut.scores[15:8],dut.scores[23:16]);
            check(dut.steps==mars,"K4 Mars"); push(4);
            check(dut.steps==moon && dut.selection==2,"K4 Moon"); push(4);
            check(dut.steps==earth && dut.selection==0,"K4 Earth");
            push(2); repeat(5) advance; push(2);
            check(dut.scores==0 && dut.landed==0 && dut.started,"restart during run");
            advance; check(dut.scores==24'h010101,"one tick after restart");
            push(9);
        end
    endtask
    initial begin
        repeat(5) @(negedge clk); rst_n=1; repeat(160) @(negedge clk);
        push(3);
        run_trial(0,101,163,247);
        run_trial(1,160,160,160);
        run_trial(2,85,137,208);
        run_trial(3,103,167,254);
        check(dut.trial_kind==0 && !dut.started,"K9 wraps to drop");
        push(9); push(2); push(3);
        check(dut.maze && !dut.mode && !dut.started && dut.trial_kind==0,"K3 exits to maze");
        push(3);
        // 首次进入迷宫会触发 EEPROM 读档，原有保护在读档完成前禁止进入沙箱。
        wait(!dut.extras.busy); push(9);
        check(dut.sandbox && dut.editing && !dut.mode,"live K9 still enters sandbox");
        $display("PASS tb_trials checks=%0d",checks); $finish;
    end
    initial begin
        repeat(300000) @(posedge clk); $display("FAIL tb_trials timeout"); $finish;
    end
endmodule
