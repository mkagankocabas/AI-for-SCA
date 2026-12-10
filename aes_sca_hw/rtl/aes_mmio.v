`timescale 1ns / 1ps
//==============================================================================
// aes_mmio.v  -  AES-128 cekirdeginin bellek-eslemeli (MMIO) sarmalayicisi
//
// Hornet RV32IMF cekirdeginin donanim AES'i bir cevre birimi (peripheral) gibi
// surebilmesi icin register arayuzu. Hornet'in C kodu (firmware/aes_sca_main.c)
// anahtar/acik metni register'lara yazar, baslatir, durumu yoklar ve sifreli
// metni register'lardan okur.
//
// Tetikleme (trig_o) DONANIM tarafindan uretilir: sifreleme turlari boyunca
// yuksektir (sifir-jitter). Yani C kodunun ayrica GPIO oynatmasina gerek yoktur;
// bu, dokumandaki Bit-Flip testinin "ayni saat vurusunda" davranisiyla ayni
// temizlikte iz verir. (Isteyen CTRL.bit4 ile yazilimsal trigger da kullanabilir.)
//
// Basit senkron bellek-eslemeli arayuz (tek cevrimlik):
//   sel=1, we=1 : addr'e wdata yaz
//   sel=1, we=0 : addr'den oku (rdata bir sonraki cevrimde gecerli)
// Bu arayuz kasitli olarak sade tutulmustur; Hornet'in gercek veri yolu
// (Wishbone / AXI-Lite / ozel load-store) README'deki ornege gore buna baglanir.
//
// Register haritasi (32-bit kelimeler, bayt adresi):
//   0x00 KEY0  (W)  key[127:96]      en anlamli kelime = host'un ilk 4 bayti
//   0x04 KEY1  (W)  key[95:64]
//   0x08 KEY2  (W)  key[63:32]
//   0x0C KEY3  (W)  key[31:0]
//   0x10 PT0   (W)  plaintext[127:96]
//   0x14 PT1   (W)  plaintext[95:64]
//   0x18 PT2   (W)  plaintext[63:32]
//   0x1C PT3   (W)  plaintext[31:0]
//   0x20 CTRL  (W)  bit0=KEY_LOAD (darbe), bit1=ENC_START (darbe),
//                   bit4=TRIG_SW (yazilimsal trigger seviyesi, istege bagli)
//   0x24 STAT  (R)  bit0=key_ready, bit1=busy, bit2=done(sticky, okununca temizlenir)
//   0x30 CT0   (R)  ciphertext[127:96]
//   0x34 CT1   (R)  ciphertext[95:64]
//   0x38 CT2   (R)  ciphertext[63:32]
//   0x3C CT3   (R)  ciphertext[31:0]
//==============================================================================
module aes_mmio #(
    parameter ADDR_W = 8
) (
    input  wire               clk,
    input  wire               rst,
    // bellek-eslemeli arayuz
    input  wire               sel,
    input  wire               we,
    input  wire [ADDR_W-1:0]  addr,
    input  wire [31:0]        wdata,
    output reg  [31:0]        rdata,
    // osiloskop tetikleme cikisi
    output wire               trig_o
);

    reg  [127:0] key_r, pt_r;
    reg          key_load, enc_start, trig_sw;
    wire         key_ready, busy, done_pulse;
    wire         trig_o_core;
    wire [127:0] ct;

    aes128_core u_aes (
        .clk(clk), .rst(rst),
        .key_load(key_load), .key(key_r),
        .enc_start(enc_start), .plaintext(pt_r),
        .key_ready(key_ready), .busy(busy), .done(done_pulse),
        .trig(trig_o_core), .ciphertext(ct)
    );

    // Donanim trigger'i VEYA istege bagli yazilimsal trigger
    assign trig_o = trig_o_core | trig_sw;

    // done'u sticky yap: core_done ile set, STAT okununca temizle
    reg done_sticky;

    always @(posedge clk) begin
        if (rst) begin
            key_r      <= 128'd0;
            pt_r       <= 128'd0;
            key_load   <= 1'b0;
            enc_start  <= 1'b0;
            trig_sw    <= 1'b0;
            done_sticky<= 1'b0;
            rdata      <= 32'd0;
        end else begin
            key_load  <= 1'b0;   // darbeler
            enc_start <= 1'b0;

            if (done_pulse) done_sticky <= 1'b1;

            if (sel && we) begin
                case (addr[7:2])
                    6'h00: key_r[127:96] <= wdata;
                    6'h01: key_r[95:64]  <= wdata;
                    6'h02: key_r[63:32]  <= wdata;
                    6'h03: key_r[31:0]   <= wdata;
                    6'h04: pt_r[127:96]  <= wdata;
                    6'h05: pt_r[95:64]   <= wdata;
                    6'h06: pt_r[63:32]   <= wdata;
                    6'h07: pt_r[31:0]    <= wdata;
                    6'h08: begin                      // CTRL
                        key_load  <= wdata[0];
                        enc_start <= wdata[1];
                        trig_sw   <= wdata[4];
                        if (wdata[1]) done_sticky <= 1'b0;  // yeni sifrelemede temizle
                    end
                    default: ;
                endcase
            end else if (sel && !we) begin
                case (addr[7:2])
                    6'h09: begin                      // STAT
                        rdata       <= {29'd0, done_sticky, busy, key_ready};
                        done_sticky <= 1'b0;          // okununca temizle
                    end
                    6'h0c: rdata <= ct[127:96];       // CT0 (0x30)
                    6'h0d: rdata <= ct[95:64];        // CT1 (0x34)
                    6'h0e: rdata <= ct[63:32];        // CT2 (0x38)
                    6'h0f: rdata <= ct[31:0];         // CT3 (0x3C)
                    default: rdata <= 32'd0;
                endcase
            end
        end
    end

endmodule
