`timescale 1ns/1ps
// Switch-based test source. Select the real source in rtl/a_sensor/gravity_a.v.
module demo_input(
    input clk,rst, input [3:0] sw, input calib_req,
    output signed [19:0] gx,gy, output sensor_valid,calib_busy,calib_done
);
    reg [3:0] meta,sync;
    reg [2:0] ack;
    always @(posedge clk) begin
        if (rst) begin meta<=0; sync<=0; ack<=0; end
        else begin meta<=sw; sync<=meta; ack<={ack[1:0],calib_req}; end
    end
    function signed [19:0] manual;
        input [1:0] direction;
        begin
            case (direction)
                1: manual = 32;
                2: manual = -32;
                default: manual = 0;
            endcase
        end
    endfunction
    assign gx = manual(sync[1:0]);
    assign gy = manual(sync[3:2]);
    assign sensor_valid=!rst && !calib_busy;
    assign calib_busy=|ack[1:0];
    assign calib_done=ack[2];
endmodule
