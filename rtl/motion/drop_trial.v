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

// 三列共享计时和乘法链。kind: 0 落体，1 弹簧，2 斜面，3 单摆。
// 匀加速输出路程，振动输出相位；统一映射到 80..192，到终点独立停表。
// start 到首个 tick、相邻 tick 均至少 3 拍；切换实验必须同时复位。
module drop_trials(
    input clk, rst, start, tick, input [1:0] kind,
    output reg [7:0] earth_y, mars_y, moon_y,
    output [15:0] earth_steps, mars_steps, moon_steps,
    output earth_done, mars_done, moon_done
);
    localparam EARTH=0, MARS=1, MOON=2;
    reg [1:0] phase;
    reg running;
    reg [7:0] count, earth_count, mars_count;
    reg [7:0] pending_earth, pending_mars;
    // 月球最后或同时完成（最长 254 步），count 是三组共同的时间基准。
    wire [7:0] n = count + 1'b1;
    wire [15:0] square = n * n;
    // 落体 g=(1468,558,242)/65536，路程 112；45° 光滑斜面长 56，
    // 归一到相同量程，系数为 round(2*g_Q16*sin45°)。
    // 振动取 n*64 而非 n²。系数 round(112*2048/T_ticks)，
    // T弹簧=160 步，T单摆=2π√(6/g) 步（小角度），一整周期停表。
    reg [11:0] factor;
    always @* case(kind)
        1: factor=1434;
        2: factor=phase==EARTH ? 12'd2076 : phase==MARS ? 12'd789 : 12'd342;
        3: factor=phase==EARTH ? 12'd2231 : phase==MARS ? 12'd1375 : 12'd906;
        default: factor=phase==EARTH ? 12'd1468 : phase==MARS ? 12'd558 : 12'd242;
    endcase
    wire [15:0] argument=kind[0] ? {2'b0,n,6'd0} : square;
    wire [27:0] distance2=argument * factor;
    wire [7:0] next_y=distance2[27:17]>=11'd112 ? 8'd192 : 8'd80 + distance2[24:17];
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
