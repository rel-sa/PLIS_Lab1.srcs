`timescale 1ns / 1ps

// CLK = 100 МГц; UART = 19200 бод, 8 бит, Odd, 2 стоп-бита.
// Нужны FR_UART.v и FR_UART_FREQ_DIV.v. Запускать до $finish (run all).
module tb_FR_UART;
    localparam integer BIT_TIME = 52083; // 1 / 19200, в наносекундах

    reg CLK = 0;
    always #5 CLK = ~CLK;
    reg RST = 1;
    reg RXD = 1;
    reg RX_VALID = 0;
    reg [7:0] RX_DATA = 0;
    wire TXD, TX_VALID, RX_READY;
    wire [9:0] TX_DATA;
    integer errors = 0;
    integer rx_count = 0;
    reg [9:0] last_rx = 0;

    FR_UART dut (
        .CLK(CLK), .RST(RST), .RXD(RXD),
        .RX_VALID(RX_VALID), .RX_DATA(RX_DATA),
        .TXD(TXD), .TX_VALID(TX_VALID),
        .TX_DATA(TX_DATA), .RX_READY(RX_READY)
    );

    // TX_VALID - короткий импульс. Сохраняем результат, чтобы не пропустить его.
    always @(posedge CLK)
        if (!RST && TX_VALID) begin
            last_rx = TX_DATA;
            rx_count = rx_count + 1;
        end

    // Передать кадр на RXD. stop1/stop2 - уровни стоповых битов.
    task test_rx;
        input [7:0] data;
        input bad_parity, stop1, stop2;
        integer i, old_count;
        reg [9:0] expected;
        begin
            old_count = rx_count;
            expected = {(!stop1 || !stop2), bad_parity, data};
            @(negedge CLK);
            RXD = 0; #(BIT_TIME); // старт
            for (i = 0; i < 8; i = i + 1) begin
                RXD = data[i]; #(BIT_TIME); // младший бит первым
            end
            RXD = (~^data) ^ bad_parity; #(BIT_TIME);
            RXD = stop1; #(BIT_TIME);
            RXD = stop2; #(BIT_TIME);
            RXD = 1; #(BIT_TIME); // выход из WEND при ошибке второго стопа
            if (rx_count != old_count + 1 || last_rx !== expected) begin
                errors = errors + 1;
                $display("FAIL RX: expected=%03h actual=%03h pulses=%0d",
                         expected, last_rx, rx_count - old_count);
            end else
                $display("PASS RX: data=%02h ERR=%02b", data, last_rx[9:8]);
        end
    endtask

    task check_txd;
        input expected;
        begin
            if (TXD !== expected) begin
                errors = errors + 1;
                $display("FAIL TX at %0t: expected=%b actual=%b", $time, expected, TXD);
            end
        end
    endtask

    // Подать байт по VALID/READY и проверить биты TXD в середине интервалов.
    task test_tx;
        input [7:0] data;
        integer i, old_errors;
        begin
            old_errors = errors;
            wait (RX_READY == 1);
            @(negedge CLK);
            RX_DATA = data;
            RX_VALID = 1;
            fork
                begin
                    @(negedge CLK);
                    RX_VALID = 0;
                end
                begin
                    @(negedge TXD);
                    #(BIT_TIME / 2); check_txd(0); // старт
                    for (i = 0; i < 8; i = i + 1) begin
                        #(BIT_TIME); check_txd(data[i]);
                    end
                    #(BIT_TIME); check_txd(~^data); // Odd
                    #(BIT_TIME); check_txd(1); // стоп 1
                    #(BIT_TIME); check_txd(1); // стоп 2
                    if (RX_READY !== 0) begin
                        errors = errors + 1;
                        $display("FAIL TX: READY asserted before end of second stop");
                    end
                    #(BIT_TIME);
                    if (RX_READY !== 1) begin
                        errors = errors + 1;
                        $display("FAIL TX: READY not restored");
                    end
                end
            join
            if (errors == old_errors) $display("PASS TX: data=%02h", data);
        end
    endtask

    initial begin
        repeat (5) @(negedge CLK);
        RST = 0;
        #(BIT_TIME);
        test_rx(8'hA5, 0, 1, 1); // без ошибок
        test_rx(8'h3C, 1, 1, 1); // ошибка четности, ERR=01
        test_rx(8'h01, 0, 0, 1); // ошибка первого стоп-бита, ERR=10
        test_rx(8'h80, 0, 1, 0); // ошибка второго стоп-бита, ERR=10
        test_rx(8'h96, 1, 0, 0); // обе ошибки, ERR=11
        test_rx(8'h00, 0, 1, 1); // нормальный прием после ошибок
        test_tx(8'hA5);         // Odd-бит = 1
        test_tx(8'h01);         // Odd-бит = 0
        $display("UART TEST FINISHED: errors=%0d", errors);
        $finish;
    end

    // Защита от бесконечного ожидания при ошибке в модуле.
    initial begin
        #10000000;
        $display("FAIL UART: timeout");
        $finish;
    end
endmodule
