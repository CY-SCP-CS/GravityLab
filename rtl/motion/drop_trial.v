`timescale 1ns/1ps
// 从 y=80 静止释放，到达 y=192 时停表。每次 tick 为 0.01 秒。
module drop_trial #(parameter integer A=1468)(
    input clk, rst, start, tick,
    output [7:0] y,
    output reg [15:0] steps,
    output reg done
);
    // 速度保留 16 位小数。保存两倍位移以免 A/2 的小数被舍去。
    // 由 s' = s + v + A/2 得 2s' = 2s + 2v + A。
    reg running;
    reg signed [31:0] velocity, twice_distance;
    wire signed [31:0] next_distance = twice_distance + 2*velocity + A;
    localparam signed [31:0] TARGET = (192-80) << 17;
    assign y = 8'd80 + twice_distance[24:17];

    always @(posedge clk) begin
        if (rst || start) begin
            running <= start && !rst;
            velocity <= 0;
            twice_distance <= 0;
            steps <= 0;
            done <= 0;
        end else if (tick && running) begin
            steps <= steps + 1'b1;
            if (next_distance >= TARGET) begin
                twice_distance <= TARGET;
                done <= 1;
                running <= 0;
            end else begin
                twice_distance <= next_distance;
                velocity <= velocity + A;
            end
        end
    end
endmodule

// 三球同时从静止释放。第 n 步的两倍位移恰为 A*n*n (Q16)，
// 中间不截断；共用步数及乘法链。start 到首个 tick、相邻 tick 均至少 3 拍。
module drop_trials(
    input clk, rst, start, tick,
    output reg [7:0] earth_y, mars_y, moon_y,
    output [15:0] earth_steps, mars_steps, moon_steps,
    output earth_done, mars_done, moon_done
);
    localparam EARTH=0, MARS=1, MOON=2;
    reg [1:0] phase;
    reg running;
    reg [7:0] count, earth_count, mars_count;
    reg [7:0] pending_earth, pending_mars;
    // 月球最后落地（第 247 步），此前 count 是三组共同的时间基准。
    wire [7:0] n = count + 1'b1;
    wire [15:0] square = n * n;
    wire [10:0] accel = phase==EARTH ? 11'd1468 : phase==MARS ? 11'd558 : 11'd242;
    wire [26:0] distance2 = square * accel;
    wire [7:0] next_y = distance2[26:17] >= 10'd112 ? 8'd192 : 8'd80 + distance2[24:17];
    assign earth_steps = {8'd0,earth_count};
    assign mars_steps = {8'd0,mars_count};
    assign moon_steps = {8'd0,count};
    assign earth_done = earth_y==192;
    assign mars_done = mars_y==192;
    assign moon_done = moon_y==192;

    always @(posedge clk) begin
        if (rst || start) begin
            running <= start && !rst;
            phase <= EARTH;
            count <= 0;
            earth_count <= 0;
            mars_count <= 0;
            earth_y <= 80;
            mars_y <= 80;
            moon_y <= 80;
        end else if (running) begin
            // 前两拍预计算，第三拍起保持月球结果；只在 tick 同拍提交。
            case (phase)
                EARTH: begin
                    pending_earth <= next_y;
                    phase <= MARS;
                end
                MARS: begin
                    pending_mars <= next_y;
                    phase <= MOON;
                end
                MOON: if (tick) begin
                    if (!earth_done) begin
                        earth_y <= pending_earth;
                        earth_count <= n;
                    end
                    if (!mars_done) begin
                        mars_y <= pending_mars;
                        mars_count <= n;
                    end
                    moon_y <= next_y;
                    count <= n;
                    if (next_y==192) running <= 0;
                    phase <= EARTH;
                end
            endcase
        end
    end
endmodule
