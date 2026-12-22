`timescale 1ns/1ps
module tb_b;
    reg clk=0,rst=1,mode=0,reset_ball=0,start_trial=0,tick=0,valid=0;
    reg signed [19:0] gx=0,gy=0;
    wire signed [19:0] x,y,vx,vy;
    wire hit,right_hit,ed,md,ld;
    wire [7:0] ey,my,ly;
    wire [15:0] es,ms,ls;
    wire signed [12:0] updated_x,updated_y;
    motion_velocity velocity(clk,rst,valid,1'b0,2'd0,gx,gy,vx[12:0],vy[12:0],updated_x,updated_y,,1'b0,1'b0,7'd0,5'd0);
    gravity_b dut(clk,rst,mode,reset_ball,start_trial,tick,updated_x,updated_y,
        x,y,vx,vy,hit,right_hit,ey,my,ly,es,ms,ls,ed,md,ld,2'd0);
    always #5 clk=~clk;
    integer checks=0, errors=0, i,j,k,n,f;
    reg signed [19:0] px,py,ux,uy;
    wire signed [19:0] nx,ny,nvx,nvy;
    wire hx,hy,xhi,yhi;
    collision_unit cx(px,ux,nx,nvx,hx,xhi);
    collision_unit #(.SIZE(240)) cy(py,uy,ny,nvy,hy,yhi);
    task cycle;
        begin @(posedge clk); #1; end
    endtask
    task check;
        input ok;
        input [511:0] label;
        begin
            checks=checks+1;
            if(ok!==1'b1) begin
                errors=errors+1;
                $display("FAIL %0s at %t",label,$time);
            end
        end
    endtask
    function integer expected_y;
        input integer a,t;
        integer val;
        begin
            val=80+((a*t*t)>>17);
            if (val>192) expected_y=192;
            else expected_y=val;
        end
    endfunction
    integer want_x, want_y, want_vx, want_vy;
    function integer stopped_at;
        input integer tick_number, landing;
        begin
            if (tick_number>landing) stopped_at=landing;
            else stopped_at=tick_number;
        end
    endfunction
    initial begin
        f=$fopen("results/drop.csv","w");
        check(f!=0,"CSV open");
        $fdisplay(f,"step,earth_y,mars_y,moon_y,earth_steps,mars_steps,moon_steps");
        cycle; rst=0; tick=1; cycle;
        check(x==40960 && y==30720 && vx==0 && vy==0,"initial center");
        tick=0; valid=1; gx=20; gy=-20; cycle;
        check(vx==0 && vy==0,"sample alone does not move");
        valid=0; gx=0; gy=0; tick=1; cycle;
        check(vx==16 && vy== -16 && x==40976 && y==30704,"latched sample");
        cycle; check(vx==32 && vy== -32,"acceleration");
        valid=1; cycle; valid=0;
        check(vx==28 && vy== -28,"coasting and drag");
        repeat(9) cycle;
        check(vx==0 && vy==0,"stop without reversing");
        gx=524287; gy=-524288; valid=1; cycle; cycle;
        check(vx==2048 && vy== -2048,"both limits and widened addition");
        reset_ball=1; cycle;
        check(x==40960 && y==30720 && vx==0 && vy==0,"reset beats tick");
        reset_ball=0; gy=0; repeat(19) cycle;
        check(x==311*256 && vx== -1024 && hit && right_hit,"registered right hit");
        tick=0; cycle;
        check(!hit && !right_hit && x==311*256,"one cycle pulse");
        $display("LIVE: sample, drag, limits, reset and pulse checked");
        for(i=-1;i<=1;i=i+1) for(j=-1;j<=1;j=j+1) begin
            case(i)
                -1: begin px=10*256; ux=-4*256; want_x=8; want_vx=2; end
                 0: begin px=160*256; ux=256; want_x=161; want_vx=1; end
                 1: begin px=309*256; ux=4*256; want_x=311; want_vx=-2; end
            endcase
            case(j)
                -1: begin py=10*256; uy=-4*256; want_y=8; want_vy=2; end
                 0: begin py=120*256; uy=256; want_y=121; want_vy=1; end
                 1: begin py=229*256; uy=4*256; want_y=231; want_vy=-2; end
            endcase
            #1;
            check(nx==want_x*256 && ny==want_y*256,"clamp");
            check(nvx==want_vx*256 && nvy==want_vy*256,"normal and tangent");
            check(hx==(i!=0) && hy==(j!=0) && xhi==(i>0) && yhi==(j>0),"wall flags");
        end
        px=311*256; ux=-256; #1;
        check(!hx && nx==310*256 && nvx== -256,"no double bounce");
        $display("WALL: four walls, four corners, tangent and inward motion checked");
        mode=1; tick=1; cycle;
        check(ey==80 && my==80 && ly==80 && es==0,"wait for start");
        for(k=1;k<=3;k=k+1) begin
            start_trial=1; cycle; start_trial=0;
            check(es==0 && ms==0 && ls==0 && !(ed||md||ld),"start priority");
            for(n=1;n<=260;n=n+1) begin
                gx=n*k; gy=-n*k; tick=1; cycle;
                check(ey==expected_y(1468,n) && my==expected_y(558,n) && ly==expected_y(242,n),"trajectory");
                check(ed==(n>=101) && md==(n>=163) && ld==(n>=247),"landing flags");
                check(es==stopped_at(n,101) && ms==stopped_at(n,163) && ls==stopped_at(n,247),"latched time");
                if(k==1) $fdisplay(f,"%0d,%0d,%0d,%0d,%0d,%0d,%0d",n,ey,my,ly,es,ms,ls);
                tick=0; cycle;
                check(ls==stopped_at(n,247),"tick disabled");
            end
            $display("TRIAL %0d: Earth=%0d Mars=%0d Moon=%0d steps",k,es,ms,ls);
        end
        mode=0; cycle;
        check(!ed && !md && !ld && es==0 && ls==0,"exit experiment");
        $fclose(f);
        if(errors==0) $display("PASS checks=%0d errors=0",checks);
        else $display("FAILED errors=%0d",errors);
        $finish;
    end
endmodule
