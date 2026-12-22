`timescale 1ns/1ps
// 沙箱是实时页的子状态。地图和参数跨 K3 保留，但不接入 EEPROM。
module sandbox_control(
    input clk,rst,mode,maze,busy,calibrating,click,left,right,
    input [15:0] press, input [6:0] cursor, input [1:0] playback,
    output reg sandbox,editing,adjusting,
    output reg [6:0] spawn, output reg [2:0] gravity,
    // 每项两位，从低到高：初速 X/Y、摩擦、弹性、阻力、时标。
    output reg [11:0] cfg, output [15:0] hud,
    output write_cell, output [2:0] material
);
    reg [2:0] tool, item;
    wire [1:0] value=cfg[{item,1'b0}+:2];
    wire placing=editing && !adjusting && (press[6] || click);
    // 0 橡皮、1 墙、2 冰、3 泥、4 弹板、5 向右加速、6 起点。
    assign write_cell=placing && !press[2] && !press[8] && !(tool==1 && cursor==spawn);
    assign material=tool==6 ? 3'd0 : tool;
    // LCD 用原迷宫顶栏快照通道同步捕获，未改手机数据包格式。
    assign hud={editing,adjusting,playback,tool,gravity,item,value,calibrating};
    always @(posedge clk) begin
        if (rst) begin
            sandbox<=0;
            editing<=0;
            adjusting<=0;
            spawn<={3'd2,4'd4};
            tool<=1;
            item<=2;
            gravity<=0;
            cfg<={2'd2,2'd0,2'd1,2'd0,2'd0,2'd0};
        end else if (press[2] || mode || maze) begin
            sandbox<=0;
            editing<=0;
            adjusting<=0;
        end else if (press[8] && !busy && !calibrating && !press[0]) begin
            sandbox<=1;
            editing<=!editing;
            adjusting<=0;
        end else if (sandbox) begin
            if (write_cell && tool==6) spawn<=cursor;
            if (press[3]) begin
                if (editing) tool<=tool==6 ? 3'd0 : tool+1'b1;
                else gravity<=gravity==4 ? 3'd0 : gravity+1'b1;
            end
            if (press[11] && editing) adjusting<=!adjusting;
            if (press[14] || (!editing && (click || press[11])) || (adjusting && click)) begin
                item<=item==5 ? 3'd0 : item+1'b1;
                if (editing) adjusting<=1;
            end
            if ((!editing || adjusting) && (left || right))
                cfg[{item,1'b0}+:2]<=value+(right ? 2'd1 : 2'd3);
        end
    end
endmodule

// 三个独立同步读口：LCD、碰撞前沿两角（空闲时 A 读球心材质）。
// 每行按 16 格寻址省去乘法。全局复位后顺序清空，避免用 LE 实现整张图。
module sandbox_map(
    input clk,rst,write_cell, input [6:0] cursor, input [2:0] material,
    input [6:0] addr_a,addr_b,addr_lcd,
    output reg [2:0] tile_a,tile_b,tile_lcd, output clearing
);
    reg [7:0] init_addr;
    assign clearing=!init_addr[7];
    always @(posedge clk)
        if (rst) init_addr<=0;
        else if (clearing) init_addr<=init_addr+1'b1;
    wire [6:0] addr=clearing ? init_addr[6:0] : cursor;
    wire [2:0] data_in=clearing ? 3'd0 : material;
    (* ramstyle = "M9K, no_rw_check" *) reg [2:0] cells_a [0:127];
    (* ramstyle = "M9K, no_rw_check" *) reg [2:0] cells_b [0:127];
    (* ramstyle = "M9K, no_rw_check" *) reg [2:0] cells_lcd [0:127];
    always @(posedge clk) begin
        if (clearing || write_cell) begin
            cells_a[addr]<=data_in;
            cells_b[addr]<=data_in;
            cells_lcd[addr]<=data_in;
        end
        tile_a<=cells_a[addr_a];
        tile_b<=cells_b[addr_b];
        tile_lcd<=cells_lcd[addr_lcd];
    end
endmodule
