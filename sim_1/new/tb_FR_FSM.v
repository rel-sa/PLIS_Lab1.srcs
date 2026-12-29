`timescale 1ns / 1ps

// Нужны FR_FSM, оба дешифратора, FR_ROM и ROM.mem.
// UART здесь не нужен: RX_DATA/RX_VALID подаем напрямую, TX_READY всегда 1.
// Проверяется формат ПО ЗАДАНИЮ: 26 HEX + CR LF, результат 31 HEX.
module tb_FR_FSM;
    reg CLK = 0;
    always #5 CLK = ~CLK;
    reg RST = 1;
    reg RX_VALID = 0;
    reg [9:0] RX_DATA = 0;
    reg TX_READY = 1;
    wire TX_VALID, HEX_FLG;
    wire [7:0] TX_DATA, ASCII_DATA, DC_ASCII_DATA, DATA;
    wire [3:0] HEX_DATA, DC_HEX_DATA;
    wire [6:0] ADDR;
    reg [8*40-1:0] answer = 0; // самый длинный ответ: 7 + 31 + 2 = 40 байт
    integer answer_len = 0;
    integer errors = 0;
    integer i;

    FR_FSM dut (
        .CLK(CLK), .RST(RST), .RX_VALID(RX_VALID), .RX_DATA(RX_DATA),
        .TX_READY(TX_READY), .HEX_FLG(HEX_FLG), .DC_HEX_DATA(DC_HEX_DATA),
        .DC_ASCII_DATA(DC_ASCII_DATA), .DATA(DATA),
        .TX_VALID(TX_VALID), .TX_DATA(TX_DATA), .ASCII_DATA(ASCII_DATA),
        .HEX_DATA(HEX_DATA), .ADDR(ADDR)
    );
    FR_DC_ASCII_HEX dc_in (.ASCII(ASCII_DATA), .HEX(DC_HEX_DATA), .HEX_FLG(HEX_FLG));
    FR_DC_HEX_ASCII dc_out (.HEX(HEX_DATA), .ASCII(DC_ASCII_DATA));
    FR_ROM rom (.ADDR(ADDR), .DATA(DATA));

    // Собираем только действительно переданные байты.
    always @(posedge CLK)
        if (!RST && TX_VALID && TX_READY) begin
            answer = {answer[8*39-1:0], TX_DATA};
            answer_len = answer_len + 1;
        end

    task reset_dut;
        begin
            @(negedge CLK); RST = 1; RX_VALID = 0;
            repeat (3) @(negedge CLK);
            RST = 0;
            answer = 0; answer_len = 0;
        end
    endtask

    // Один принятый ASCII-символ; err = {ошибка кадра, ошибка четности}.
    task send_char;
        input [7:0] ch;
        input [1:0] err;
        begin
            @(negedge CLK); RX_DATA = {err, ch}; RX_VALID = 1;
            @(negedge CLK); RX_VALID = 0;
        end
    endtask

    task send_number;
        input [8*26-1:0] text;
        integer n;
        begin
            for (n = 25; n >= 0; n = n - 1)
                send_char(text[8*n +: 8], 2'b00);
            send_char(8'h0D, 0);
            send_char(8'h0A, 0);
        end
    endtask

    task check_answer;
        input [8*40-1:0] expected;
        input integer expected_len;
        begin
            // При TX_READY=1 ответ занимает до 40 тактов; запас до 60.
            repeat (60) @(negedge CLK);
            if (answer !== expected || answer_len != expected_len) begin
                errors = errors + 1;
                $display("FAIL FSM: expected=[%0s] (%0d bytes)", expected, expected_len);
                $display("          actual  =[%0s] (%0d bytes)", answer, answer_len);
            end else
                $display("PASS FSM: [%0s]", answer);
            answer = 0; answer_len = 0;
        end
    endtask

    initial begin
        reset_dut;
        send_number("00000000000000000000000001");
        check_answer({"rEsULt-", "0000000000000000000000000000001", 8'h0D, 8'h0A}, 40);
        // Без сброса: накопленный результат должен стать 1 + 2 = 3.
        send_number("00000000000000000000000002");
        check_answer({"rEsULt-", "0000000000000000000000000000003", 8'h0D, 8'h0A}, 40);

        reset_dut;
        // Ненулевые старшие цифры, оба регистра букв и порядок полубайтов.
        send_number("123456789aBcDeF0123456789a");
        check_answer({"rEsULt-", "00000123456789ABCDEF0123456789A", 8'h0D, 8'h0A}, 40);

        reset_dut;
        send_char("G", 0); // не HEX
        check_answer({"ErrOr-forMAt DAtA", 8'h0D, 8'h0A}, 19);
        send_char("1", 1);
        check_answer({"ErRoR-pArITY uART", 8'h0D, 8'h0A}, 19);
        send_char("1", 2);
        check_answer({"erRor:fOrmaT Data Uart", 8'h0D, 8'h0A}, 24);
        send_char("1", 3);
        check_answer({"ERRoR: uart", 8'h0D, 8'h0A}, 13);

        reset_dut;
        // Ошибка после части числа, затем новый запрос БЕЗ сброса.
        send_char("A", 0);
        send_char("G", 0);
        check_answer({"ErrOr-forMAt DAtA", 8'h0D, 8'h0A}, 19);
        send_number("00000000000000000000000001");
        check_answer({"rEsULt-", "0000000000000000000000000000001", 8'h0D, 8'h0A}, 40);

        reset_dut;
        for (i = 0; i < 26; i = i + 1) send_char("0", 0);
        send_char("X", 0); // неверный CR
        check_answer({"ErrOr-forMAt DAtA", 8'h0D, 8'h0A}, 19);
        reset_dut;
        for (i = 0; i < 26; i = i + 1) send_char("0", 0);
        send_char(8'h0D, 0);
        send_char("X", 0); // неверный LF
        check_answer({"ErrOr-forMAt DAtA", 8'h0D, 8'h0A}, 19);

        $display("FSM TEST FINISHED: errors=%0d", errors);
        $finish;
    end
endmodule
