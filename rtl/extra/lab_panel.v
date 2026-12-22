`timescale 1ns/1ps
// 共用旋钮。普通状态调物理参数，回溯状态定位，编辑时选择格子。
module lab_panel(
    input clk,rst,maze,mode,won,assisted,
    input [1:0] level,playback,
    input [15:0] press,
    input a,b,button_n,
    input [31:0] digits,
    input signed [19:0] vx,vy,
    input [8:0] x,input [7:0] y,
    output sync_n,sclk,sdi,
    output [63:0] walls,
    output reg [1:0] gain,friction,ranking,
    output editing,output reg mute,
    input [6:0] addr_phone, output [2:0] tile_phone,
    input calibrating, input [6:0] addr_a,addr_b,addr_lcd,
    output [2:0] tile_a,tile_b,tile_lcd,gravity,
    output sandbox,output [11:0] cfg,output [6:0] spawn,output [15:0] hud,
    output tile_changed,output [6:0] anchor,output anchored,
    output left,right,hold,redraw,
    output [8:0] pointer_x,output [7:0] pointer_y,
    output [19:0] best,
    output [3:0] notice,
    output [7:0] settings,
    output reg [7:0] lamps, output show_lamps,
    output mem_req,mem_write,output [7:0] mem_addr,mem_out,
    input mem_done,mem_error,input [7:0] mem_in
);
    reg [11:0] divider;
    always @(posedge clk) begin
        if (rst) divider<=0;
        else divider<=divider+1'b1;
    end
    wire cw,ccw,click;
    dial_input dial(clk,rst,&divider,a,b,button_n,ccw,cw,click);
    reg [1:0] channel;
    wave_out analog(clk,rst,&divider,channel,vx,vy,x,y,sync_n,sclk,sdi);
    assign left=ccw || press[9];
    assign right=cw || press[10];
    reg drag_mode,was_won;
    reg [3:0] column;
    reg [2:0] row;
    wire [5:0] cursor=row*6'd10+{2'b0,column};
    assign pointer_x={column,5'd16};
    assign pointer_y={row,5'd0}+8'd40;
    wire busy,failed,stored;
    reg maze_editing;
    wire box_editing,adjusting,clearing;
    wire [6:0] box_cursor={row,column};
    wire [2:0] material;
    assign editing=maze_editing || box_editing;
    sandbox_control box(
        .anchor(anchor),.anchored(anchored),
        .clk(clk),.rst(rst),.mode(mode),.maze(maze),.busy(busy || clearing),
        .calibrating(calibrating),.click(click),.left(left),.right(right),
        .press(press),.cursor(box_cursor),.playback(playback),.sandbox(sandbox),
        .editing(box_editing),.adjusting(adjusting),.spawn(spawn),.gravity(gravity),
        .cfg(cfg),.hud(hud),.write_cell(tile_changed),.material(material));
    sandbox_map world(clk,rst,tile_changed,box_cursor,material,addr_a,addr_b,addr_lcd,
                      tile_a,tile_b,tile_lcd,clearing,addr_phone,tile_phone);
    wire editor_key=press[8] && level==3 && maze && !busy;
    wire dirty=maze_editing && (click || press[6]) && !busy;
    wire finish=maze && won && !was_won && !assisted;
    assign hold=editing || ranking!=0 || busy;
    assign settings={gain,friction,channel,mute,drag_mode};
    lab_store memory(
        .clk(clk),.rst(rst),.maze(maze),.save(press[15] && maze),.edit_cell(dirty),
        .cursor(cursor),.level(level),.rank_no(ranking),.finish(finish),
        .elapsed(digits[19:0]),.walls(walls),.best(best),.busy(busy),
        .failed(failed),.stored(stored),.request(mem_req),.writing(mem_write),
        .address(mem_addr),.wr_data(mem_out),.ack(mem_done),.error(mem_error),.rd_data(mem_in)
    );
    reg [11:0] duration;
    reg [1:0] display_kind;
    reg was_busy;
    // 加载或写入结束后刷新整张图，避免在读取时切到第四关留下残影。
    assign redraw=dirty || (was_busy && !busy && level==3 && maze);
    wire hint=duration!=0;
    wire adjust=!sandbox && !mode && !hold && playback==0;
    function [1:0] turn;
        input [1:0] old;
        input inc;
        begin
            turn=old;
            if (inc && old<3) turn=old+1'b1;
            if (!inc && old>0) turn=old-1'b1;
        end
    endfunction
    always @(posedge clk) begin
        was_won<=won;
        was_busy<=busy;
        if (rst) begin
            was_won<=0;
            was_busy<=0;
            gain<=1;
            friction<=1;
            drag_mode<=0;
            channel<=0;
            mute<=0;
            maze_editing<=0;
            ranking<=0;
            column<=1;
            row<=0;
            duration<=0;
            display_kind<=0;
        end else begin
            if (&divider && hint) duration<=duration-1'b1;
            if (press[13]) mute<=!mute;
            if (press[12]) begin
                channel<=channel+1'b1;
                display_kind<=2;
                duration<=3000;
            end
            if (adjust && (click || press[14] || left || right)) begin
                duration<=3000;
                display_kind<=0;
                if (maze && (click || press[14])) drag_mode<=!drag_mode;
                if (left || right) begin
                    if (maze && drag_mode) friction<=turn(friction,right);
                    else gain<=turn(gain,right);
                end
            end
            if (was_busy && !busy && (failed || stored)) begin
                duration<=3000;
                display_kind<=3;
            end
            if (!maze || |press[3:0] || (press[15] && !busy)) begin
                maze_editing<=0;
                ranking<=0;
                drag_mode<=0;
            end else if (editor_key) begin
                maze_editing<=!editing;
                ranking<=0;
            end else if (!editing && press[11] && !busy) ranking<=ranking+1'b1;
            if ((box_editing && !adjusting) || (maze_editing && maze && ~|press[3:0] && !press[8] && !press[15])) begin
                if (right) begin
                    if (column==9) begin
                        column<=0;
                        if (row==5) row<=0;
                        else row<=row+1'b1;
                    end else column<=column+1'b1;
                end else if (left) begin
                    if (column==0) begin
                        column<=9;
                        if (row==0) row<=5;
                        else row<=row-1'b1;
                    end else column<=column-1'b1;
                end
            end
        end
    end
    reg [3:0] message;
    always @* begin
        message=13;
        case(playback)
            1: message=0;
            2: message=2;
            3: message=5;
            default: message=13;
        endcase
        if (ranking!=0) message=4'd6+{2'b0,ranking};
        if (editing) message=6;
        if (hint && display_kind==3 && !editing && ranking==0 && playback==0) begin
            message=11;
            if (failed) message=12;
        end
        if (busy && mem_write) message=10;
    end
    assign notice=message;
    assign show_lamps=hint && display_kind!=3;
    always @* begin
        lamps=8'b00000001 << gain;
        if (drag_mode) lamps=8'b00010000 << friction;
        if (display_kind==2) lamps=8'b00010001 << channel;
    end
endmodule
