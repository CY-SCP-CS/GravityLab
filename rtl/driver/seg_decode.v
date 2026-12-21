`timescale 1ns/1ps
module seg_decode(input [3:0] digit,output reg [6:0] abc);
    // {g,f,e,d,c,b,a}, active high
    always @* case (digit)
        0: abc=7'h3f; 1: abc=7'h06; 2: abc=7'h5b; 3: abc=7'h4f;
        4: abc=7'h66; 5: abc=7'h6d; 6: abc=7'h7d; 7: abc=7'h07;
        8: abc=7'h7f; 9: abc=7'h6f; default: abc=0;
    endcase
endmodule
