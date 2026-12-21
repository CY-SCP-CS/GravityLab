`timescale 1ns/1ps
// A's integration point. Replace the switch source below with your sensor chain.
// Outputs synchronous to clk. Signed 20-bit Q8, +X right, +Y down.
module gravity_a(
    input clk,rst, input [3:0] sw, input calib_req,
    output signed [19:0] gx,gy, output sensor_valid,calib_busy,calib_done
);
    demo_input demo(.clk(clk),.rst(rst),.sw(sw),.calib_req(calib_req),
        .gx(gx),.gy(gy),.sensor_valid(sensor_valid),
        .calib_busy(calib_busy),.calib_done(calib_done));
endmodule
