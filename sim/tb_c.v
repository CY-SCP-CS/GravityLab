`timescale 1ns/1ps
module tb_c;
    integer checks=0, errors=0, n, hits=0;
    task check;
        input ok; input [8*72-1:0] name;
        begin
            checks=checks+1;
            if (ok!==1'b1) begin errors=errors+1; $display("FAIL t=%0t %0s",$time,name); end
        end
    endtask
    reg clk=0, rst=1, controls_done=0, panel_done=0;
    always #5 clk=~clk;
    wire cclk=clk && !controls_done;
    reg [3:0] keys=0,kn=0,sw=0;
    reg signed [19:0] gx=0, gy=0;
    reg valid=0,busy=0,done=0;
    wire req,paused,mode,hit;
    wire [1:0] sel;
    wire [8:0] x;
    wire [7:0] y,ey,my,ly;
    wire [2:0] landed;
    wire [15:0] steps;
    wire [31:0] digits;
    gravitylab_top #(.STEP_CYCLES(4)) dut(cclk,rst,keys,gx,gy,valid,busy,done,
        req,paused,mode,sel,x,y,ey,my,ly,landed,steps,hit,,,,,,,,,64'd0,2'd1,4'd0,1'b0,1'b0,1'b0,1'b0,,,,,
        1'b0,7'd0,12'd0,3'd0,,,3'd0,3'd0,7'd0,1'b0,1'b0,1'b0,,1'b0,);
    result_view view(mode,sel,steps,x,y,digits);
    wire [7:0] leds,digit_n,segments;
    wire [8:0] s1,s2;
    gravity_c #(.STEP_CYCLES(4),.DEBOUNCE(4)) core(cclk,kn,sw,leds,s1,s2);
    seg_scan #(.SLOT(6)) scan(cclk,rst,32'h12345678,8'h01,digit_n,segments);
    reg held=0;
    wire [3:0] rows;
    wire [3:0] cols = {2'b11, !held || rows[2], 1'b1};
    wire [15:0] press;
    key_scan #(.ROW_CYCLES(5)) matrix(cclk,rst,cols,rows,press);
    always @(posedge cclk) if (|press) begin
        hits=hits+1; check(press==16'h0200,"matrix row 2 col 1");
    end
    task cycles; input integer count; begin repeat(count) @(negedge clk); end endtask
    task key; input [3:0] value; begin keys=value; cycles(1); keys=0; end endtask
    initial begin
        cycles(4); rst=0; kn=15; cycles(3);
        check(digits==32'h01600120,"center on reset");
        check(digit_n==8'hfe && segments==8'hff,"right digit 8 + point");
        cycles(6); check(digit_n==8'hfd && segments==7,"next digit 7");
        check(leds==8'hef && s1==9'h006 && s2==9'h05b,"core center and Y/10");
        gx=256; valid=1; cycles(1); valid=0; gx=0; cycles(16);
        check(x>160 && y==120,"B holds last valid acceleration");
        keys=1; #1; check(req && !dut.physics_tick,"calibration request");
        cycles(1); keys=0; cycles(9); check(paused && !dut.physics_tick,"wait for A busy");
        busy=1; key(4); key(1); cycles(6);
        check(paused && !mode && !req && !dut.physics_tick,"ignore mode and repeat during calibration");
        busy=0; done=1; cycles(1); done=0; cycles(16);
        check(!paused && x==160 && dut.vx==0,"calibration clears acceleration");
        gy=-256; valid=1; cycles(15); check(y<120 && dut.physics_tick,"negative Y and tick due");
        keys=2; #1; check(!dut.physics_tick && dut.reset_ball,"reset overrides due tick");
        cycles(1); keys=0; check(y==120 && dut.vy==0,"reset ball");
        key(4); cycles(8); check(mode && steps==0 && ey==80,"trial idle");
        key(2); cycles(3); check(steps==0,"no step before full period");
        cycles(1); check(steps==1,"first step");
        for(n=2;n<=250;n=n+1) begin
            cycles(4);
            check(landed=={(n>=247),(n>=163),(n>=101)},"trial completion step");
        end
        check(ey==192 && my==192 && ly==192 && digits==32'h01000101,"Earth result");
        key(8); check(digits==32'h00380163,"Mars result");
        key(8); check(digits==32'h00170247,"Moon result");
        key(8); check(sel==0,"wrap to Earth");
        $display("Trial steps Earth=%0d Mars=%0d Moon=%0d",dut.earth_steps,dut.mars_steps,dut.moon_steps);
        key(2); check(!landed && steps==0 && ey==80,"restart trial");
        cycles(12); key(4); cycles(1); check(!mode && dut.maze && steps==0,"exit clears trial");
        key(4); cycles(1); check(!mode && !dut.maze && x==160,"exit maze");
        held=1; cycles(90); check(hits==1,"hold matrix key");
        held=0; cycles(60); held=1; cycles(50); check(hits==2,"matrix release and press");
        sw=1; cycles(42); check(core.x>160,"SW1 moves right");
        sw=0; kn=14; cycles(30); check(core.x==160 && !core.calibrating,"demo calibration handshake");
        kn=15; cycles(16); kn=11; cycles(1); kn=15; cycles(20); check(!core.mode,"reject short bounce");
        kn=11; cycles(50); check(core.mode,"one toggle while held");
        kn=15; cycles(16); kn=13; cycles(1010);
        check(leds==8'h68 && s1==9'h086 && s2==9'h03f,"core landed and 1.0 seconds");
        kn=14; cycles(24); check(core.selection==1 && s2==9'h07d,"core K1 selects Mars 1.6");
        kn=7; cycles(5); check(!core.mode && core.x==160,"core K4 reset");
        controls_done=1;
    end
    // Decode the physical serial pins, independently of the LCD state machine.
    reg md=0;
    reg [1:0] selected=0;
    reg [3:0] screen_status=0;
    reg [2:0] finished=0;
    reg switches=0;
    reg [8:0] bx=160;
    reg [7:0] earth=80,mars=80,moon=80;
    wire rn,cs,sck,mosi,dc;
    lcd_if #(.RESET_CYCLES(4),.WAIT_CYCLES(6)) panel(clk,rst,md,bx,8'd120,
        earth,mars,moon,switches,screen_status,selected,finished,{8'd247,8'd163,8'd101},rn,cs,sck,mosi,dc,1'b0,32'd0,64'd0,1'b0,1'b0,1'b0,7'd0,,3'd0);
    reg [8:0] rx;
    task read_byte;
        integer b;
        begin
            for (b=7;b>=0;b=b-1) begin
                @(posedge sck);
                if (cs!==0 || rn!==1) begin $display("FAIL invalid CS or reset"); $finish; end
                rx[b]=mosi;
            end
            rx[8]=dc;
        end
    endtask
    task expect_byte; input [8:0] want;
        begin read_byte; check(rx==want,"SPI command/data"); end
    endtask
    task window; input [15:0] x0,x1,y0,y1;
        begin
            expect_byte(9'h02a); expect_byte({1'b1,x0[15:8]}); expect_byte({1'b1,x0[7:0]});
            expect_byte({1'b1,x1[15:8]}); expect_byte({1'b1,x1[7:0]});
            expect_byte(9'h02b); expect_byte({1'b1,y0[15:8]}); expect_byte({1'b1,y0[7:0]});
            expect_byte({1'b1,y1[15:8]}); expect_byte({1'b1,y1[7:0]}); expect_byte(9'h02c);
        end
    endtask
    task pixel; input [15:0] color;
        begin expect_byte({1'b1,color[15:8]}); expect_byte({1'b1,color[7:0]}); end
    endtask
    task skip; input integer count;
        begin repeat(count*2) read_byte; end
    endtask
    integer p;
    reg [2:0] seen=0;
    reg [7:0] last_row;
    initial begin
        expect_byte(9'h011); expect_byte(9'h03a); expect_byte(9'h155);
        expect_byte(9'h036); expect_byte(9'h160); expect_byte(9'h021); expect_byte(9'h029);
        window(0,319,0,239);
        bx=180; // change during transfer: this frame must still have the old ball
        pixel(16'h10e6); skip(107*320+159); pixel(16'h06dd);
        skip(19); pixel(16'h0884); skip(76800-107*320-181);
        window(152,188,99,115); skip(8*37+8); pixel(16'h0884);
        skip(19); pixel(16'h06dd); skip(17*37-8*37-29);
        window(32,135,188,203); skip(104*16);
        cycles(40); check(cs && !sck,"idle while static");
        // Text and footer must refresh even if the ball never moves.
        screen_status=1; window(192,319,0,31); skip(128*32);
        cycles(40); switches=1; window(0,111,208,239); skip(112*32);
        cycles(40); md=1; screen_status=8; window(0,319,0,239);
        skip(81*320+56); pixel(16'hacff); skip(103); pixel(16'hfb68);
        skip(103); pixel(16'h0635); skip(76800-81*320-265);
        cycles(40); earth=90; mars=88; moon=84;
        for(p=0;p<3;p=p+1) begin
            expect_byte(9'h02a); read_byte;
            if (rx==9'h101) begin
                expect_byte(9'h100); expect_byte(9'h101); expect_byte(9'h110);
                seen[0]=1; last_row=94;
            end else begin
                check(rx==9'h100,"column high"); read_byte;
                if (rx==9'd408) begin
                    expect_byte(9'h100); expect_byte(9'd424); seen[1]=1; last_row=93;
                end else begin
                    check(rx==9'd304,"moon column"); expect_byte(9'h100); expect_byte(9'd320);
                    seen[2]=1; last_row=91;
                end
            end
            expect_byte(9'h02b); expect_byte(9'h100); expect_byte(9'd329);
            expect_byte(9'h100); expect_byte({1'b1,last_row}); expect_byte(9'h02c);
            skip(17*(last_row-72));
        end
        cycles(50); check(seen==7 && cs,"all three lanes updated, then idle");
        selected=1; window(0,159,184,207); skip(160*24);
        cycles(40); finished=1; window(0,319,160,175); skip(320*16);
        cycles(50); check(cs && !sck,"idle after score");
        panel_done=1;
    end
    initial begin
        wait(controls_done && panel_done);
        if (!errors) $display("PASS checks=%0d errors=0",checks);
        else $display("FAIL checks=%0d errors=%0d",checks,errors);
        $finish;
    end
    initial begin #85000000; $display("FAIL timeout"); $finish; end
endmodule
