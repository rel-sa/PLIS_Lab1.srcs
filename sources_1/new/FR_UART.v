`timescale 1ns / 1ps

module FR_UART(
    input            CLK,
    input            RST,
    input            RXD,
    input            RX_VALID,
    input      [7:0] RX_DATA,
    output reg       TXD,
    output reg       TX_VALID,
    output reg [9:0] TX_DATA,
    output reg       RX_READY
);

localparam IDLE  = 3'b000,
           RSTRB = 3'b001,
           RDT   = 3'b010,
           RPARB = 3'b011,
           RSTB1 = 3'b100,
           RSTB2 = 3'b101,
           WEND  = 3'b110;
           
localparam WCE   = 3'b001, //IDLE уже определён как 0 ранее
           TSTRB = 3'b010,
           TDT   = 3'b011,
           TPARB = 3'b100,
           TSTB1 = 3'b101,
           TSTB2 = 3'b110;

wire       UART_CE;
wire       RXD_RG;
wire       RX_CE;
wire       TX_CE;

reg  [2:0] RX_STATE;
reg  [2:0] TX_STATE;
reg        RXCT_R;
reg        TXCT_R;
reg  [1:0] SYNC;
reg  [2:0] RX_SAMP_CT;
reg  [2:0] TX_SAMP_CT;
reg  [2:0] RX_DATA_CT;
reg  [7:0] DATA;
reg        TX_PAR_BIT_RG;
reg  [2:0] TX_DATA_CT;

FR_UART_FREQ_DIV freq_div (
    .RST    (RST),
    .CLK    (CLK),
    .UART_CE(UART_CE)
);

//----------------------------------
// SYNC
always @(posedge CLK, posedge RST)
    if (RST)
        SYNC <= 2'b11;
    else
        SYNC <= {SYNC[0], RXD};
        
assign RXD_RG = SYNC[1];

//-----------------------------------
// RX_SAMP_CT
always @(posedge CLK, posedge RST)
    if (RST)
        RX_SAMP_CT <= 3'b0;
    else if (RXCT_R)
        RX_SAMP_CT <= 3'b0;
    else if (UART_CE)
        RX_SAMP_CT <= RX_SAMP_CT + 1'b1;

assign RX_CE = UART_CE & (RX_SAMP_CT == 3'b011);

//----------------------------------------
// TX_SAMP_CT
always @(posedge CLK, posedge RST)
    if (RST)
        TX_SAMP_CT <= 3'b0;
    else if (TXCT_R)
        TX_SAMP_CT <= 3'b0;
    else if (UART_CE)
        TX_SAMP_CT <= TX_SAMP_CT + 1'b1;

assign TX_CE = UART_CE & (TX_SAMP_CT == 3'b111);

//-----------------------------------------
// RX_FSM
always @(posedge CLK, posedge RST)
    if (RST) begin
        RX_STATE   <= IDLE;
        TX_VALID   <= 1'b0;
        TX_DATA    <= 10'h000;
        RX_DATA_CT <= 3'b0;
        RXCT_R     <= 1'b1;
    end else
    case(RX_STATE) 
        IDLE: begin
            if (~RXD_RG) begin
                RX_STATE   <= RSTRB;
                TX_VALID   <= 1'b0;
                TX_DATA[9] <= 1'b0;
                RXCT_R     <= 1'b0;
            end else
                TX_VALID   <= 1'b0;
        end
        
        RSTRB: begin
            if (RX_CE)
                if (RXD_RG) begin
                    RX_STATE <= IDLE;
                    RXCT_R   <= 1'b1;
                end else
                    RX_STATE <= RDT;
        end
        
        RDT: begin
            if (RX_CE) begin
                TX_DATA[7:0] <= {RXD_RG, TX_DATA[7:1]};
                RX_DATA_CT   <= RX_DATA_CT + 1'b1;
                if (RX_DATA_CT == 3'h7)
                    RX_STATE <= RPARB;
            end
        end
        
        RPARB: begin
            if (RX_CE) begin
                RX_STATE   <= RSTB1;
                TX_DATA[8] <= RXD_RG ^ (~^TX_DATA[7:0]); // Odd
            end
        end
        
        RSTB1: begin
            if (RX_CE) begin
                RX_STATE   <= RSTB2;
                TX_DATA[9] <= ~RXD_RG;
            end
        end
        
        RSTB2: begin
            if (RX_CE) 
                if (RXD_RG) begin
                    RX_STATE <= IDLE;
                    TX_VALID <= 1'b1;
                    RXCT_R   <= 1'b1;
                end else begin
                    RX_STATE   <= WEND;
                    TX_DATA[9] <= 1'b1;
                end
        end
        
        WEND: begin
            if (RXD_RG) begin
                RX_STATE <= IDLE;
                TX_VALID <= 1'b1;
                RXCT_R   <= 1'b1;
            end
        end
    endcase

//-----------------------------------------
// TX_FSM

always @(posedge CLK, posedge RST)
    if (RST) begin
        TX_STATE      <= IDLE;
        DATA          <= 8'h00;
        TX_PAR_BIT_RG <= 1'b0;
        RX_READY      <= 1'b1;
        TX_DATA_CT    <= 3'b000;
        TXD           <= 1'b1;
        TXCT_R        <= 1'b1;
    end else
    case(TX_STATE)
        IDLE: begin
            if (RX_VALID) begin
                DATA          <=   RX_DATA;
                TX_PAR_BIT_RG <= ~^RX_DATA; // Odd
                RX_READY      <= 1'b0;
                if (UART_CE) begin
                    TX_STATE <= TSTRB;
                    TXD      <= 1'b0;
                    TXCT_R   <= 1'b0;
                end else
                    TX_STATE <= WCE;
            end
        end
        
        WCE: begin
            if (UART_CE) begin
                TX_STATE <= TSTRB;
                TXD      <= 1'b0;
                TXCT_R   <= 1'b0;
            end
        end
        
        TSTRB: begin
            if (TX_CE) begin
                TX_STATE <= TDT;
                TXD      <= DATA[0];
                DATA     <= {1'b0, DATA[7:1]};
            end
        end
        
        TDT: begin
            if (TX_CE) begin
                DATA       <= {1'b0, DATA[7:1]};
                TX_DATA_CT <= TX_DATA_CT + 1'b1;
                if (TX_DATA_CT == 3'h7) begin
                    TX_STATE <= TPARB;
                    TXD      <= TX_PAR_BIT_RG;
                end else 
                    TXD <= DATA[0];
            end
        end
        
        TPARB: begin
            if (TX_CE) begin
                TX_STATE <= TSTB1;
                TXD      <= 1'b1;
            end
        end
        
        TSTB1: begin
            if (TX_CE) begin
                TX_STATE <= TSTB2;
                TXD      <= 1'b1;
            end
        end
        
        TSTB2: begin
            if (TX_CE) begin
                TX_STATE <= IDLE;
                RX_READY <= 1'b1;
                TXCT_R   <= 1'b1;
            end
        end
    endcase
endmodule
