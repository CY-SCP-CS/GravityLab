`timescale 1ns/1ps
// 坐标、速度和加速度使用 Q8，整数 256 表示实际值 1。
module physics_core #(
    parameter integer DRAG=4, LIMIT=2048, REST=128
)(
    input clk, rst, reset_ball, physics_tick, sensor_valid,
    input signed [19:0] gx, gy,
    output reg signed [19:0] x, y, vx, vy,
    output reg hit, hit_right
);
    // 1. 两次采样之间沿用上次加速度。同拍采样和更新时优先使用新值。
    reg signed [19:0] ax, ay, current_ax, current_ay;
    always @(posedge clk) begin
        if (rst) begin
            ax <= 0;
            ay <= 0;
        end else if (sensor_valid) begin
            ax <= gx;
            ay <= gy;
        end
    end
    always @* begin
        current_ax = ax;
        current_ay = ay;
        if (sensor_valid) begin
            current_ax = gx;
            current_ay = gy;
        end
    end

    // 2. 更新速度，摩擦只会使速度趋向零，最后限速到每步 8 像素。
    function signed [19:0] update_velocity;
        input signed [19:0] velocity, acceleration;
        reg signed [31:0] speed;
        begin
            speed = velocity + acceleration;
            if (speed > DRAG) speed = speed - DRAG;
            else if (speed < -DRAG) speed = speed + DRAG;
            else speed = 0;

            if (speed > LIMIT) speed = LIMIT;
            if (speed < -LIMIT) speed = -LIMIT;
            update_velocity = speed[19:0];
        end
    endfunction

    // 3. 水平和竖直方向独立碰撞，撞角时两轴都能反弹。
    wire signed [19:0] next_x, next_y, next_vx, next_vy;
    wire hit_x, hit_y, right_wall;
    collision_unit #(.SIZE(320), .REST(REST)) horizontal(
        .pos(x), .vel(update_velocity(vx, current_ax)),
        .next_pos(next_x), .next_vel(next_vx), .hit(hit_x), .hit_high(right_wall)
    );
    collision_unit #(.SIZE(240), .REST(REST)) vertical(
        .pos(y), .vel(update_velocity(vy, current_ay)),
        .next_pos(next_y), .next_vel(next_vy), .hit(hit_y), .hit_high()
    );

    // 4. 回中优先于运动。单独复位小球时保留传感器输入。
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
