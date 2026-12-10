`timescale 1ns / 1ps
//==============================================================================
// tb_aes_sca_top.v  -  aes_sca_top (UART donanim AES hedefi) sistem testi
//
// MATLAB host'u taklit eder ve dokumandaki UART protokolunu (Kilavuz Tablo 5)
// uctan uca sinar:
//   U1 acilista 'R' (self-test gecti)
//   U2 'v' -> 'H' (ping)
//   U3 'p' + pt (acilis anahtari) -> dogru ct  + TETIKLEME gozlemlendi
//   U4 'k' + yeni anahtar -> 'K'
//   U5 'p' + pt -> yeni anahtarla dogru ct
//   U6 gecersiz komut -> 'E'
// UART, simulasyonu hizlandirmak icin 16 cevrim/bit ile calisir.
//==============================================================================
module tb_aes_sca_top;

    localparam integer CPB    = 16;              // clk25 cevrimi / bit
    localparam integer BIT_NS = CPB * 40;        // clk25 periyodu 40 ns -> 640 ns/bit

    reg         clk100 = 1'b0;
    reg         resetn = 1'b0;
    reg         pc_tx  = 1'b1;    // PC -> FPGA
    wire        pc_rx;            // FPGA -> PC
    wire        trig;
    wire [15:0] led;

    always #5 clk100 = ~clk100;  // 100 MHz

    aes_sca_top #(.CLKS_PER_BIT(CPB)) dut (
        .CLK100MHZ(clk100), .CPU_RESETN(resetn),
        .UART_TXD_IN(pc_tx), .UART_RXD_OUT(pc_rx),
        .TRIG_OUT(trig), .LED(led)
    );

    integer errors = 0;
    integer i;
    reg [7:0]   b;
    reg [127:0] got;
    reg         trig_seen;

    // Tetikleme izleyici
    always @(posedge trig) trig_seen = 1'b1;

    //--------------------------------------------------------------------------
    // PC UART modeli
    //--------------------------------------------------------------------------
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
            #(BIT_NS + BIT_NS/2);             // bit 0'in ortasina
            for (j = 0; j < 8; j = j + 1) begin d[j] = pc_rx; #(BIT_NS); end
        end
    endtask

    task send_block(input [127:0] blk);       // 16 bayt, en anlamli bayt once
        integer j;
        begin
            for (j = 15; j >= 0; j = j - 1) send_byte(blk[8*j +: 8]);
        end
    endtask

    task recv_block(output [127:0] blk);
        integer j;
        reg [7:0] bb;
        begin
            for (j = 15; j >= 0; j = j - 1) begin recv_byte(bb); blk[8*j +: 8] = bb; end
        end
    endtask

    initial begin
        #5_000_000;
        $display("HATA: zaman asimi");
        $display("SIM_RESULT: FAIL");
        $finish;
    end

    initial begin
        $display("==============================================================");
        $display(" DONANIM AES UART hedefi sistem testi  tb_aes_sca_top");
        $display("==============================================================");
        #200 resetn = 1'b1;

        // U1: acilis self-test baytini bekle
        $display("");
        $display("U1: acilis self-test bayti");
        recv_byte(b);
        if (b !== 8'h52) begin   // 'R'
            $display("  [HATA] acilis bayti=%02h (0x52 'R' bekleniyordu)", b);
            errors = errors + 1;
        end else begin
            $display("  acilis 'R': donanim AES self-test gecti (acilis anahtari)");
        end

        // U2: ping  (alici, yaniti kacirmamak icin gonderimle es zamanli silahlanir)
        $display("");
        $display("U2: 'v' -> 'H' (ping)");
        fork
            send_byte("v");
            recv_byte(b);
        join
        if (b !== "H") begin $display("  [HATA] yanit=%02h", b); errors=errors+1; end
        else $display("  ping yaniti 'H'");

        // U3: acilis anahtariyla sifreleme (2b7e1516..., pt 6bc1bee2...)
        $display("");
        $display("U3: 'p' + acik metin (acilis anahtari) -> ct + tetikleme");
        trig_seen = 1'b0;
        fork
            begin send_byte("p"); send_block(128'h6bc1bee22e409f96e93d7e117393172a); end
            recv_block(got);
        join
        if (got !== 128'h3ad77bb40d7a3660a89ecaf32466ef97) begin
            $display("  [HATA] ct=%032h", got); errors = errors + 1;
        end else begin
            $display("  ct=%032h  (dogru)", got);
        end
        if (!trig_seen) begin
            $display("  [HATA] sifreleme sirasinda TRIG_OUT gozlemlenmedi");
            errors = errors + 1;
        end else begin
            $display("  TRIG_OUT sifreleme sirasinda yukseldi (osiloskop AUX In)");
        end

        // U4: yeni anahtar yukle
        $display("");
        $display("U4: 'k' + yeni anahtar -> 'K'");
        fork
            begin send_byte("k"); send_block(128'h000102030405060708090a0b0c0d0e0f); end
            recv_byte(b);
        join
        if (b !== "K") begin $display("  [HATA] yanit=%02h", b); errors=errors+1; end
        else $display("  anahtar yuklendi, yanit 'K'");

        // U5: yeni anahtarla sifreleme (FIPS-197 C.1)
        $display("");
        $display("U5: 'p' + acik metin -> yeni anahtarla ct");
        trig_seen = 1'b0;
        fork
            begin send_byte("p"); send_block(128'h00112233445566778899aabbccddeeff); end
            recv_block(got);
        join
        if (got !== 128'h69c4e0d86a7b0430d8cdb78070b4c55a) begin
            $display("  [HATA] ct=%032h", got); errors = errors + 1;
        end else begin
            $display("  ct=%032h  (FIPS-197 C.1, dogru)", got);
        end
        if (!trig_seen) begin $display("  [HATA] tetikleme yok"); errors=errors+1; end

        // U6: gecersiz komut
        $display("");
        $display("U6: gecersiz komut -> 'E'");
        fork
            send_byte("z");
            recv_byte(b);
        join
        if (b !== "E") begin $display("  [HATA] yanit=%02h", b); errors=errors+1; end
        else $display("  gecersiz komut 'E' ile yanitlandi");

        $display("");
        $display("==============================================================");
        if (errors == 0) begin
            $display(" TUM SISTEM TESTLERI BASARILI");
            $display("SIM_RESULT: PASS");
        end else begin
            $display(" %0d HATA", errors);
            $display("SIM_RESULT: FAIL");
        end
        $display("==============================================================");
        $finish;
    end

endmodule
