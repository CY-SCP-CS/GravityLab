`timescale 1ns/1ps
// ADXL345。上电后读 ID，再依次写入量程、采样率和测量模式。
module accel_if #(
    parameter integer CLK_HZ=12000000, I2C_HZ=100000,
    parameter [6:0] ADDR=7'h53
)(
    input clk, rst_n,
    inout scl, sda,
    output reg signed [15:0] raw_x, raw_y, raw_z,
    output reg raw_valid, ready, fault,
    input mem_req,mem_write,
    input [7:0] mem_addr,mem_out,
    output mem_done,mem_error,
    output [7:0] mem_in
);
    localparam [2:0] ID=0, STANDBY=1, FORMAT=2, RATE=3, RUN=4, STATUS=5, XYZ=6;
    reg [2:0] step, read_count;
    localparam W=$clog2(CLK_HZ/100+1);
    localparam integer RECOVERY=CLK_HZ/100, POLL=CLK_HZ/500, SAMPLE=CLK_HZ/200;
    reg [W-1:0] delay_count;
    reg pending;
    reg [7:0] addr, value;
    wire [47:0] bytes;
    wire done, error;
    // 加速度计优先。空档可启动一笔 EEPROM 读写，直到 STOP 才归还总线。
    reg storage;
    wire bus_done,bus_busy;
    wire available=rst_n && !pending && !bus_busy && !bus_done;
    wire launch = available && delay_count==0;
    wire service = available && delay_count!=0 && mem_req;
    assign done=bus_done && !storage;
    assign mem_done=bus_done && storage;
    assign mem_error=error;
    assign mem_in=bytes[7:0];
    always @(posedge clk) begin
        if (!rst_n || bus_done) storage<=0;
        else if (service) storage<=1;
    end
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

    reg [7:0] bus_addr,bus_value;
    reg [2:0] bus_length;
    reg bus_read;
    always @* begin
        bus_addr=addr;
        bus_value=value;
        bus_length=read_count;
        bus_read=read_op;
        if (service) begin
            bus_addr=mem_addr;
            bus_value=mem_out;
            bus_length=1;
            bus_read=!mem_write;
        end
    end
    i2c_master #(.CLK_HZ(CLK_HZ), .I2C_HZ(I2C_HZ), .ADDR(ADDR)) bus(
        .clk(clk), .rst_n(rst_n), .start(launch || service), .rd(bus_read), .eeprom(service),
        .reg_addr(bus_addr), .wr_data(bus_value), .length(bus_length),
        .scl(scl), .sda(sda), .busy(bus_busy), .done(bus_done), .error(error), .data(bytes)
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
            delay_count <= RECOVERY[W-1:0];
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
                    delay_count <= RECOVERY[W-1:0];
                end else case (step)
                    ID:      step <= STANDBY;
                    STANDBY: step <= FORMAT;
                    FORMAT:  step <= RATE;
                    RATE:    step <= RUN;
                    RUN: begin
                        ready <= 1;
                        step <= STATUS;
                        delay_count <= RECOVERY[W-1:0];
                    end
                    STATUS: begin
                        if (bytes[7]) step <= XYZ;
                        else delay_count <= POLL[W-1:0];
                    end
                    XYZ: begin
                        // 总线驱动将先收到的低字节放低位，三轴同时提交。
                        raw_x <= bytes[15:0];
                        raw_y <= bytes[31:16];
                        raw_z <= bytes[47:32];
                        raw_valid <= 1;
                        fault <= 0;
                        step <= STATUS;
                        delay_count <= SAMPLE[W-1:0];
                    end
                    default: step <= ID;
                endcase
            end
        end
    end
endmodule
