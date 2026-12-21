`timescale 1ns/1ps
// 单主机 I2C 寄存器读写。空闲时给 start 一个周期的脉冲。
// 写操作传一个字节。读操作连续收 1 到 6 字节，先收到的字节放低位。
module i2c_master #(
    parameter integer CLK_HZ=12000000, I2C_HZ=100000,
    parameter [6:0] ADDR=7'h53
)(
    input clk, rst_n, start, rd, eeprom,
    input [7:0] reg_addr, wr_data,
    input [2:0] length,
    inout scl, sda,
    output reg busy, done, error,
    output reg [47:0] data
);
    // 每个总线位分四拍，每拍至少留四个系统时钟给输入同步器。
    localparam integer DIV = (CLK_HZ + 4*I2C_HZ - 1) / (4*I2C_HZ);
    localparam IDLE=0, START=1, TX=2, ACK=3, RESTART=4, RX=5, REPLY=6, STOP=7;
    localparam WRITE_ADDR=0, REGISTER=1, READ_ADDR=2, WRITE_DATA=3;

    reg [2:0] state, bit_no, byte_no, byte_count;
    reg [1:0] phase, stage;
    reg [7:0] shift, pointer, payload;
    reg read_op;
    reg [6:0] device,selected;
    always @* begin
        selected=ADDR;
        if (eeprom) selected=7'h50;
    end
    wire last_byte = byte_no + 3'd1 == byte_count;

    // 1. 开漏引脚。bufif1 的第三个参数为 1 时拉低，否则释放到外部上拉。
    reg scl_low, sda_low;
    bufif1 clock_pin(scl, 1'b0, scl_low);
    bufif1 data_pin(sda, 1'b0, sda_low);

    reg [1:0] scl_sync, sda_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_sync <= 2'b11;
            sda_sync <= 2'b11;
        end else begin
            scl_sync <= {scl_sync[0], scl};
            sda_sync <= {sda_sync[0], sda};
        end
    end

    // 2. 每到四分之一位推进一次。总线被占用或从机拉低 SCL 时暂停。
    reg [$clog2(DIV)-1:0] timer;
    reg [$clog2(CLK_HZ/1000+1)-1:0] stretch;
    wire bus_occupied = state==START && phase==0 && !sda_sync[1];
    wire waiting = !scl_low && (!scl_sync[1] || bus_occupied);
    wire quarter_end = timer == DIV - 1;
    wire advance = busy && quarter_end && !waiting;
    wire timeout = busy && quarter_end && waiting && stretch >= CLK_HZ/1000;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timer <= 0;
            stretch <= 0;
            phase <= 0;
        end else if (!busy || timeout) begin
            timer <= 0;
            stretch <= 0;
            phase <= 0;
        end else if (!quarter_end) begin
            timer <= timer + 1'b1;
        end else if (waiting) begin
            stretch <= stretch + 1'b1;
        end else begin
            timer <= 0;
            stretch <= 0;
            phase <= phase + 1'b1;
        end
    end

    // 3. 只控制引脚。第 0 拍准备数据，1 拍放开时钟，2 拍采样，3 拍拉低时钟。
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_low <= 0;
            sda_low <= 0;
        end else if (timeout) begin
            scl_low <= 0;
            sda_low <= 0;
        end else if (advance) begin
            case (phase)
                0: case (state)
                    TX:      sda_low <= !shift[bit_no];
                    REPLY:   sda_low <= !last_byte;
                    STOP:    sda_low <= 1;
                    default: sda_low <= 0;
                endcase
                1: scl_low <= 0;
                2: begin
                    if (state==START || state==RESTART) sda_low <= 1;
                    if (state==STOP) sda_low <= 0;
                end
                3: scl_low <= state != STOP;
            endcase
        end
    end

    // 4. 寄存器事务。读写都先发写地址和寄存器号，只有读操作需要重复起始。
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            busy <= 0;
            done <= 0;
            error <= 0;
            data <= 0;
        end else begin
            done <= 0;
            if (state==IDLE && start) begin
                error <= 0;
                data <= 0;
                byte_no <= 0;
                byte_count <= length;
                bit_no <= 7;
                pointer <= reg_addr;
                payload <= wr_data;
                read_op <= rd;
                stage <= WRITE_ADDR;
                device <= selected;
                shift <= {selected,1'b0};
                if (rd && (length==0 || length>6)) begin
                    done <= 1;
                    error <= 1;
                end else begin
                    busy <= 1;
                    state <= START;
                end
            end else if (timeout) begin
                error <= 1;
                busy <= 0;
                done <= 1;
                state <= IDLE;
            end else if (advance && phase==2) begin
                if (state==ACK && sda_sync[1]) error <= 1;
                if (state==RX) shift[bit_no] <= sda_sync[1];
            end else if (advance && phase==3) begin
                case (state)
                    START, RESTART: state <= TX;
                    TX, RX: begin
                        if (bit_no != 0) begin
                            bit_no <= bit_no - 1'b1;
                        end else begin
                            bit_no <= 7;
                            if (state==TX) begin
                                state <= ACK;
                            end else begin
                                data[byte_no*8 +: 8] <= shift;
                                state <= REPLY;
                            end
                        end
                    end
                    ACK: begin
                        if (error) state <= STOP;
                        else case (stage)
                            WRITE_ADDR: begin
                                shift <= pointer;
                                stage <= REGISTER;
                                state <= TX;
                            end
                            REGISTER: begin
                                if (read_op) begin
                                    shift <= {device,1'b1};
                                    stage <= READ_ADDR;
                                    state <= RESTART;
                                end else begin
                                    shift <= payload;
                                    stage <= WRITE_DATA;
                                    state <= TX;
                                end
                            end
                            READ_ADDR: state <= RX;
                            WRITE_DATA: state <= STOP;
                        endcase
                    end
                    REPLY: begin
                        if (last_byte) state <= STOP;
                        else begin
                            byte_no <= byte_no + 1'b1;
                            state <= RX;
                        end
                    end
                    STOP: begin
                        state <= IDLE;
                        busy <= 0;
                        done <= 1;
                        if (!sda_sync[1]) error <= 1;
                    end
                    default: state <= STOP;
                endcase
            end
        end
    end
endmodule
