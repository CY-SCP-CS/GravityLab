`timescale 1ns/1ps
// ADXL345。上电后读 ID，再依次写入量程、采样率和测量模式。
module accel_if #(
    parameter integer CLK_HZ=12000000, I2C_HZ=100000,
    parameter [6:0] ADDR=7'h53
)(
    input clk, rst_n,
    inout scl, sda,
    output reg signed [15:0] raw_x, raw_y, raw_z,
    output reg raw_valid, ready, fault
);
    localparam [2:0] ID=0, STANDBY=1, FORMAT=2, RATE=3, RUN=4, STATUS=5, XYZ=6;
    reg [2:0] step, read_count;
    reg [31:0] delay_count;
    reg pending;
    reg [7:0] addr, value;
    wire [47:0] bytes;
    wire done, error;
    wire launch = rst_n && !pending && delay_count==0;
    wire read_op = step==ID || step==STATUS || step==XYZ;

    // 每个状态对应一次总线事务。三轴数据从 0x32 起连续读取。
    always @* begin
        value = 0;
        read_count = 1;
        case (step)
            ID:      addr = 8'h00;
            STANDBY: addr = 8'h2d;
            FORMAT:  addr = 8'h31; // ±2g，10 位，右对齐
            RATE: begin
                addr = 8'h2c;
                value = 8'h0a;     // 100 Hz
            end
            RUN: begin
                addr = 8'h2d;
                value = 8'h08;     // 开始测量
            end
            STATUS: addr = 8'h30;
            XYZ: begin
                addr = 8'h32;
                read_count = 6;
            end
            default: addr = 0;
        endcase
    end

    i2c_master #(.CLK_HZ(CLK_HZ), .I2C_HZ(I2C_HZ), .ADDR(ADDR)) bus(
        .clk(clk), .rst_n(rst_n), .start(launch), .rd(read_op),
        .reg_addr(addr), .wr_data(value), .length(read_count),
        .scl(scl), .sda(sda), .busy(), .done(done), .error(error), .data(bytes)
    );

    // 10 位有符号值扩展到 16 位时，高六位必须与符号位一致。
    function legal;
        input [15:0] sample;
        begin
            legal = sample[15:10] == {6{sample[9]}};
        end
    endfunction
    wire wrong_id = step==ID && bytes[7:0]!=8'he5;
    wire malformed = !legal(bytes[15:0]) || !legal(bytes[31:16]) || !legal(bytes[47:32]);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            step <= ID;
            pending <= 0;
            delay_count <= CLK_HZ/100;
            raw_x <= 0;
            raw_y <= 0;
            raw_z <= 0;
            raw_valid <= 0;
            ready <= 0;
            fault <= 0;
        end else begin
            raw_valid <= 0;
            if (delay_count!=0) delay_count <= delay_count - 1'b1;
            if (launch) pending <= 1;
            if (done) begin
                pending <= 0;
                if (error || wrong_id || (step==XYZ && malformed)) begin
                    // 失败后等待 10 ms，重新从器件 ID 开始。
                    fault <= 1;
                    ready <= 0;
                    step <= ID;
                    delay_count <= CLK_HZ/100;
                end else case (step)
                    ID:      step <= STANDBY;
                    STANDBY: step <= FORMAT;
                    FORMAT:  step <= RATE;
                    RATE:    step <= RUN;
                    RUN: begin
                        ready <= 1;
                        step <= STATUS;
                        delay_count <= CLK_HZ/100;
                    end
                    STATUS: begin
                        if (bytes[7]) step <= XYZ;
                        else delay_count <= CLK_HZ/500;
                    end
                    XYZ: begin
                        // 总线驱动将先收到的低字节放低位，三轴同时提交。
                        raw_x <= bytes[15:0];
                        raw_y <= bytes[31:16];
                        raw_z <= bytes[47:32];
                        raw_valid <= 1;
                        fault <= 0;
                        step <= STATUS;
                        delay_count <= CLK_HZ/200;
                    end
                    default: step <= ID;
                endcase
            end
        end
    end
endmodule
