`timescale 1ns/1ps
// 运动按步推进，EEPROM 用独立字节模型。真实 I2C 引脚另见 tb_board。
module tb_extra;
    reg clk=0, rst=1;
    always #5 clk=!clk;
    integer checks=0;
    task check;
        input ok;
        begin
            checks=checks+1;
            if (ok!==1) begin
                $display("FAIL extra check %d time %t",checks,$time);
                $finish;
            end
        end
    endtask
    task cycle; begin @(negedge clk); end endtask
    reg clear=1,step=0,left=0,right=0,hold=0;
    reg [3:0] keys=0;
    reg [63:0] walls=0;
    reg [1:0] friction=1;
    wire [8:0] x;
    wire [7:0] y,offset;
    wire signed [11:0] vx,vy;
    wire [31:0] digits;
    wire won,trapped,assisted,impact;
    wire [1:0] state;
    wire signed [12:0] updated_x,updated_y;
    wire tilted;
    motion_velocity velocity(clk,clear,1'b1,1'b1,friction,20'sd40,20'sd0,
        {vx[11],vx},{vy[11],vy},updated_x,updated_y,tilted,1'b0,1'b0,7'd0,5'd0);
    maze_game game(clk,clear,step,2'd3,updated_x[11:0],updated_y[11:0],x,y,vx,vy,digits,won,trapped,
        walls,tilted,keys,left,right,hold,state,offset,assisted,impact,
        1'b0,7'd0,12'd0,,,3'd0,3'd0,7'd0,1'b0,1'b0,1'b0,);
    task advance;
        begin step=1; cycle; step=0; repeat(5) cycle; end
    endtask
    task action;
        input [5:0] code;
        begin {left,right,keys}=code; cycle; {left,right,keys}=0; repeat(4) cycle; end
    endtask
    reg [99:0] old_frame,latest;
    reg [1:0] gain=0,channel=0;
    wire signed [19:0] gravity;
    gain_axis scale(-20'sd40,gain,gravity);
    reg send=0;
    wire sync_n,clock_out,data_out;
    wave_out analog(clk,rst,send,channel,-20'sd256,20'sd512,9'd300,8'd122,sync_n,clock_out,data_out);
    integer edges=0;
    reg [15:0] word_out;
    always @(negedge clock_out) if (!rst) begin
        check(!sync_n);
        edges=edges+1;
        word_out={word_out[14:0],data_out};
    end
    task voltage;
        input [1:0] source;
        input [7:0] expected;
        begin
            channel=source; edges=0; send=1; cycle; send=0;
            repeat(34) cycle;
            check(edges==16 && sync_n && word_out=={4'b0,expected,4'b0});
        end
    endtask
    reg a=1,b=1,button_n=1;
    wire ccw,cw,click;
    dial_input dial(clk,rst,1'b1,a,b,button_n,ccw,cw,click);
    integer turns=0,clicks=0;
    always @(posedge clk) begin
        if (cw) turns=turns+1;
        if (ccw) turns=turns-1;
        if (click) clicks=clicks+1;
    end
    reg mute=0,hit=0,trap=0,win=0,key_event=0;
    wire [7:0] led;
    wire beep;
    feedback sound(clk,rst,mute,hit,trap,win,key_event,8'hff,led,beep);
    reg maze=0,save=0,edit=0,finish=0;
    reg [5:0] cursor=0;
    reg [1:0] level=0,rank_no=1;
    reg [19:0] elapsed=0;
    wire [63:0] map;
    wire [19:0] best;
    wire busy,failed,stored,req,write;
    wire [7:0] addr,wr;
    reg ack=0,error=0;
    reg [7:0] rd;
    lab_store #(.WRITE_WAIT(2)) memory(clk,rst,maze,save,edit,cursor,level,rank_no,
        finish,elapsed,map,best,busy,failed,stored,req,write,addr,wr,ack,error,rd);
    reg [7:0] eeprom [0:255];
    integer writes=0;
    always @(posedge clk) begin
        ack<=req && !ack;
        if (req && !ack) begin
            check(addr>=128 && addr<=201);
            rd<=eeprom[addr];
            if (write && !error) begin
                if (writes==0) check(addr==201 && wr==0);
                writes=writes+1;
                eeprom[addr]<=wr;
            end
        end
    end
    task settle;
        begin cycle; while(busy) cycle; repeat(2) cycle; end
    endtask
    task score;
        input [19:0] value;
        begin elapsed=value; finish=1; cycle; finish=0; settle; end
    endtask
    task place;
        input [1:0] number;
        input [19:0] expected;
        begin rank_no=number; repeat(2) cycle; check(best==expected); end
    endtask
    task wall;
        input [5:0] pos;
        begin cursor=pos; edit=1; cycle; edit=0; settle; end
    endtask
    task reboot;
        begin rst=1; repeat(2) cycle; rst=0; repeat(22) cycle; settle; end
    endtask
    integer i;
    initial begin
        for(i=0;i<256;i=i+1) eeprom[i]=255;
        repeat(4) cycle; rst=0; clear=0;
        advance; check(vx==32);
        repeat(3) advance; old_frame=game.snapshot;
        repeat(4) advance; latest=game.snapshot;
        action(1); repeat(4) advance; check(state==1 && latest==game.snapshot);
        action(2); action(32); check(state==2 && offset==1 && assisted && game.snapshot==old_frame);
        action(16); check(offset==0 && game.snapshot==latest);
        action(32); action(4); check(state==0 && offset==0 && game.snapshot==old_frame);
        action(2); action(16); check(game.snapshot==old_frame);
        action(8); check(state==3 && digits==0);
        repeat(24) advance; check(state==1 && game.snapshot==old_frame);
        clear=1; cycle; clear=0; walls=2; friction=3;
        advance; check(vx==24 && !assisted);
        repeat(1100) advance; check(x<24 && digits[31:20]!=0);
        action(2); repeat(260) action(32); check(offset==255 && digits[19:0]!=0);
        action(4); check(game.trace.span==0 && assisted);
        check(gravity==-20); gain=1; cycle; check(gravity==-40);
        gain=2; cycle; check(gravity==-60); gain=3; cycle; check(gravity==-80);
        voltage(0,112); voltage(1,160); voltage(2,150); voltage(3,122);
        a=0; cycle; a=1; repeat(8) cycle; check(turns==0);
        a=0; repeat(8) cycle; check(turns==1);
        a=1; b=0; repeat(8) cycle; a=0; repeat(8) cycle; check(turns==0);
        button_n=0; repeat(20) cycle; check(clicks==1);
        key_event=1; cycle; key_event=0; check(sound.count==300000);
        trap=1; cycle; trap=0; check(sound.sound==2);
        win=1; cycle; win=0; check(led!=255 && sound.sound==3);
        wait(beep); mute=1; cycle; check(!beep);
        reboot; hit=1; cycle; hit=0; check(led==8'h7e);
        maze=1; settle; check(map==0 && writes==0 && !failed);
        for (i=0;i<4;i=i+1) begin
            level=i; score('h00812); score('h12430); score('h00091); score('h00234); score('h99999);
            place(1,'h00091); place(2,'h00234); place(3,'h00812);
        end
        wall(0); wall(59); check(map==0);
        wall(1); wall(58); check(map==64'h0400000000000002);
        place(1,0); score('h12345); check(writes==0);
        save=1; cycle; save=0; settle;
        check(writes==75 && stored && !failed && eeprom[201]==8'hd5);
        reboot; check(stored && !failed && map==64'h0400000000000002);
        place(1,'h12345);
        for (i=0;i<3;i=i+1) begin
            level=i; place(1,'h00091); place(2,'h00234); place(3,'h00812);
        end
        // 修改一个 BCD 数字并伪造相符的校验值，仍应拒绝载入。
        eeprom[128]=eeprom[128]^8'h0e;
        eeprom[200]=eeprom[200]^8'h0e;
        reboot; check(failed && map==0);
        eeprom[128]=eeprom[128]^8'h0e;
        eeprom[200]=eeprom[200]^8'h0e;
        eeprom[192]=0; reboot; check(failed && map==0 && !stored);
        place(1,0);
        error=1; save=1; cycle; save=0; settle;
        check(failed && !write && writes==75);
        $display("PASS tb_extra history dial physics DAC feedback EEPROM checks=%0d",checks);
        $finish;
    end
    initial begin #2000000; $display("FAIL extra timeout"); $finish; end
endmodule
