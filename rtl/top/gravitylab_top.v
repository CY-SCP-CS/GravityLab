`timescale 1ns/1ps
// Common boundary for the two board wrappers. A inputs are synchronous to clk.
module gravitylab_top #(parameter integer STEP_CYCLES=120000)(
    input clk,rst, input [3:0] keys,
    input signed [19:0] gx,gy, input sensor_valid,calib_busy,calib_done,
    output calib_req,calibrating,mode, output [1:0] selection,
    output reg [8:0] ball_x, output reg [7:0] ball_y,
    output [7:0] earth_y,mars_y,moon_y,
    output [2:0] landed, output reg [15:0] steps, output hit,
    output [23:0] scores, output reg started, output reg signed [19:0] vx,vy,
    output maze,won,trapped, output [31:0] maze_digits,
    input [63:0] walls, input [1:0] friction, input [3:0] commands,
    input left,right,hold,editing,
    output [1:0] playback,output [7:0] offset,output assisted,impact,
    input sandbox, input [6:0] spawn, input [11:0] cfg, input [2:0] gravity,
    output [6:0] addr_a,addr_b, input [2:0] tile_a,tile_b,
    input [6:0] anchor, input anchored,tie,cut, output attached,
    input next_trial, output reg [1:0] trial_kind
);
    wire reset_ball,start_trial,physics_tick;
    wire signed [19:0] x,y,live_vx,live_vy;
    wire [15:0] earth_steps,mars_steps,moon_steps;
    wire hit_right;
    wire scene_active=maze || sandbox;
    // K3 在沙箱只返回实时页，不能同时跨入对比实验。
    wire [3:0] menu_keys={keys[3],keys[2] && !sandbox,keys[1:0]};
    lab_ctrl #(.STEP_CYCLES(STEP_CYCLES)) ctrl(
        .clk(clk),.rst(rst),.keys(menu_keys),.calib_busy(calib_busy),.calib_done(calib_done),
        .calib_req(calib_req),.calibrating(calibrating),.mode(mode),.maze(maze),.selection(selection),
        .reset_ball(reset_ball),.start_trial(start_trial),.physics_tick(physics_tick));

    // Flush stale acceleration during calibration. Accept a fresh sample on done.
    wire clear_input = calib_req || (calibrating && !calib_done);
    // 清除校准前缓存的倾角，保持物理模块独立于校准协议。
    reg signed [19:0] input_x, input_y;
    always @* begin
        input_x = gx;
        input_y = gy;
        if (clear_input) begin
            input_x = 0;
            input_y = 0;
        end
    end
    // 复用下方输出选择器：只把当前模式的寄存器速度反馈到共享计算单元。
    wire signed [12:0] updated_x, updated_y;
    wire tilted;
    // 重力按月球/火星/地球比例量化为 Q8 像素/步²，并非落体计时标尺。
    reg signed [6:0] down;
    always @* case (gravity)
        2: down=8;
        3: down=18;
        4: down=48;
        default: down=0;
    endcase
    reg [4:0] box_loss;
    always @* begin
        case(cfg[5:4])
            0: box_loss=0;
            1: box_loss=4;
            2: box_loss=8;
            default: box_loss=16;
        endcase
        if (tile_a==2) box_loss=0;
        if (tile_a==3) box_loss=28;
    end
    motion_velocity velocity(
        .clk(clk), .rst(rst), .sensor_valid(sensor_valid || clear_input),
        .maze(scene_active), .friction(friction), .gx(input_x), .gy(input_y),
        .vx(vx[12:0]), .vy(vy[12:0]), .updated_x(updated_x), .updated_y(updated_y),
        .tilted(tilted),.sandbox(sandbox),.fixed_gravity(gravity!=0),.down(down),.box_loss(box_loss)
    );
    // K9 只切换当前实验并回到待起跑；K3 退出后恢复自由落体。
    wire change_trial=mode && next_trial && !keys[2];
    always @(posedge clk) begin
        if (rst || !mode || keys[2]) trial_kind<=0;
        else if (change_trial) trial_kind<=trial_kind+1'b1;
    end
    gravity_b #(.STEP_CYCLES(STEP_CYCLES)) engine(
        .clk(clk),.rst(rst || change_trial),.mode(mode),.kind(trial_kind),.reset_ball(reset_ball || scene_active),
        .start_trial(start_trial),.physics_tick(physics_tick),
        .updated_x(updated_x), .updated_y(updated_y),
        .x(x),.y(y),.vx(live_vx),.vy(live_vy),.hit(hit),.hit_right(hit_right),
        .earth_y(earth_y),.mars_y(mars_y),.moon_y(moon_y),
        .earth_steps(earth_steps),.mars_steps(mars_steps),.moon_steps(moon_steps),
        .earth_done(landed[0]),.mars_done(landed[1]),.moon_done(landed[2]));
    // 每组最多 254 步，低 8 位足够。LCD 使用三组实际计数。
    assign scores = {moon_steps[7:0],mars_steps[7:0],earth_steps[7:0]};
    always @(posedge clk) begin
        if (rst || !mode || change_trial) started <= 0;
        else if (start_trial) started <= 1;
    end

    wire [8:0] maze_x;
    wire [7:0] maze_y;
    wire signed [11:0] maze_vx,maze_vy;
    wire clear_scene=rst || !scene_active || reset_ball || editing;
    // 时标只改变沙箱的步进使能，不切换全局时钟或落体的采样周期。
    reg [1:0] divider;
    always @(posedge clk)
        if (clear_scene) divider<=0;
        else if (physics_tick && playback==0) divider<=divider+1'b1;
    wire fast_tick;
    tick_gen #(.PERIOD(STEP_CYCLES/2)) fast(
        .clk(clk),.restart(clear_scene || calibrating || calib_req || cfg[11:10]!=3),.tick(fast_tick));
    wire scene_tick=!sandbox ? physics_tick : cfg[11:10]==3 ? fast_tick :
                    physics_tick && (cfg[11] || (cfg[10] ? divider[0] : &divider));
    maze_game challenge(
        .anchor(anchor),.anchored(anchored),.tie(tie),.cut(cut),.attached(attached),
        .sandbox(sandbox),.spawn(spawn),.cfg(cfg),.addr_a(addr_a),.addr_b(addr_b),
        .tile_a(tile_a),.tile_b(tile_b),
        .clk(clk), .clear(clear_scene), .step(scene_tick),
        .walls(walls),.tilted(tilted),.commands(commands),.left(left),.right(right),
        .hold(hold),.playback(playback),.offset(offset),.assisted(assisted),.impact(impact),
        .level(selection), .updated_x(updated_x[11:0]), .updated_y(updated_y[11:0]),
        .ball_x(maze_x), .ball_y(maze_y), .vx(maze_vx), .vy(maze_vy),
        .digits(maze_digits), .won(won), .trapped(trapped)
    );
    always @* begin
        ball_x=x[16:8];
        ball_y=y[15:8];
        vx=live_vx;
        vy=live_vy;
        if (scene_active) begin
            ball_x=maze_x;
            ball_y=maze_y;
            vx={{8{maze_vx[11]}},maze_vx};
            vy={{8{maze_vy[11]}},maze_vy};
        end
    end
    always @* begin
        case (selection)
            0: steps = earth_steps;
            1: steps = mars_steps;
            default: steps = moon_steps;
        endcase
    end
endmodule
