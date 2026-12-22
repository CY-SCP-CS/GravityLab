`timescale 1ns/1ps
// STEP MAX10 core-only revision. No baseboard GPIO is driven.
module gravity_c #(
    parameter integer STEP_CYCLES=120000, DEBOUNCE=120000
)(
    input clk, input [3:0] key_n,sw,
    output reg [7:0] led_n, output [8:0] seg1,seg2
);
    wire rst;
    wire [2:0] press;
    core_keys #(.DEBOUNCE(DEBOUNCE)) keyboard(clk,key_n,rst,press);
    wire mode,req,busy,done,valid,calibrating,hit;
    wire signed [19:0] gx,gy;
    wire [1:0] selection;
    wire [8:0] x;
    wire [7:0] y,ey,my,ly;
    wire [15:0] steps;
    wire [2:0] landed;
    // K1 doubles as result selector in trial mode. K4 is the physical reset.
    wire [3:0] keys={mode && press[0],press[2:1],!mode && press[0]};
    gravity_a sensor(.clk(clk),.rst(rst),.sw(sw),.calib_req(req),.gx(gx),.gy(gy),
        .sensor_valid(valid),.calib_busy(busy),.calib_done(done));
    gravitylab_top #(.STEP_CYCLES(STEP_CYCLES)) lab(.next_trial(1'b0),.trial_kind(),
        .clk(clk),.rst(rst),.keys(keys),.gx(gx),.gy(gy),.sensor_valid(valid),
        .calib_req(req),.calib_busy(busy),.calib_done(done),.calibrating(calibrating),
        .mode(mode),.selection(selection),.ball_x(x),.ball_y(y),.hit(hit),
        .earth_y(ey),.mars_y(my),.moon_y(ly),.landed(landed),.steps(steps),.scores(),.started(),.vx(),.vy(),.maze(),.won(),.trapped(),.maze_digits(),.walls(64'd0),.friction(2'd1),.commands(4'd0),
        .left(1'b0),.right(1'b0),.hold(1'b0),.editing(1'b0),.playback(),.offset(),.assisted(),.impact(),
        .anchor(7'd0),.anchored(1'b0),.tie(1'b0),.cut(1'b0),.attached(),
        .sandbox(1'b0),.spawn(7'd0),.cfg(12'd0),.gravity(3'd0),.addr_a(),.addr_b(),.tile_a(3'd0),.tile_b(3'd0));
    wire [31:0] digits;
    result_view view(mode,selection,steps,x,y,digits);
    wire [6:0] left,right;
    // Live: Y in tens of pixels. Trial: seconds and tenths, truncated.
    seg_decode tens(digits[11:8],left);
    seg_decode ones(digits[7:4],right);
    assign seg1={1'b0,mode,left};
    assign seg2={2'b00,right};
    wire [2:0] selected=3'b001 << selection;
    wire [7:0] position=8'b1 << (x/40);
    always @* begin
        if (mode) led_n = ~{1'b1,selected,1'b0,landed};
        else led_n = ~position;
    end
endmodule
