module FR_FREQ_DIV_1KHz #(
    parameter  DIV = 100000
)(
    input      RST,
    input      CLK,
    output reg CE_1KHz
);

localparam CNT_W = $clog2(DIV);

reg [CNT_W - 1:0] CNT;

always @(posedge CLK, posedge RST)
    if (RST) begin
        CNT     <= 0;
        CE_1KHz <= 0;
    end else begin
        CNT     <= (CNT + 1 == DIV) ? 0 : CNT + 1'b1;
        CE_1KHz <= (CNT + 1 == DIV) ? 1 : 0         ;
    end
        
endmodule
