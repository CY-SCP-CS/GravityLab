`timescale 1ns/1ps
// 指令从高字节开始发送，左侧补零由发送器跳过。
// 老版 AT 使用 _CUR，其他版本在收到 ERROR 后改用普通命令。
module esp_commands(
    input [3:0] command,
    input [2:0] client,
    input [5:0] position,
    output [7:0] data
);
    localparam CRLF = 16'h0d0a;
    localparam AP = {"=",8'h22,"GravityLab-08",8'h22,",",8'h22,"GL8n7Q4m29",8'h22,",6,3,1"};
    reg [447:0] line;
    always @* begin
        case (command)
            0: line = {"AT+RST",CRLF};
            1: line = {"ATE0",CRLF};
            2: line = {"AT+SYSSTORE=0",CRLF};
            3: line = {"AT+CWMODE_CUR=2",CRLF};
            4: line = {"AT+CWMODE=2",CRLF};
            5: line = {"AT+CWSAP_CUR",AP,CRLF};
            6: line = {"AT+CWSAP",AP,CRLF};
            7: line = {"AT+CIPMODE=0",CRLF};
            8: line = {"AT+CIPMUX=1",CRLF};
            9: line = {"AT+CIPSERVER=1,8765",CRLF};
            default: line = {"AT+CIPSEND=",5'b00110,client,",22",CRLF};
        endcase
    end
    assign data = line[position*8+:8];
endmodule
