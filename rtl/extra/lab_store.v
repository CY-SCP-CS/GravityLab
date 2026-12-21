`timescale 1ns/1ps
// 本地镜像：一张 60 格墙图，每关前三名用 5 位 BCD 记录百分秒。
// 仅首次进入迷宫时读取。只有按下实体 K16 才发写请求，写完最后提交标志。
// EEPROM 0x80..BF 成绩，C0..C7 墙图，C8 校验，C9 有效标志。
module lab_store #(parameter integer WRITE_WAIT=144000)(
    input clk,rst,maze,save,edit_cell,
    input [5:0] cursor,
    input [1:0] level,rank_no,
    input finish,
    input [19:0] elapsed,
    output reg [63:0] walls,
    output [19:0] best,
    output busy,output reg failed,stored,
    output request,writing,
    output [7:0] address,
    output reg [7:0] wr_data,
    input ack,error,
    input [7:0] rd_data
);
    localparam IDLE=0, START=1, TRANSFER=2, DELAY=3, ZERO=4,
               SCORE_READ=5, COMPARE=6, ERASE=7, LOAD=8;
    reg [3:0] state;
    reg loaded,saving,commit_tag;
    reg [6:0] pos;
    reg [17:0] wait_time;
    reg [7:0] checksum;
    reg [19:0] incoming,candidate;
    reg [3:0] index;
    reg [19:0] table_ram [0:15];
    reg [19:0] item;
    reg [3:0] slot;
    reg [19:0] value;
    reg put;
    wire [5:0] bit_addr={pos[2:0],3'b000};
    // 拒绝含非法十进制数位的旧数据，避免界面收到无法显示的成绩。
    wire invalid_bcd=pos<64 && (rd_data[7:4]>9 || rd_data[3:0]>9);
    wire shift_down=item==0 || candidate<item;
    assign request=state==TRANSFER;
    assign writing=saving;
    assign address={1'b1,pos};
    assign busy=state!=IDLE;
    assign best=item;

    // 分时使用一个同步 RAM 端口，空闲时持续读取当前名次。
    always @* begin
        slot=index;
        put=0;
        value=0;
        case(state)
            IDLE: slot={level,rank_no-1'b1};
            ZERO,ERASE: put=1;
            LOAD,START,TRANSFER: begin
                slot=pos[5:2];
                if (state==LOAD && pos<64 && pos[1:0]==2) begin
                    put=1;
                    value=incoming;
                end
            end
            COMPARE: if (shift_down) begin
                put=1;
                value=candidate;
            end
            default: put=0;
        endcase
    end
    always @(posedge clk) begin
        if (put) table_ram[slot]<=value;
        item<=table_ram[slot];
    end
    always @* begin
        case(pos[1:0])
            0: wr_data=item[7:0];
            1: wr_data=item[15:8];
            2: wr_data={4'd0,item[19:16]};
            default: wr_data=0;
        endcase
        if (pos>=64) wr_data=walls[bit_addr+:8];
        if (pos==72) wr_data=checksum;
        if (pos==73) begin
            wr_data=0;
            if (commit_tag) wr_data=8'hd5;
        end
    end

    always @(posedge clk) begin
        if (rst) begin
            state<=ZERO;
            index<=0;
            walls<=0;
            loaded<=0;
            saving<=0;
            failed<=0;
            stored<=0;
            commit_tag<=0;
            pos<=0;
            checksum<=0;
            wait_time<=0;
            incoming<=0;
            candidate<=0;
        end else case(state)
            ZERO: begin
                walls<=0;
                index<=index+1'b1;
                if (index==15) state<=IDLE;
            end
            IDLE: begin
                if (maze && !loaded) begin
                    loaded<=1;
                    saving<=0;
                    pos<=73;
                    checksum<=0;
                    state<=START;
                end else if (edit_cell && cursor>0 && cursor<59) begin
                    walls[cursor]<=!walls[cursor];
                    index<=12;
                    state<=ERASE;
                    stored<=0;
                end else if (finish && elapsed!=0) begin
                    index<={level,2'b00};
                    candidate<=elapsed;
                    state<=SCORE_READ;
                end else if (maze && save) begin
                    saving<=1;
                    pos<=73;
                    checksum<=0;
                    commit_tag<=0;
                    failed<=0;
                    stored<=0;
                    state<=START;
                end
            end
            ERASE: begin
                if (index==14) state<=IDLE;
                index<=index+1'b1;
            end
            SCORE_READ: state<=COMPARE;
            COMPARE: begin
                if (shift_down) begin
                    candidate<=item;
                    stored<=0;
                end
                index<=index+1'b1;
                if (index[1:0]==2 || (shift_down && item==0)) state<=IDLE;
                else state<=SCORE_READ;
            end
            START: state<=TRANSFER;
            TRANSFER: if (ack) begin
                if (error || (!saving && invalid_bcd)) begin
                    saving<=0;
                    failed<=1;
                    state<=IDLE;
                    if (!saving) begin
                        state<=ZERO;
                        index<=0;
                    end
                end else if (saving) begin
                    if (pos<72) checksum<=checksum ^ wr_data;
                    wait_time<=WRITE_WAIT[17:0];
                    state<=DELAY;
                end else if (pos==73) begin
                    if (rd_data==8'hd5) begin
                        pos<=0;
                        state<=START;
                    end else state<=IDLE;
                end else if (pos==72) begin
                    if (rd_data!=checksum) begin
                        failed<=1;
                        index<=0;
                        state<=ZERO;
                    end else begin
                        stored<=1;
                        state<=IDLE;
                    end
                end else begin
                    checksum<=checksum ^ rd_data;
                    if (pos>=64) walls[bit_addr+:8]<=rd_data;
                    else case(pos[1:0])
                        0: incoming[7:0]<=rd_data;
                        1: incoming[15:8]<=rd_data;
                        2: incoming[19:16]<=rd_data[3:0];
                        default: incoming<=0;
                    endcase
                    state<=LOAD;
                end
            end
            LOAD: begin pos<=pos+1'b1; state<=START; end
            DELAY: begin
                if (wait_time!=0) wait_time<=wait_time-1'b1;
                else if (pos==73 && commit_tag) begin
                    state<=IDLE;
                    stored<=1;
                    saving<=0;
                end else begin
                    state<=START;
                    if (pos==73) pos<=0;
                    else pos<=pos+1'b1;
                    if (pos==72) commit_tag<=1;
                end
            end
            default: state<=IDLE;
        endcase
    end
endmodule
