`timescale 1ns / 1ps
// tb_hornet_nexys4ddr_top.sv - kart tepe modulu testi (gercek 115200 baud, 100 MHz giris)
//   B1 acilis 'R'   B2 'v'->'H'   B3 'k'->'K'
//   B4 'p' -> ct (FIPS-197 C.1) + JA1 tetik   B5 'p' -> ct (SP800-38A blok 4) + tetik
//   B6 gecersiz komut -> 'E'
// Son satir: SIM_RESULT: PASS / FAIL
module tb_hornet_nexys4ddr_top;

    localparam integer BIT_NS = 217 * 40;   // DUT: 25 MHz / 217 = 115207 baud

    reg  clk = 1'b0;
    reg  resetn = 1'b0;
    reg  pc_tx = 1'b1;
    wire pc_rx;
    wire [15:0] led;
    wire [7:0]  ja;

    always #5 clk = ~clk;   // 100 MHz

    hornet_nexys4ddr_top dut (
        .CLK100MHZ(clk), .CPU_RESETN(resetn),
        .UART_TXD_IN(pc_tx), .UART_RXD_OUT(pc_rx),
        .LED(led), .JA(ja));

    integer errors = 0;
    reg [7:0]   b;
    reg [127:0] got;
    reg         trig_seen;

    always @(posedge ja[0]) trig_seen = 1'b1;

    task send_byte(input [7:0] d);
        integer j;
        begin
            pc_tx = 1'b0; #(BIT_NS);
            for (j = 0; j < 8; j = j + 1) begin pc_tx = d[j]; #(BIT_NS); end
            pc_tx = 1'b1; #(BIT_NS);
        end
    endtask

    task recv_byte(output [7:0] d);
        integer j;
        begin
            @(negedge pc_rx);
            #(BIT_NS + BIT_NS/2);
            for (j = 0; j < 8; j = j + 1) begin d[j] = pc_rx; #(BIT_NS); end
        end
    endtask

    task send_block(input [127:0] blk);
        integer j;
        begin for (j = 15; j >= 0; j = j - 1) send_byte(blk[8*j +: 8]); end
    endtask

    task recv_block(output [127:0] blk);
        integer j;
        reg [7:0] bb;
        begin for (j = 15; j >= 0; j = j - 1) begin recv_byte(bb); blk[8*j +: 8] = bb; end end
    endtask

    task check_byte(input [8*24-1:0] name, input [7:0] exp);
        begin
            if (b !== exp) begin $display("  [HATA] %0s: alinan=%02h beklenen=%02h", name, b, exp); errors = errors + 1; end
            else $display("  %0s OK (%02h)", name, b);
        end
    endtask

    task check_ct(input [8*24-1:0] name, input [127:0] exp);
        begin
            if (got !== exp) begin $display("  [HATA] %0s: ct=%032h beklenen=%032h", name, got, exp); errors = errors + 1; end
            else $display("  %0s OK ct=%032h", name, got);
            if (!trig_seen) begin $display("  [HATA] %0s: JA1 tetik yok", name); errors = errors + 1; end
            else $display("  %0s JA1 tetik goruldu", name);
        end
    endtask

    initial begin
        #30_000_000;
        $display("HATA: zaman asimi");
        $display("SIM_RESULT: FAIL");
        $finish;
    end

    initial begin
        $display("==============================================================");
        $display(" HORNET + yazilim AES, Nexys 4 DDR tepe modulu testi");
        $display("==============================================================");
        #1000 resetn = 1'b1;

        recv_byte(b);                                    check_byte("B1 acilis R", 8'h52);
        fork send_byte("v"); recv_byte(b); join          check_byte("B2 ping H", 8'h48);
        fork begin send_byte("k"); send_block(128'h000102030405060708090a0b0c0d0e0f); end
             recv_byte(b); join                           check_byte("B3 anahtar K", 8'h4b);

        trig_seen = 1'b0;
        fork begin send_byte("p"); send_block(128'h00112233445566778899aabbccddeeff); end
             recv_block(got); join                        check_ct("B4 sifreleme", 128'h69c4e0d86a7b0430d8cdb78070b4c55a);

        trig_seen = 1'b0;
        fork begin send_byte("p"); send_block(128'hf69f2445df4f9b17ad2b417be66c3710); end
             recv_block(got); join                        check_ct("B5 sifreleme", 128'hae4ea8f78fb85884cb77dc4d11e98392);

        fork send_byte("z"); recv_byte(b); join          check_byte("B6 gecersiz E", 8'h45);

        $display("==============================================================");
        if (errors == 0) begin $display(" TUM TESTLER BASARILI"); $display("SIM_RESULT: PASS"); end
        else begin $display(" %0d HATA", errors); $display("SIM_RESULT: FAIL"); end
        $display("==============================================================");
        $finish;
    end

endmodule
