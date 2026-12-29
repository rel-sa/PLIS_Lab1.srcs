`timescale 1ns / 1ps

module FR_FSM(
    input            CLK,
    input            RST,
    input            RX_VALID,
    input      [9:0] RX_DATA,
    input            TX_READY,
    input            HEX_FLG,
    input      [3:0] DC_HEX_DATA,
    input      [7:0] DC_ASCII_DATA,
    input      [7:0] DATA,
    output reg       TX_VALID,
    output reg [7:0] TX_DATA,
    output     [7:0] ASCII_DATA,
    output     [3:0] HEX_DATA,
    output reg [6:0] ADDR
);

localparam IDLE = 4'b0000,
           RDT  = 4'b0001,
           RCR  = 4'b0010,
           RLF  = 4'b0011,
           TRES = 4'b0100,
           TMEM = 4'b0101,
           TDT  = 4'b0110,
           TCR  = 4'b0111,
           TLF  = 4'b1000;
           
localparam K = 31; // 31 полубайт
           
reg [3:0]   FSM_STATE;
reg [4:0]   DATA_CT; // для счёта 26 полубайтов
reg [103:0] DATA_REG;
reg [4:0]   RES_CT;  // для счёта 31 полубайта
reg [123:0] RES_REG;
reg [6:0]   END_ADDR;
reg         RES_FLG;


wire [6:0] RES_A0;
wire [6:0] RES_A1;
wire [6:0] ERR_A0_MX;
wire [6:0] ERR_A1_MX;

assign ASCII_DATA = RX_DATA[7:0];

assign HEX_DATA   = (RES_CT < K) ? RES_REG[4*(K - 1 - RES_CT) +: 4] : 
                                   4'h0                             ;

assign RES_A0 = 7'd0;
assign RES_A1 = 7'd6;

assign ERR_A0_MX = {7{RX_DATA[9:8] == 2'b00}} & 7'd7  |
                   {7{RX_DATA[9:8] == 2'b01}} & 7'd24 |
                   {7{RX_DATA[9:8] == 2'b10}} & 7'd41 |
                   {7{RX_DATA[9:8] == 2'b11}} & 7'd63 ;
                   
assign ERR_A1_MX = {7{RX_DATA[9:8] == 2'b00}} & 7'd23 |
                   {7{RX_DATA[9:8] == 2'b01}} & 7'd40 |
                   {7{RX_DATA[9:8] == 2'b10}} & 7'd62 |
                   {7{RX_DATA[9:8] == 2'b11}} & 7'd73 ;

always @(posedge CLK, posedge RST)
    if (RST) begin
        FSM_STATE <= IDLE;
        TX_DATA   <= 8'h00;
        TX_VALID  <= 1'b0;
        DATA_CT   <= 5'b0;
        RES_CT    <= 5'b0;
        RES_REG   <= 124'b0;
        DATA_REG  <= 104'b0;
        ADDR      <= 7'b0;
        END_ADDR  <= 7'b0;
        RES_FLG   <= 1'b0;
    end else
    case(FSM_STATE)
        IDLE: begin
            if (RX_VALID) begin
                if (RX_DATA[9] | RX_DATA[8] | ~HEX_FLG) begin
                    FSM_STATE <= TRES;
                    ADDR      <= ERR_A0_MX;
                    END_ADDR  <= ERR_A1_MX;
                end else begin
                    FSM_STATE <= RDT;
                    ADDR      <= RES_A0;
                    END_ADDR  <= RES_A1;
                    DATA_REG  <= {100'b0, DC_HEX_DATA};
                    DATA_CT   <= 5'd1;
                end
            end
        end
        
        RDT: begin
            if (RX_VALID) begin
                if (RX_DATA[9] | RX_DATA[8] | ~HEX_FLG) begin
                    FSM_STATE <= TRES;
                    ADDR      <= ERR_A0_MX;
                    END_ADDR  <= ERR_A1_MX;
                end else begin
                    DATA_REG  <= {DATA_REG[99:0], DC_HEX_DATA};
                    DATA_CT   <= DATA_CT + 1'b1;
                    if (DATA_CT == 5'd25) begin
                        FSM_STATE <= RCR;
                        DATA_CT   <= 5'b0;
                    end
                end
            end
        end
        
        RCR: begin
            if (RX_VALID) begin
                if (RX_DATA[9] | RX_DATA[8] | RX_DATA[7:0] != 8'h0D) begin
                    FSM_STATE <= TRES;
                    ADDR      <= ERR_A0_MX;
                    END_ADDR  <= ERR_A1_MX;
                end
                else if (RX_DATA[7:0] == 8'h0D)
                    FSM_STATE <= RLF;
            end
        end
        
        RLF: begin
            if (RX_VALID) begin
                if (RX_DATA[9] | RX_DATA[8] | RX_DATA[7:0] != 8'h0A) begin
                    FSM_STATE <= TRES;
                    ADDR      <= ERR_A0_MX;
                    END_ADDR  <= ERR_A1_MX;
                end
                else if (RX_DATA[7:0] == 8'h0A) begin
                    FSM_STATE <= TRES;
                    RES_FLG   <= 1'b1;
                    RES_REG   <= RES_REG + DATA_REG; // "+" по варианту - сложение
                end
            end
        end
        
        TRES: begin
            FSM_STATE <= TMEM;
            TX_DATA   <= DATA;
            TX_VALID  <= 1'b1;
            ADDR      <= ADDR + 1'b1;
        end
        
        TMEM: begin
            if (TX_READY) begin
                if (ADDR == END_ADDR + 1'b1) begin
                    if (RES_FLG) begin
                        FSM_STATE <= TDT;
                        RES_FLG   <= 1'b0;
                        TX_DATA   <= DC_ASCII_DATA;
                        RES_CT    <= RES_CT + 1'b1;
                    end else begin
                        FSM_STATE <= TCR;
                        TX_DATA   <= 8'h0D;
                    end
                end else begin
                    TX_DATA <= DATA;
                    ADDR    <= ADDR + 1'b1;
                end
            end
        end
        
        TDT: begin
            if (TX_READY) begin
                if (RES_CT == K) begin
                    FSM_STATE <= TCR;
                    TX_DATA   <= 8'h0D;
                    RES_CT    <= 5'b0;
                end else begin
                    TX_DATA <= DC_ASCII_DATA;
                    RES_CT  <= RES_CT + 1'b1;   
                end
            end
        end
        
        TCR: begin
            if (TX_READY) begin
                FSM_STATE <= TLF;
                TX_DATA   <= 8'h0A;
            end
        end
        
        TLF: begin
            if (TX_READY) begin
                FSM_STATE <= IDLE;
                TX_VALID  <= 1'b0;
            end
        end
    endcase
endmodule
