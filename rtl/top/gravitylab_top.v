`timescale 1ns/1ps
// Common boundary for the two board wrappers. A inputs are synchronous to clk.
module gravitylab_top #(parameter integer STEP_CYCLES=120000)(
    input clk,rst, input [3:0] keys,
    input signed [19:0] gx,gy, input sensor_valid,calib_busy,calib_done,
    output calib_req,calibrating,mode, output [1:0] selection,
    output reg [8:0] ball_x, output reg [7:0] ball_y,
    output [7:0] earth_y,mars_y,moon_y,
    output [2:0] landed, output reg [15:0] steps, output hit,
    output [23:0] scores, output reg started, output reg signed [19:0] vx,vy,
    output maze,won,trapped, output [31:0] maze_digits,
    input [63:0] walls, input [1:0] friction, input [3:0] commands,
    input left,right,hold,editing,
    output [1:0] playback,output [7:0] offset,output assisted,impact
);
    wire reset_ball,start_trial,physics_tick;
    wire signed [19:0] x,y,live_vx,live_vy;
    wire [15:0] earth_steps,mars_steps,moon_steps;
    wire hit_right;
    lab_ctrl #(.STEP_CYCLES(STEP_CYCLES)) ctrl(
        .clk(clk),.rst(rst),.keys(keys),.calib_busy(calib_busy),.calib_done(calib_done),
        .calib_req(calib_req),.calibrating(calibrating),.mode(mode),.maze(maze),.selection(selection),
        .reset_ball(reset_ball),.start_trial(start_trial),.physics_tick(physics_tick));

    // Flush stale acceleration during calibration. Accept a fresh sample on done.
    wire clear_input = calib_req || (calibrating && !calib_done);
    // 清除校准前缓存的倾角，保持物理模块独立于校准协议。
    reg signed [19:0] input_x, input_y;
    always @* begin
        input_x = gx;
        input_y = gy;
        if (clear_input) begin
            input_x = 0;
            input_y = 0;
        end
    end
    gravity_b engine(
        .clk(clk),.rst(rst),.mode(mode),.reset_ball(reset_ball || maze),
        .start_trial(start_trial),.physics_tick(physics_tick),
        .sensor_valid(sensor_valid || clear_input),
        .gx(input_x), .gy(input_y),
        .x(x),.y(y),.vx(live_vx),.vy(live_vy),.hit(hit),.hit_right(hit_right),
        .earth_y(earth_y),.mars_y(mars_y),.moon_y(moon_y),
        .earth_steps(earth_steps),.mars_steps(mars_steps),.moon_steps(moon_steps),
        .earth_done(landed[0]),.mars_done(landed[1]),.moon_done(landed[2]));
    // 每组最多 247 步，低 8 位足够。LCD 使用三组实际计数。
    assign scores = {moon_steps[7:0],mars_steps[7:0],earth_steps[7:0]};
    always @(posedge clk) begin
        if (rst || !mode) started <= 0;
        else if (start_trial) started <= 1;
    end

    wire [8:0] maze_x;
    wire [7:0] maze_y;
    wire signed [11:0] maze_vx,maze_vy;
    maze_game challenge(
        .clk(clk), .clear(rst || !maze || reset_ball || editing), .step(physics_tick),
        .walls(walls),.friction(friction),.commands(commands),.left(left),.right(right),
        .hold(hold),.playback(playback),.offset(offset),.assisted(assisted),.impact(impact),
        .level(selection), .gx(input_x), .gy(input_y),
        .ball_x(maze_x), .ball_y(maze_y), .vx(maze_vx), .vy(maze_vy),
        .digits(maze_digits), .won(won), .trapped(trapped)
    );
    always @* begin
        ball_x=x[16:8];
        ball_y=y[15:8];
        vx=live_vx;
        vy=live_vy;
        if (maze) begin
            ball_x=maze_x;
            ball_y=maze_y;
            vx={{8{maze_vx[11]}},maze_vx};
            vy={{8{maze_vy[11]}},maze_vy};
        end
    end
    always @* begin
        case (selection)
            0: steps = earth_steps;
            1: steps = mars_steps;
            default: steps = moon_steps;
        endcase
    end
endmodule
