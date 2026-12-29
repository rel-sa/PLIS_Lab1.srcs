module FR_UART_FREQ_DIV #(
    parameter  DIV = 651 // 10^8 / (19200 * 8) = 651
)(
    input      RST,
    input      CLK,
    output reg UART_CE
);

localparam CNT_W = $clog2(DIV);

reg [CNT_W - 1:0] CNT;

always @(posedge CLK, posedge RST)
    if (RST) begin
        CNT     <= 0;
        UART_CE <= 0;
    end else begin
        CNT     <= (CNT + 1 == DIV) ? 0 : CNT + 1'b1;
        UART_CE <= (CNT + 1 == DIV) ? 1 : 0         ;
    end
        
endmodule
