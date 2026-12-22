`timescale 1ns/1ps
// 坐标、速度和加速度使用 Q8，整数 256 表示实际值 1。
// 顶层已选择当前模式的 vx/vy；两种模式共用 X、Y 各一条速度通路。
module motion_velocity(
    input clk, rst, sensor_valid, maze,
    input [1:0] friction,
    input signed [19:0] gx, gy,
    input signed [12:0] vx, vy,
    output signed [12:0] updated_x, updated_y,
    output tilted,
    input sandbox,fixed_gravity, input signed [6:0] down, input [4:0] box_loss
);
    // 自由运动保留最近一次有效采样（同拍优先新值）；迷宫直接读当前低 13 位。
    reg signed [19:0] ax, ay;
    always @(posedge clk) begin
        if (rst) begin
            ax <= 0;
            ay <= 0;
        end else if (sensor_valid) begin
            ax <= gx;
            ay <= gy;
        end
    end
    wire signed [12:0] maze_ax = sandbox && fixed_gravity ? 13'sd0 : $signed(gx[12:0]);
    wire signed [12:0] maze_ay = sandbox && fixed_gravity ? down : $signed(gy[12:0]);
    wire signed [19:0] current_ax = maze ? maze_ax : sensor_valid ? gx : ax;
    wire signed [19:0] current_ay = maze ? maze_ay : sensor_valid ? gy : ay;
    wire signed [5:0] loss = sandbox ? {1'b0,box_loss} : maze ? 6'sd4 + {2'b00,friction,2'b00} : 6'sd4;
    wire signed [12:0] limit = maze ? 13'sd768 : 13'sd2048;
    // 迷宫从静止起表只需比较输入与摩擦阈值，不能用反弹后的速度判断。
    assign tilted = maze_ax > loss || maze_ax < -loss || maze_ay > loss || maze_ay < -loss;

    function signed [12:0] accelerate;
        input signed [12:0] velocity;
        input signed [19:0] acceleration;
        input signed [5:0] drag;
        input signed [12:0] cap;
        reg signed [20:0] speed, slowed;
        begin
            speed = velocity + acceleration;
            // 摩擦方向与速度相反；越过零点时停止，不允许反向加速。
            slowed = speed + (speed < 0 ? drag : -drag);
            if (slowed[20] != speed[20]) accelerate = 0;
            else if (slowed > cap) accelerate = cap;
            else if (slowed < -cap) accelerate = -cap;
            else accelerate = slowed[12:0];
        end
    endfunction
    assign updated_x = accelerate(vx,current_ax,loss,limit);
    assign updated_y = accelerate(vy,current_ay,loss,limit);
endmodule

// 自由运动保留独立边界和反弹规则，撞角时两轴可同时反弹。
module physics_core #(parameter integer REST=128)(
    input clk, rst, reset_ball, physics_tick,
    input signed [12:0] updated_x, updated_y,
    output reg signed [19:0] x, y, vx, vy,
    output reg hit, hit_right
);
    wire signed [19:0] speed_x = updated_x;
    wire signed [19:0] speed_y = updated_y;
    wire signed [19:0] next_x, next_y, next_vx, next_vy;
    wire hit_x, hit_y, right_wall;
    collision_unit #(.SIZE(320), .REST(REST)) horizontal(
        .pos(x), .vel(speed_x),
        .next_pos(next_x), .next_vel(next_vx), .hit(hit_x), .hit_high(right_wall)
    );
    collision_unit #(.SIZE(240), .REST(REST)) vertical(
        .pos(y), .vel(speed_y),
        .next_pos(next_y), .next_vel(next_vy), .hit(hit_y), .hit_high()
    );

    // 回中优先于运动。单独复位小球时保留传感器输入。
    always @(posedge clk) begin
        hit <= 0;
        hit_right <= 0;
        if (rst || reset_ball) begin
            x <= 20'sd160 << 8;
            y <= 20'sd120 << 8;
            vx <= 0;
            vy <= 0;
        end else if (physics_tick) begin
            x <= next_x;
            y <= next_y;
            vx <= next_vx;
            vy <= next_vy;
            hit <= hit_x || hit_y;
            hit_right <= right_wall;
        end
    end
endmodule
