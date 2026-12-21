`timescale 1ns/1ps
// 用短计数周期测试真实接口，不向被测模块内部寄存器写入数据。
module tb_inputs;
    reg clk=0, rst=1;
    always #5 clk = !clk;
    reg [3:0] sw=0;
    reg valid=0, fault=0, request=0, raw_valid=0;
    reg signed [15:0] raw_x=8, raw_y=-6;
    wire signed [15:0] bx, by;
    wire signed [19:0] gx, gy;
    wire busy, done, cancel, timeout_flag, offline, demo, update;
    integer checks=0;

    accel_calib offsets(
        .clk(clk), .rst_n(!rst), .calib_req(request), .cancel_cal(cancel),
        .raw_valid(raw_valid), .raw_x(raw_x), .raw_y(raw_y),
        .bias_x(bx), .bias_y(by), .calib_busy(busy), .calib_done(done)
    );
    sensor_monitor #(.STALE_CYCLES(4), .CAL_CYCLES(70)) monitor(
        .clk(clk), .rst(rst), .ready(1'b1), .fault(fault), .valid(valid),
        .calib_req(request), .calib_busy(busy), .calib_done(done),
        .offline(offline), .cancel_cal(cancel), .timeout_flag(timeout_flag)
    );
    input_select choose(
        .clk(clk), .rst(rst), .sw(sw), .live_x(20'sd40), .live_y(-20'sd20),
        .valid(valid), .offline(offline), .demo(demo), .gx(gx), .gy(gy), .update(update)
    );

    task check;
        input ok;
        input [511:0] label;
        begin
            checks=checks+1;
            if (ok!==1) begin
                $display("FAIL %0s",label);
                $finish;
            end
        end
    endtask
    task cycle;
        begin @(negedge clk); end
    endtask
    initial begin
        repeat(3) cycle;
        rst=0;
        valid=1;
        cycle;
        check(update && gx==40 && gy==-20,"live");
        valid=0;
        repeat(3) cycle;
        check(!offline && !update,"hold sample");
        cycle;
        check(offline && update && gx==0 && gy==0,"stale");
        repeat(10) cycle;
        check(offline,"stale stays offline");
        valid=1;
        cycle;
        check(!offline && gx==40,"fresh sample");
        fault=1;
        cycle;
        check(offline && gx==0 && gy==0,"fault");
        sw=9;
        repeat(3) cycle;
        check(demo && update && gx==32 && gy==0,"right");
        sw=10;
        repeat(3) cycle;
        check(gx==-32 && gy==0,"left");
        sw=13;
        repeat(3) cycle;
        check(gx==0 && gy==32,"down");
        sw=14;
        repeat(3) cycle;
        check(gx==0 && gy==-32,"up");
        sw=15;
        repeat(3) cycle;
        check(gx==0 && gy==0,"both switches");
        sw=0;
        valid=0;
        fault=0;
        repeat(2) cycle;
        check(!demo && update && gx==40 && gy==-20,"restore live");
        cycle;
        check(!update,"one update on exit");

        request=1;
        cycle;
        request=0;
        raw_valid=1;
        repeat(64) cycle;
        check(done && !busy && bx==8 && by==-6,"first calibration");
        raw_valid=0;
        cycle;
        request=1;
        cycle;
        request=0;
        raw_x=80;
        raw_valid=1;
        repeat(5) cycle;
        raw_valid=0;
        repeat(64) cycle;
        check(cancel && busy && !done,"cancel on time");
        cycle;
        check(!busy && !done && timeout_flag && bx==8 && by==-6,"keep offsets");
        request=1;
        cycle;
        check(!timeout_flag && busy,"retry");
        request=0;
        raw_valid=1;
        repeat(64) cycle;
        check(done && bx==80 && by==-6,"replace offsets");
        $display("PASS tb_inputs checks=%0d",checks);
        $finish;
    end
endmodule
