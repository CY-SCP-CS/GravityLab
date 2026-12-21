`timescale 1ns/1ps
// 蜂鸣器与短时灯效。事件按优先级抢占，持续触墙不会不断重新触发。
module feedback(
    input clk,rst,mute,hit,trap,win,key_event,
    input [7:0] normal_led,
    output reg [7:0] led_n,
    output beep
);
    reg [2:0] old;
    reg [1:0] sound;
    reg [22:0] count;
    reg tone;
    wire [2:0] rising={win,trap,hit} & ~old;
    always @(posedge clk) begin
        old<={win,trap,hit};
        if (rst) begin
            old<=0;
            sound<=0;
            count<=0;
        end else if (rising[2]) begin
            sound<=3;
            count<=23'd6000000;
        end else if (rising[1]) begin
            sound<=2;
            count<=23'd3600000;
        end else if (count!=0) count<=count-1'b1;
        else if (rising[0]) begin
            sound<=1;
            count<=23'd850000;
        end else if (key_event) begin
            sound<=0;
            count<=23'd300000;
        end
    end
    always @* begin
        tone=count[11];
        led_n=normal_led;
        if (count!=0) begin
            case(sound)
                3: begin
                    if (count[22]) tone=count[13];
                    else if (count[21]) tone=count[12];
                    led_n=~(8'b1 << ~count[22:20]);
                end
                2: begin
                    tone=count[13];
                    if (count[21]) tone=count[12];
                    led_n={8{count[19]}};
                end
                1: begin tone=count[12]; led_n=8'b01111110; end
                default: tone=count[11];
            endcase
        end
    end
    assign beep=!rst && !mute && count!=0 && tone;
endmodule
