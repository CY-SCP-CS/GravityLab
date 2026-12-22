`timescale 1ns/1ps
// 对照原始缩放公式和三路独立积分器。每拍比较，包含起跑、等待、落地和重跑。
module tb_datapaths;
    reg clk=0, rst=1, start=0, tick=0, maze=0;
    always #5 clk=!clk;
    reg [7:0] y,ey,my,ly;
    reg poll=0, experiments=0;
    reg [1:0] kind=0;
    reg [8:0] px=0;
    lcd_window window(
        .sandbox(1'b0),.tile_changed(1'b0),.spawn(7'd0),.addr_lcd(),.tile_lcd(3'd0),
        .clk(clk), .rst(rst), .poll(poll), .mode(experiments), .demo(1'b0), .maze(maze),
        .maze_digits({30'd0,kind}), .walls(64'd0), .dirty(1'b0), .x(9'd0), .px(px),
        .y(y), .ey(ey), .my(my), .ly(ly), .py(8'd0), .status(4'd0),
        .selection(2'd0), .landed(3'd0), .scores(24'd0),
        .refresh(), .left(), .right(), .top(), .bottom(), .rgb()
    );
    function [7:0] original_trial;
        input [7:0] pos;
        reg [15:0] product;
        begin
            product=(pos-8'd80)*16'd146;
            original_trial=8'd81+product[15:8];
        end
    endfunction
    wire [15:0] product=(y-8'd8)*16'd155;
    wire [7:0] live=maze ? y : 8'd40+product[15:8];

    wire [7:0] e,m,l,ref_e,ref_m,ref_l;
    wire [15:0] es,ms,ls,ref_es,ref_ms,ref_ls;
    wire ed,md,ld,ref_ed,ref_md,ref_ld;
    drop_trials shared(clk,rst,start,tick,2'd0,e,m,l,es,ms,ls,ed,md,ld);
    drop_trial #(.A(1468)) earth(clk,rst,start,tick,ref_e,ref_es,ref_ed);
    drop_trial #(.A(558)) mars(clk,rst,start,tick,ref_m,ref_ms,ref_md);
    drop_trial #(.A(242)) moon(clk,rst,start,tick,ref_l,ref_ls,ref_ld);
    // 独立整数参考模型，覆盖四档摩擦、速度过零和限幅边界。
    reg [1:0] friction;
    reg signed [19:0] gx,gy;
    reg signed [12:0] vx,vy;
    wire signed [12:0] ux,uy;
    wire tilted;
    motion_velocity velocity(clk,rst,1'b1,maze,friction,gx,gy,vx,vy,ux,uy,tilted,1'b0,1'b0,7'd0,5'd0);
    function signed [12:0] expected;
        input integer v,a,loss,cap;
        integer speed;
        begin
            speed=v+a;
            if (speed>loss) speed=speed-loss;
            else if (speed< -loss) speed=speed+loss;
            else speed=0;
            if (speed>cap) speed=cap;
            if (speed< -cap) speed= -cap;
            expected=speed;
        end
    endfunction
    integer cycles=0,i,j,loss,cap;

    gravity_filter filter(.clk(clk),.rst_n(!rst),.clear(1'b0),.raw_valid(1'b0),
        .raw_x(16'd0),.raw_y(16'd0),.bias_x(16'd0),.bias_y(16'd0),.gx(),.gy(),.sensor_valid());
    integer ref_gain;
    task cycle;
        begin
            @(negedge clk);
            cycles=cycles+1;
            if ({e,m,l,es,ms,ls,ed,md,ld} !==
                {ref_e,ref_m,ref_l,ref_es,ref_ms,ref_ls,ref_ed,ref_md,ref_ld}) begin
                $display("FAIL drop at cycle %d",cycles);
                $finish;
            end
        end
    endtask
    // 只在 poll 提交快照，换器材为整屏，移动限定在本列。检查锁存后的实际球心。
    task display_region;
        input integer x0,x1,y0,y1;
        begin
            #1;
            if (window.refresh!==1'b1 || window.left!==x0 || window.right!==x1 ||
                window.top!==y0 || window.bottom!==y1) begin
                $display("FAIL trial window kind=%d lane=%d",kind,window.lane); $finish;
            end
            poll=1; @(negedge clk); poll=0;
        end
    endtask
    task pose;
        input integer origin, offset, height;
        begin
            px=origin; @(negedge clk);
            if (window.scene.center_x!==origin+offset || window.scene.center_y!==height) begin
                $display("FAIL trial pose kind=%d x=%d y=%d",kind,window.scene.center_x,window.scene.center_y);
                $finish;
            end
        end
    endtask
    initial begin
        // 穷举全部带符号 19 位四样本和，包括负半格和死区边界。
        for(i=-262144;i<262144;i=i+1) begin
            ref_gain=((i<0 ? -i : i)*64+512)/1024;
            if (i>=-16 && i<=16) ref_gain=0;
            if (i<0) ref_gain=-ref_gain;
            if (filter.scale(i[18:0])!==ref_gain[19:0]) begin
                $display("FAIL gravity scale sum=%d",i); $finish;
            end
        end
        for(i=0;i<512;i=i+1) begin
            maze=i[8]; y=i; ey=i+11; my=255-i; ly=i+71;
            #1;
            if ({window.screen_y,window.earth,window.mars,window.moon} !==
                {live,original_trial(ey),original_trial(my),original_trial(ly)}) begin
                $display("FAIL LCD scaling i=%d",i);
                $finish;
            end
        end
        for(j=0;j<5;j=j+1) begin
            maze=j!=0; friction=j-1;
            loss=maze ? 4*j : 4;
            cap=maze ? 768 : 2048;
            for(i=-4096;i<4096;i=i+1) begin
                gx=i; gy= -1-i; vx=cap; vy= -cap;
                #1;
                if (ux!==expected(vx,gx,loss,cap) || uy!==expected(vy,gy,loss,cap) ||
                    tilted!==(i>loss || i< -loss || gy>loss || gy< -loss)) begin
                    $display("FAIL velocity mode=%d a=%d",j,i);
                    $finish;
                end
            end
        end
        cycle; rst=0;
        for(j=0;j<3;j=j+1) begin
            start=1; tick=1; cycle; start=0; tick=0;
            for(i=0;i<260;i=i+1) begin
                repeat(2+j) cycle;
                tick=1; cycle; tick=0;
            end
            if (es!==101 || ms!==163 || ls!==247) begin
                $display("FAIL landing steps");
                $finish;
            end
            // 在不同的预计算阶段打断，下一次起跑不应读到旧结果。
            start=1; cycle; start=0;
            repeat(j) cycle;
        end
        rst=1; start=1; cycle; rst=0; start=0; tick=1; repeat(4) cycle;
        rst=0; tick=0; maze=0; experiments=1;
        ey=80; my=80; ly=80;
        display_region(0,319,0,239);
        for (j=1;j<=3;j=j+1) begin
            kind=j; ey=80; my=80; ly=80;
            repeat(2) @(negedge clk);
            if (window.old_digits[1:0]!==j-1) begin $display("FAIL early snapshot"); $finish; end
            display_region(0,319,0,239);
            case(kind)
                1: begin pose(56,0,96); pose(160,0,102); pose(264,0,118); end
                2: pose(264,-32,81);
                3: pose(264,17,136);
            endcase
            ey=192; my=192; ly=192;
            display_region(223,305,68,155);
            display_region(119,201,68,155);
            display_region(15,97,68,155);
            case(kind)
                1: begin pose(56,0,96); pose(160,0,102); pose(264,0,118); end
                2: pose(264,31,144);
                3: pose(264,17,136);
            endcase
            repeat(7) begin
                if (window.refresh!==0) begin $display("FAIL idle refresh"); $finish; end
                poll=1; @(negedge clk); poll=0;
            end
        end
        $display("PASS trial windows and poses, gravity scale 524288 cases, LCD scaling 512 cases, velocity 40960 cases, drop equivalence %d cycles",cycles);
        $finish;
    end
endmodule
