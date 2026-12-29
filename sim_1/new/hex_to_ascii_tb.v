`timescale 1ns / 1ps

module hex_to_ascii_tb();

reg  [3:0] HEX;
wire [7:0] ASCII;
reg clk;

initial clk = 0;
always #5 clk = ~clk;

FR_DC_HEX_ASCII dut (
    .HEX(HEX),
    .ASCII(ASCII)
);

always @(posedge clk)
    HEX <= {$random()} % (1 << 4);

endmodule
