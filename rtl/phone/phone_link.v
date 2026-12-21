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
    input [63:0] walls,input [7:0] settings,output [3:0] extra_key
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
    wire [7:0] flags = {1'b0,maze,calibrating,offline,demo,phone,started,mode};
    wire [167:0] snapshot = {
        3'b0,selection,landed,detail,
        vy[15:0],vx[15:0],graph(gy),graph(gx),y,7'b0,x,
        4'b0,status,flags,serial,"L","G"
    };
    esp_server #(.BOOT(BOOT),.TIMEOUT(TIMEOUT)) server(
        clk,rst,ok,error,prompt,reboot,request,ready,owner,snapshot,sending,outgoing,online
    );
endmodule

