`timescale 1ns/1ps
// 串口、AT 协议、遥控帧和回传帧的边界。所有多字节数低字节在前。
module phone_link #(
    parameter [7:0] DIV=8'd104,
    parameter [25:0] BOOT=26'd24000000, TIMEOUT=26'd36000000,
    parameter integer EXPIRE=6000000
)(
    input clk, rst, rx,
    output tx,
    output active,
    output [3:0] keys,
    output signed [7:0] ax, ay,
    input mode, started, phone, demo, offline, calibrating,
    input [3:0] status,
    input [8:0] x,
    input [7:0] y,
    input signed [19:0] gx, gy, vx, vy,
    input [7:0] earth, mars, moon,
    input [23:0] scores,
    input [1:0] selection,
    input [2:0] landed,
    input maze, input [31:0] maze_digits,
    input [63:0] walls,input [7:0] settings,output [3:0] extra_key,
    input sandbox, input [6:0] spawn, input [11:0] cfg, input [15:0] hud,
    output [6:0] addr_phone, input [2:0] tile_phone,
    input [1:0] trial_kind, input [6:0] anchor, input anchored,attached
);
    wire ready, sending, valid, payload, ok, error, prompt, reboot, request, online;
    wire [7:0] outgoing, incoming, serial;
    wire [2:0] client, owner;
    wifi_uart #(.DIV(DIV)) uart(clk,rst,rx,sending,outgoing,tx,ready,valid,incoming);
    esp_input parser(clk,rst,valid,incoming,payload,ok,error,prompt,reboot,client);
    phone_decode #(.EXPIRE(EXPIRE)) decoder(
        clk,rst || !online,payload,incoming,client,request,active,owner,serial,keys,ax,ay,extra_key
    );

    // 仅限制图表字段，物理引擎仍使用原始 20 位加速度。
    function [7:0] graph;
        input signed [19:0] value;
        begin
            if (value>127) graph=127;
            else if (value< -127) graph=-8'sd127;
            else graph=value[7:0];
        end
    endfunction
    // 迷宫期间复用三球数据区，保持总长 22 字节。
    reg [47:0] detail;
    always @* begin
        detail={scores,moon,mars,earth};
        if (maze) detail={settings,walls[serial[2:0]*8+:8],maze_digits};
    end
    // 每个请求读取半行。同步 RAM 先给地址，再等一拍，依次收五格。
    // 在 ESP 返回发送提示符前完成，不占用碰撞检测或 LCD 的读口。
    reg [3:0] column;
    reg [2:0] remaining;
    reg [14:0] cells;
    assign addr_phone={serial[3:1],column};
    always @(posedge clk) begin
        if (rst) begin
            column<=0;
            remaining<=0;
            cells<=0;
        end else if (request) begin
            column<=0;
            if (serial[0]) column<=5;
            remaining<=6;
        end else if (remaining!=0) begin
            remaining<=remaining-1'b1;
            column<=column+1'b1;
            if (remaining<=5) cells<={tile_phone,cells[14:3]};
        end
    end

    wire [7:0] flags = {sandbox,maze,calibrating,offline,demo,phone,started,mode};
    // 速度在沙箱内只有 12 位。两组高四位合为连接标志和锚点地址。
    // 0xff 表示没有锚点，合法地址的行列范围分别为 0..5 和 0..9。
    reg [7:0] rope;
    always @* begin
        rope=8'hff;
        if (anchored) rope={attached,anchor};
    end
    reg [167:0] snapshot;
    always @* begin
        snapshot = {
        3'b0,selection,landed,detail,
        vy[15:0],vx[15:0],graph(gy),graph(gx),y,7'b0,x,
        4'b0,status,flags,serial,"L","G"
        };
        // 实验不使用倾角。旧版 graph 的值域不含 -128，故用 0x80 标记新格式。
        if (mode) begin
            snapshot[8*8+:8]={6'd0,trial_kind};
            snapshot[9*8+:8]=8'h80;
        end
        if (sandbox) begin
            // 沙箱没有迷宫的摩擦选择键，借该位标记绳索扩展。
            snapshot[4*8+:8]={cfg[11:8],settings[3:1],1'b1};
            snapshot[11*8+4+:4]=rope[7:4];
            snapshot[13*8+4+:4]=rope[3:0];
            snapshot[6*8+:8]={spawn,x[8]};
            snapshot[8*8+:16]=hud;
            snapshot[14*8+:32]=maze_digits;
            snapshot[18*8+:16]={1'b0,cells};
            snapshot[20*8+:8]=cfg[7:0];
        end
    end
    esp_server #(.BOOT(BOOT),.TIMEOUT(TIMEOUT)) server(
        clk,rst,ok,error,prompt,reboot,request,ready,owner,snapshot,sending,outgoing,online
    );
endmodule

