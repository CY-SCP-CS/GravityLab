`timescale 1ns/1ps
// 单向绳约束：求使 |(1-k)d + v| <= L 的最小 k。d 是步首球心减锚点，
// v 为外力更新后的位移。只沿步首半径施加拉力，绳松时 k=0，不施加推力。
// 17 次二分避免开方和通用除法器。物理坐标为场地局部 Q8，不含 LCD 标题栏。
module rope_constraint(
    input clk,clear,enabled, input [6:0] anchor,
    input tie,cut,idle,solving,
    input [16:0] x,y, input signed [11:0] vx,vy,
    output reg attached, output done,
    output signed [11:0] out_x,out_y
);
    wire signed [17:0] dx=$signed({1'b0,x})-$signed({1'b0,anchor[3:0],13'd4096});
    wire signed [17:0] dy=$signed({1'b0,y})-$signed({2'b00,anchor[6:4],13'd4096});
    reg [16:0] low,mask;
    wire signed [17:0] k={1'b0,low | mask};
    wire signed [35:0] pull_x=dx*k;
    wire signed [35:0] pull_y=dy*k;
    wire signed [17:0] trial_x=vx-$signed(pull_x[34:17])-$signed({1'b0,pull_x[16]});
    wire signed [17:0] trial_y=vy-$signed(pull_y[34:17])-$signed({1'b0,pull_y[16]});
    wire signed [17:0] next_x=idle ? dx : dx+trial_x;
    wire signed [17:0] next_y=idle ? dy : dy+trial_y;
    wire [33:0] distance2=next_x*next_x+next_y*next_y;
    reg [33:0] length2;
    reg capture;
    // clear 期间外层正在装载起点，下一次 IDLE 才有有效坐标。
    // 剪线只改变连接状态；重新系绳按当前位置取长，拒绝小于 8 px 的半径。
    always @(posedge clk) begin
        if (clear || !enabled) begin
            attached<=enabled;
            capture<=enabled;
        end else if (cut) begin
            attached<=0;
            capture<=0;
        end else if (idle && (capture || (tie && !attached))) begin
            length2<=distance2;
            attached<=|distance2[33:22];
            capture<=0;
        end else if (tie && !attached) capture<=1;
    end
    always @(posedge clk) begin
        if (!solving || clear) begin
            low<=0;
            mask<=17'h10000;
        end else begin
            if (distance2>length2) low<=low | mask;
            mask<=mask>>1;
        end
    end
    // 取二分下界，半径误差不超过一个系数步长加定点舍入误差。
    // 墙角可能阻断上一拍的修正，限制拉回速度，避免窄位宽回绕。
    function signed [11:0] limit;
        input signed [17:0] v;
        begin
            if (v>768) limit=12'sd768;
            else if (v< -768) limit=-12'sd768;
            else limit=v[11:0];
        end
    endfunction
    assign done=mask==0 || !attached || cut;
    assign out_x=attached && !cut ? limit(trial_x) : vx;
    assign out_y=attached && !cut ? limit(trial_y) : vy;
endmodule
