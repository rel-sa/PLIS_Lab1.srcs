`timescale 1ns / 1ps

module FR_PR1_TOP(
    input  CLK,
    input  SYS_NRST,
    input  BTN_0,
    input  BTN_1,
    input  UART_RXD,
    output UART_TXD
);

(*MARK_DEBUG = "TRUE"*)
wire [9:0] TX_DATA;

wire       GEN_FRT_ERR;
wire       GEN_PAR_ERR;
wire [9:0] DATA;
wire       RST;
wire       CE_1KHz;
wire [6:0] ADDR_FSM_ROM;
wire [7:0] DATA_ROM_FSM;
wire       HEX_FLG;
wire [7:0] ASCII_FSM_DC;
wire [3:0] HEX_DC_FSM;
wire [3:0] HEX_FSM_DC;
wire [7:0] ASCII_DC_FSM;
wire       READY;
wire [7:0] fsm_contr_data;
wire       VALID;

(*MARK_DEBUG = "TRUE"*)
wire       valid;


// -------------------------------
// КС генерации ошибки
assign DATA[9:0] = {TX_DATA[9] | GEN_FRT_ERR, TX_DATA[8] | GEN_PAR_ERR, TX_DATA[7:0]};


FR_RST_SYNC rst_sync (
    .CLK     (CLK),
    .SYS_NRST(SYS_NRST),
    .RST     (RST)
);

FR_FREQ_DIV_1KHz freq_div (
    .RST    (RST),
    .CLK    (CLK),
    .CE_1KHz(CE_1KHz)
);

M_BTN_FILTER_V10 btn_filter1 (
    .CLK    (CLK),
    .CE     (CE_1KHz),
    .BTN_IN (BTN_0),
    .RST    (RST),
    .BTN_OUT(GEN_FRT_ERR)
);

M_BTN_FILTER_V10 btn_filter2 (
    .CLK    (CLK),
    .CE     (CE_1KHz),
    .BTN_IN (BTN_1),
    .RST    (RST),
    .BTN_OUT(GEN_PAR_ERR)
);

FR_UART uart_contr (
    .CLK     (CLK),
    .RST     (RST),
    .RXD     (UART_RXD),
    .RX_VALID(VALID),
    .RX_DATA (fsm_contr_data),
    .TXD     (UART_TXD),    
    .TX_VALID(valid),
    .TX_DATA (TX_DATA),
    .RX_READY(READY)
);

FR_FSM fsm (
    .CLK          (CLK),
    .RST          (RST),
    .RX_VALID     (valid),
    .RX_DATA      (DATA),      
    .TX_READY     (READY),     
    .HEX_FLG      (HEX_FLG),      
    .DC_HEX_DATA  (HEX_DC_FSM),  
    .DC_ASCII_DATA(ASCII_DC_FSM),
    .DATA         (DATA_ROM_FSM),         
    .TX_VALID     (VALID),     
    .TX_DATA      (fsm_contr_data),      
    .ASCII_DATA   (ASCII_FSM_DC),   
    .HEX_DATA     (HEX_FSM_DC),     
    .ADDR         (ADDR_FSM_ROM)         
);

FR_ROM rom (
    .ADDR(ADDR_FSM_ROM),
    .DATA(DATA_ROM_FSM)
);

FR_DC_ASCII_HEX ascii_to_hex (
    .ASCII  (ASCII_FSM_DC),
    .HEX    (HEX_DC_FSM),
    .HEX_FLG(HEX_FLG)
);

FR_DC_HEX_ASCII hex_to_ascii (
    .HEX  (HEX_FSM_DC),
    .ASCII(ASCII_DC_FSM)
);

endmodule
