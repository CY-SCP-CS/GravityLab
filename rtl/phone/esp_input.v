`timescale 1ns/1ps
// 把 AT 应答与 +IPD,连接号,长度:数据 分开。二进制内容不会触发 AT 状态机。
module esp_input(
    input clk, rst, valid,
    input [7:0] data,
    output payload, ok, error, prompt, reboot,
    output reg [2:0] client
);
    reg [39:0] history;
    wire [39:0] tail = {history[31:0],data};
    reg [12:0] remaining;
    reg [1:0] header;
    reg [19:0] gap;
    localparam IDLE=0, ID=1, COMMA=2, LENGTH=3;
    assign payload = valid && remaining!=0 && header==IDLE;
    wire reply = valid && remaining==0 && header==IDLE;
    assign ok = reply && tail[31:0]=={"OK",16'h0d0a};
    assign error = reply && (tail=="ERROR" || tail[31:0]=="FAIL" || tail[31:0]=="busy");
    assign prompt = reply && data==">";
    assign reboot = reply && tail=="ready";

    always @(posedge clk) begin
        if (rst || &gap) begin
            history <= 0;
            remaining <= 0;
            header <= IDLE;
            gap <= 0;
            client <= 0;
        end else if (!valid) gap <= gap+1'b1;
        else begin
            gap <= 0;
            if (payload) begin
                history <= 0;
                remaining <= remaining-1'b1;
            end else begin
                history <= tail;
                case (header)
                    IDLE: if (tail=="+IPD,") header <= ID;
                    ID: begin
                        client <= data[2:0];
                        if (data>="0" && data<="4") header <= COMMA;
                        else header <= IDLE;
                    end
                    COMMA: begin
                        if (data==",") header <= LENGTH;
                        else header <= IDLE;
                    end
                    LENGTH: begin
                        if (data==":") header <= IDLE;
                        else if (data>="0" && data<="9" && remaining<=818)
                            remaining <= remaining*13'd10 + {9'b0,data[3:0]};
                        else begin
                            remaining <= 0;
                            header <= IDLE;
                        end
                    end
                endcase
            end
        end
    end
endmodule
