`timescale 1ns / 1ps

module ascii_to_hex_tb();

wire [3:0] HEX;
reg  [7:0] ASCII;
wire       HEX_FLG;
reg clk;

initial clk = 0;
always #5 clk = ~clk;

FR_DC_ASCII_HEX dut (
    .ASCII(ASCII),
    .HEX(HEX),
    .HEX_FLG(HEX_FLG)
);

always @(posedge clk)
    ASCII <= {$random()} % (1 << 8);

endmodule
