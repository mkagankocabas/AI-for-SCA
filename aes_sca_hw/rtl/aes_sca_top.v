`timescale 1ns / 1ps
//==============================================================================
// aes_sca_top.v  -  Nexys 4 DDR, DONANIM AES-128 yan-kanal (SCA) hedefi
//
// Bu ust modul, ITU GSTL sca-common-tektronix duzenegindeki MATLAB capture
// kodunun (matlab/yusuf-aes, matlab/yusuf-aes-tvla) HIC DEGISMEDEN konusabilecegi
// bir hedeftir. Dokumandaki UART protokolunu (Kilavuz Tablo 5) birebir uygular;
// tek fark, sifrelemeyi Hornet'teki yazilim AES yerine FPGA icindeki donanim
// AES devresi (aes128_core) yapar. Boylece ayni olcum altyapisiyla DONANIM
// AES'in EM izleri toplanabilir.
//
// UART protokolu (115200 8N1), host -> FPGA / FPGA -> host:
//   acilista          -> 'R' (0x52) self-test gecti  /  'X' (0x58) kaldi
//   'v'               -> 'H'           (ping)
//   'k' + 16 anahtar  -> 'K'           (yeni anahtar yukle, TETIKLEME YOK)
//   'p' + 16 ac.metin -> 16 sifreli b. (TETIKLEMELI sifreleme)
//   diger her sey     -> 'E'           (hata / yeniden senkron)
//
// Tetikleme (trigger): TRIG_OUT (PMOD JC Pin 1 = FPGA K1) sifreleme turlari
//   boyunca yuksektir; dokumandaki gpio_trigger_o'nun karsiligidir. Osiloskop
//   AUX In'e baglanir (1.5 V yukselen kenar). PMOD JC Pin 5 = GND.
//
// Saat: kart 100 MHz'den /4 ile 25 MHz uretilir (Hornet cekirdek saatiyle ayni),
//   tum SCA mantigi bu 25 MHz domaininde calisir.
//==============================================================================
module aes_sca_top #(
    parameter integer CLKS_PER_BIT = 217   // 25 MHz / 115200
) (
    input  wire        CLK100MHZ,
    input  wire        CPU_RESETN,     // aktif-dusuk buton
    input  wire        UART_TXD_IN,    // PC -> FPGA
    output wire        UART_RXD_OUT,   // FPGA -> PC
    output wire        TRIG_OUT,       // PMOD JC1 -> osiloskop AUX In
    output wire [15:0] LED
);

    //--------------------------------------------------------------------------
    // 100 MHz -> 25 MHz (/4) + global tampon
    //--------------------------------------------------------------------------
    reg [1:0] dcnt = 2'd0;
    always @(posedge CLK100MHZ) dcnt <= dcnt + 2'd1;
    wire clk;
    BUFG u_bufg25 (.I(dcnt[1]), .O(clk));

    // Reset senkronlayici (acilista da aktif)
    reg [1:0] rstff = 2'b11;
    always @(posedge clk) rstff <= {rstff[0], ~CPU_RESETN};
    wire rst = rstff[1];

    //--------------------------------------------------------------------------
    // Self-test / acilis anahtari sabitleri (FIPS-197 / SP800-38A)
    //--------------------------------------------------------------------------
    localparam [127:0] POR_KEY     = 128'h2b7e151628aed2a6abf7158809cf4f3c;
    localparam [127:0] SELFTEST_PT = 128'h6bc1bee22e409f96e93d7e117393172a;
    localparam [127:0] SELFTEST_CT = 128'h3ad77bb40d7a3660a89ecaf32466ef97;

    localparam [7:0] CMD_PING = 8'h76, // 'v'
                     CMD_KEY  = 8'h6b, // 'k'
                     CMD_ENC  = 8'h70; // 'p'
    localparam [7:0] RSP_H = 8'h48, RSP_K = 8'h4b, RSP_E = 8'h45,
                     RSP_R = 8'h52, RSP_X = 8'h58;

    //--------------------------------------------------------------------------
    // UART alici / verici
    //--------------------------------------------------------------------------
    wire [7:0] rx_data;
    wire       rx_valid;
    reg        tx_start;
    reg  [7:0] tx_data;
    wire       tx_busy;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst(rst), .rx(UART_TXD_IN), .data(rx_data), .valid(rx_valid)
    );
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst(rst), .start(tx_start), .data(tx_data),
        .tx(UART_RXD_OUT), .busy(tx_busy)
    );

    //--------------------------------------------------------------------------
    // AES cekirdegi
    //--------------------------------------------------------------------------
    reg          key_load, enc_start;
    reg  [127:0] core_key, core_pt;
    wire         key_ready, core_busy, core_done, core_trig;
    wire [127:0] core_ct;

    aes128_core u_aes (
        .clk(clk), .rst(rst),
        .key_load(key_load), .key(core_key),
        .enc_start(enc_start), .plaintext(core_pt),
        .key_ready(key_ready), .busy(core_busy), .done(core_done),
        .trig(core_trig), .ciphertext(core_ct)
    );

    assign TRIG_OUT = core_trig;

    //--------------------------------------------------------------------------
    // Protokol durum makinesi
    //--------------------------------------------------------------------------
    localparam [3:0]
        S_BOOT_KEY   = 4'd0,
        S_BOOT_WKEY  = 4'd1,
        S_BOOT_ENC   = 4'd2,
        S_BOOT_WENC  = 4'd3,
        S_SEND1      = 4'd4,   // tek bayt gonder (tx1_byte), sonra next_state
        S_IDLE       = 4'd5,
        S_RX_KEY     = 4'd6,
        S_WKEY       = 4'd7,
        S_RX_PT      = 4'd8,
        S_WENC       = 4'd9,
        S_TX_CT      = 4'd10;

    reg [3:0]   st, ret_st;
    reg [7:0]   tx1_byte;
    reg [127:0] payload;      // gelen 16 baytlik anahtar/acik metin
    reg [4:0]   bcnt;         // 0..16 bayt sayaci
    reg [127:0] ct_shift;     // gonderilecek sifreli metin
    reg         boot_ok;
    reg [7:0]   enc_count;    // tamamlanan sifreleme sayisi (LED)

    always @(posedge clk) begin
        if (rst) begin
            st        <= S_BOOT_KEY;
            ret_st    <= S_IDLE;
            key_load  <= 1'b0;
            enc_start <= 1'b0;
            tx_start  <= 1'b0;
            core_key  <= 128'd0;
            core_pt   <= 128'd0;
            payload   <= 128'd0;
            bcnt      <= 5'd0;
            ct_shift  <= 128'd0;
            tx1_byte  <= 8'd0;
            boot_ok   <= 1'b0;
            enc_count <= 8'd0;
        end else begin
            key_load  <= 1'b0;
            enc_start <= 1'b0;
            tx_start  <= 1'b0;

            case (st)
                //-------------------------------------------------- acilis self-test
                S_BOOT_KEY: begin
                    core_key <= POR_KEY;
                    key_load <= 1'b1;
                    st       <= S_BOOT_WKEY;
                end
                S_BOOT_WKEY: if (key_ready) begin
                    core_pt   <= SELFTEST_PT;
                    enc_start <= 1'b1;
                    st        <= S_BOOT_ENC;
                end
                S_BOOT_ENC: st <= S_BOOT_WENC;   // enc_start'in islenmesini bekle
                S_BOOT_WENC: if (core_done) begin
                    boot_ok  <= (core_ct == SELFTEST_CT);
                    tx1_byte <= (core_ct == SELFTEST_CT) ? RSP_R : RSP_X;
                    ret_st   <= S_IDLE;
                    st       <= S_SEND1;
                end

                //-------------------------------------------------- tek bayt gonder
                S_SEND1: if (!tx_busy && !tx_start) begin
                    tx_data  <= tx1_byte;
                    tx_start <= 1'b1;
                    st       <= ret_st;
                end

                //-------------------------------------------------- komut bekle
                S_IDLE: if (rx_valid) begin
                    case (rx_data)
                        CMD_PING: begin tx1_byte <= RSP_H; ret_st <= S_IDLE; st <= S_SEND1; end
                        CMD_KEY:  begin bcnt <= 5'd0; st <= S_RX_KEY; end
                        CMD_ENC:  begin bcnt <= 5'd0; st <= S_RX_PT;  end
                        default:  begin tx1_byte <= RSP_E; ret_st <= S_IDLE; st <= S_SEND1; end
                    endcase
                end

                //-------------------------------------------------- 'k' + 16 bayt
                S_RX_KEY: if (rx_valid) begin
                    payload <= {payload[119:0], rx_data};
                    if (bcnt == 5'd15) begin
                        core_key <= {payload[119:0], rx_data};
                        key_load <= 1'b1;
                        st       <= S_WKEY;
                    end else begin
                        bcnt <= bcnt + 5'd1;
                    end
                end
                S_WKEY: if (key_ready) begin
                    tx1_byte <= RSP_K; ret_st <= S_IDLE; st <= S_SEND1;
                end

                //-------------------------------------------------- 'p' + 16 bayt
                S_RX_PT: if (rx_valid) begin
                    payload <= {payload[119:0], rx_data};
                    if (bcnt == 5'd15) begin
                        core_pt   <= {payload[119:0], rx_data};
                        enc_start <= 1'b1;        // TETIKLEMELI sifreleme
                        st        <= S_WENC;
                    end else begin
                        bcnt <= bcnt + 5'd1;
                    end
                end
                S_WENC: if (core_done) begin
                    ct_shift  <= core_ct;
                    bcnt      <= 5'd0;
                    enc_count <= enc_count + 8'd1;
                    st        <= S_TX_CT;
                end

                //-------------------------------------------------- 16 sifreli bayt gonder
                S_TX_CT: if (!tx_busy && !tx_start) begin
                    if (bcnt == 5'd16) begin
                        st <= S_IDLE;
                    end else begin
                        tx_data  <= ct_shift[127:120];
                        ct_shift <= {ct_shift[119:0], 8'h00};
                        tx_start <= 1'b1;
                        bcnt     <= bcnt + 5'd1;
                    end
                end

                default: st <= S_IDLE;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // Durum LED'leri
    //--------------------------------------------------------------------------
    assign LED[0]    = key_ready;
    assign LED[1]    = boot_ok;
    assign LED[2]    = core_busy;        // cok kisa, gozle gorunmez
    assign LED[3]    = (st != S_IDLE && st != S_BOOT_KEY);
    assign LED[11:4] = enc_count;        // tamamlanan sifreleme sayisi
    assign LED[15:12]= core_ct[3:0];     // son sifreli metnin alt nibble'i (canlilik)

endmodule
