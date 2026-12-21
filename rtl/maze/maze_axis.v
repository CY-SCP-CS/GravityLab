`timescale 1ns/1ps
// 一次处理一个轴。球半径 8，墙宽 32，最大单步 3 像素。
// 先测移动方向一侧的两个角，墙只反弹法向速度，另一轴仍可沿墙滑动。
module maze_axis(
    input [1:0] level,
    input [63:0] walls,
    input vertical,
    input [16:0] position, cross_position,
    input signed [11:0] speed,
    output reg [16:0] result,
    output reg signed [11:0] velocity,
    output reg blocked
);
    wire [16:0] proposed = position + {{5{speed[11]}},speed};
    wire [8:0] center = proposed[16:8];
    wire [8:0] side_a = cross_position[16:8]-9'd8;
    wire [8:0] side_b = cross_position[16:8]+9'd8;
    reg [8:0] front;
    reg [3:0] x1,x2,y1,y2;
    always @* begin
        front = center+9'd8;
        if (speed<0) front = center-9'd8;
        x1=front[8:5];
        x2=front[8:5];
        y1=side_a[8:5];
        y2=side_b[8:5];
        if (vertical) begin
            x1=side_a[8:5];
            x2=side_b[8:5];
            y1=front[8:5];
            y2=front[8:5];
        end
    end
    wire [1:0] a,b;
    field_tile check_a(level,x1,y1,walls,a);
    field_tile check_b(level,x2,y2,walls,b);
    always @* begin
        result = proposed;
        velocity = speed;
        blocked = speed!=0 && (a==1 || b==1);
        if (blocked) begin
            result = position;
            velocity = -(speed/12'sd2);
            if (speed<64 && speed> -64) velocity=0;
        end
    end
endmodule
