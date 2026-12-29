`timescale 1ns / 1ps

// Простой тест всей схемы через внешние UART_RXD и UART_TXD.
// CLK = 100 МГц, UART = 19200 бод, 8 бит, Odd, 2 стоп-бита.
// Добавить все рабочие модули и ROM.mem. В симуляторе выполнить run all.
module tb_TOP;
    localparam integer BIT_TIME = 52083; // наносекунды на один бит

    reg CLK = 0;
    always #5 CLK = ~CLK;
    reg SYS_NRST = 0;
    reg BTN_0 = 0;
    reg BTN_1 = 0;
    reg UART_RXD = 1;
    wire UART_TXD;

    integer errors = 0;
    integer reply_len = 0;
    integer i;
    reg [7:0] received;
    reg [8*40-1:0] reply = 0; // до 40 символов: префикс + 31 HEX + CR LF
    reg reply_done = 0;

    FR_PR1_TOP dut (
        .CLK(CLK), .SYS_NRST(SYS_NRST),
        .BTN_0(BTN_0), .BTN_1(BTN_1),
        .UART_RXD(UART_RXD), .UART_TXD(UART_TXD)
    );

    // Отправка одного ASCII-символа с правильной четностью и стоп-битами.
    task send_byte;
        input [7:0] data;
        integer n;
        begin
            @(negedge CLK);
            UART_RXD = 0; #(BIT_TIME); // старт
            for (n = 0; n < 8; n = n + 1) begin
                UART_RXD = data[n]; #(BIT_TIME);
            end
            UART_RXD = ~^data; #(BIT_TIME); // Odd
            UART_RXD = 1; #(2*BIT_TIME);    // два стоп-бита
        end
    endtask

    // 26 HEX-цифр старшей вперед, затем CR и LF.
    task send_number;
        input [8*26-1:0] text;
        integer n;
        begin
            for (n = 25; n >= 0; n = n - 1)
                send_byte(text[8*n +: 8]);
            send_byte(8'h0D);
            send_byte(8'h0A);
        end
    endtask

    // Прием ответа работает одновременно с отправкой запроса.
    // Выборка каждого бита выполняется в середине его интервала.
    always begin
        @(negedge UART_TXD);
        #(BIT_TIME/2);
        if (UART_TXD !== 0) begin
            errors = errors + 1; $display("FAIL: TX start bit");
        end
        for (i = 0; i < 8; i = i + 1) begin
            #(BIT_TIME); received[i] = UART_TXD;
        end
        #(BIT_TIME);
        if (UART_TXD !== (~^received)) begin
            errors = errors + 1; $display("FAIL: TX parity");
        end
        #(BIT_TIME);
        if (UART_TXD !== 1) begin
            errors = errors + 1; $display("FAIL: TX stop 1");
        end
        #(BIT_TIME);
        if (UART_TXD !== 1) begin
            errors = errors + 1; $display("FAIL: TX stop 2");
        end
        reply = {reply[8*39-1:0], received};
        reply_len = reply_len + 1;
        if (received == 8'h0A) reply_done = 1;
    end

    task check_reply;
        input [8*40-1:0] expected;
        input integer expected_len;
        begin
            wait (reply_done == 1);
            #(BIT_TIME); // дождаться конца последнего стоп-бита
            if (reply !== expected || reply_len != expected_len) begin
                errors = errors + 1;
                $display("FAIL: expected=[%0s] (%0d bytes)", expected, expected_len);
                $display("      received=[%0s] (%0d bytes)", reply, reply_len);
            end else
                $display("PASS: [%0s]", reply);
            reply = 0; reply_len = 0; reply_done = 0;
        end
    endtask

    initial begin
        repeat (10) @(negedge CLK);
        SYS_NRST = 1;
        #(BIT_TIME);

        send_number("00000000000000000000000001");
        check_reply({"rEsULt-", "0000000000000000000000000000001", 8'h0D, 8'h0A}, 40);
        send_number("00000000000000000000000002");
        check_reply({"rEsULt-", "0000000000000000000000000000003", 8'h0D, 8'h0A}, 40);

        send_byte("G"); // недопустимая HEX-цифра
        check_reply({"ErrOr-forMAt DAtA", 8'h0D, 8'h0A}, 19);

        // При CE=1 кГц фильтру кнопки нужно около 16 мс. Ждем с запасом.
        BTN_0 = 1; #20000000;
        send_byte("0");
        check_reply({"erRor:fOrmaT Data Uart", 8'h0D, 8'h0A}, 24);

        BTN_0 = 0; BTN_1 = 1; #20000000;
        send_byte("0");
        check_reply({"ErRoR-pArITY uART", 8'h0D, 8'h0A}, 19);

        BTN_0 = 1; #20000000; // теперь нажаты обе кнопки
        send_byte("0");
        check_reply({"ERRoR: uart", 8'h0D, 8'h0A}, 13);

        BTN_0 = 0; BTN_1 = 0; #20000000;
        send_number("00000000000000000000000001"); // 3 + 1 = 4 после ошибок
        check_reply({"rEsULt-", "0000000000000000000000000000004", 8'h0D, 8'h0A}, 40);

        $display("TOP TEST FINISHED: errors=%0d", errors);
        $finish;
    end

    initial begin
        #400000000; // 400 мс: защита от зависания при отсутствии ответа
        $display("FAIL: TOP timeout");
        $finish;
    end
endmodule
