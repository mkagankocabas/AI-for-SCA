`timescale 1ns / 1ps
//==============================================================================
// aes128_core.v  -  AES-128 sifreleme cekirdegi (FIPS-197), yan-kanal (SCA) icin
//
// ITU GSTL  sca-common-tektronix  EM yan-kanal duzenegi icin DONANIM AES hedefi.
// Dokumandaki yazilimsal AES'in (aes_sca_main.c) yaptigi isi, ayni bayt sirasi
// ve ayni bilinen-cevap vektorleriyle FPGA mantiginda yapar.
//
// SCA'ya ozgu tasarim kararlari:
//  * Anahtar genisletme AYRI bir fazda yapilir (key_load). 11 tur anahtari
//    saklanir. Boylece sifreleme sirasinda (trigger penceresinde) anahtar
//    genisletme CALISMAZ - dokumandaki "trigger penceresinde key expansion yok"
//    kuralina ve round-1 sizinti modeline (HW(Sbox(pt^k))) uyar.
//  * trig cikisi, sifrelemenin tur hesaplari boyunca YUKSEK kalir. Tum turlar
//    donanimda ayni saat vuruslarinda bittigi icin tetikleme sifir-jitter'dir
//    (Bit-Flip temel testindeki davranisin aynisi).
//
// Mimari : yinelemeli, saat basina 1 tur. 25 MHz cekirdek saati (Hornet ile ayni).
// Gecikme: anahtar genisletme 10 cevrim; sifreleme 10 cevrim (enc_start -> done),
//          trig bu 10 tur boyunca yuksek.
//
// Bayt duzeni (FIPS-197 / dokuman ile ayni):
//   128-bit vektorun en anlamli bayti (bit [127:120]) = host'un gonderdigi 1. bayt.
//   key  = 2b7e151628aed2a6abf7158809cf4f3c  (firmware acilis anahtari)
//   pt   = 6bc1bee22e409f96e93d7e117393172a
//   ct   = 3ad77bb40d7a3660a89ecaf32466ef97  (SP800-38A; firmware acilis self-test)
//==============================================================================
module aes128_core (
    input  wire         clk,          // 25 MHz cekirdek saati
    input  wire         rst,          // senkron, aktif-yuksek
    input  wire         key_load,     // 1 cevrimlik darbe: `key`den tur anahtari uret
    input  wire [127:0] key,
    input  wire         enc_start,    // 1 cevrimlik darbe: `plaintext`i sifrele
    input  wire [127:0] plaintext,
    output reg          key_ready,    // tur anahtarlari hazir
    output reg          busy,         // sifreleme suruyor
    output reg          done,         // 1 cevrimlik darbe, ciphertext gecerli
    output wire         trig,         // SCA tetikleme: sifreleme boyunca yuksek
    output reg  [127:0] ciphertext
);

    //--------------------------------------------------------------------------
    // Kombinasyonel AES fonksiyonlari
    //--------------------------------------------------------------------------
    function [7:0] sbox(input [7:0] a);
        case (a)
            8'h00:sbox=8'h63;  8'h01:sbox=8'h7c;  8'h02:sbox=8'h77;  8'h03:sbox=8'h7b;  8'h04:sbox=8'hf2;  8'h05:sbox=8'h6b;  8'h06:sbox=8'h6f;  8'h07:sbox=8'hc5;
            8'h08:sbox=8'h30;  8'h09:sbox=8'h01;  8'h0a:sbox=8'h67;  8'h0b:sbox=8'h2b;  8'h0c:sbox=8'hfe;  8'h0d:sbox=8'hd7;  8'h0e:sbox=8'hab;  8'h0f:sbox=8'h76;
            8'h10:sbox=8'hca;  8'h11:sbox=8'h82;  8'h12:sbox=8'hc9;  8'h13:sbox=8'h7d;  8'h14:sbox=8'hfa;  8'h15:sbox=8'h59;  8'h16:sbox=8'h47;  8'h17:sbox=8'hf0;
            8'h18:sbox=8'had;  8'h19:sbox=8'hd4;  8'h1a:sbox=8'ha2;  8'h1b:sbox=8'haf;  8'h1c:sbox=8'h9c;  8'h1d:sbox=8'ha4;  8'h1e:sbox=8'h72;  8'h1f:sbox=8'hc0;
            8'h20:sbox=8'hb7;  8'h21:sbox=8'hfd;  8'h22:sbox=8'h93;  8'h23:sbox=8'h26;  8'h24:sbox=8'h36;  8'h25:sbox=8'h3f;  8'h26:sbox=8'hf7;  8'h27:sbox=8'hcc;
            8'h28:sbox=8'h34;  8'h29:sbox=8'ha5;  8'h2a:sbox=8'he5;  8'h2b:sbox=8'hf1;  8'h2c:sbox=8'h71;  8'h2d:sbox=8'hd8;  8'h2e:sbox=8'h31;  8'h2f:sbox=8'h15;
            8'h30:sbox=8'h04;  8'h31:sbox=8'hc7;  8'h32:sbox=8'h23;  8'h33:sbox=8'hc3;  8'h34:sbox=8'h18;  8'h35:sbox=8'h96;  8'h36:sbox=8'h05;  8'h37:sbox=8'h9a;
            8'h38:sbox=8'h07;  8'h39:sbox=8'h12;  8'h3a:sbox=8'h80;  8'h3b:sbox=8'he2;  8'h3c:sbox=8'heb;  8'h3d:sbox=8'h27;  8'h3e:sbox=8'hb2;  8'h3f:sbox=8'h75;
            8'h40:sbox=8'h09;  8'h41:sbox=8'h83;  8'h42:sbox=8'h2c;  8'h43:sbox=8'h1a;  8'h44:sbox=8'h1b;  8'h45:sbox=8'h6e;  8'h46:sbox=8'h5a;  8'h47:sbox=8'ha0;
            8'h48:sbox=8'h52;  8'h49:sbox=8'h3b;  8'h4a:sbox=8'hd6;  8'h4b:sbox=8'hb3;  8'h4c:sbox=8'h29;  8'h4d:sbox=8'he3;  8'h4e:sbox=8'h2f;  8'h4f:sbox=8'h84;
            8'h50:sbox=8'h53;  8'h51:sbox=8'hd1;  8'h52:sbox=8'h00;  8'h53:sbox=8'hed;  8'h54:sbox=8'h20;  8'h55:sbox=8'hfc;  8'h56:sbox=8'hb1;  8'h57:sbox=8'h5b;
            8'h58:sbox=8'h6a;  8'h59:sbox=8'hcb;  8'h5a:sbox=8'hbe;  8'h5b:sbox=8'h39;  8'h5c:sbox=8'h4a;  8'h5d:sbox=8'h4c;  8'h5e:sbox=8'h58;  8'h5f:sbox=8'hcf;
            8'h60:sbox=8'hd0;  8'h61:sbox=8'hef;  8'h62:sbox=8'haa;  8'h63:sbox=8'hfb;  8'h64:sbox=8'h43;  8'h65:sbox=8'h4d;  8'h66:sbox=8'h33;  8'h67:sbox=8'h85;
            8'h68:sbox=8'h45;  8'h69:sbox=8'hf9;  8'h6a:sbox=8'h02;  8'h6b:sbox=8'h7f;  8'h6c:sbox=8'h50;  8'h6d:sbox=8'h3c;  8'h6e:sbox=8'h9f;  8'h6f:sbox=8'ha8;
            8'h70:sbox=8'h51;  8'h71:sbox=8'ha3;  8'h72:sbox=8'h40;  8'h73:sbox=8'h8f;  8'h74:sbox=8'h92;  8'h75:sbox=8'h9d;  8'h76:sbox=8'h38;  8'h77:sbox=8'hf5;
            8'h78:sbox=8'hbc;  8'h79:sbox=8'hb6;  8'h7a:sbox=8'hda;  8'h7b:sbox=8'h21;  8'h7c:sbox=8'h10;  8'h7d:sbox=8'hff;  8'h7e:sbox=8'hf3;  8'h7f:sbox=8'hd2;
            8'h80:sbox=8'hcd;  8'h81:sbox=8'h0c;  8'h82:sbox=8'h13;  8'h83:sbox=8'hec;  8'h84:sbox=8'h5f;  8'h85:sbox=8'h97;  8'h86:sbox=8'h44;  8'h87:sbox=8'h17;
            8'h88:sbox=8'hc4;  8'h89:sbox=8'ha7;  8'h8a:sbox=8'h7e;  8'h8b:sbox=8'h3d;  8'h8c:sbox=8'h64;  8'h8d:sbox=8'h5d;  8'h8e:sbox=8'h19;  8'h8f:sbox=8'h73;
            8'h90:sbox=8'h60;  8'h91:sbox=8'h81;  8'h92:sbox=8'h4f;  8'h93:sbox=8'hdc;  8'h94:sbox=8'h22;  8'h95:sbox=8'h2a;  8'h96:sbox=8'h90;  8'h97:sbox=8'h88;
            8'h98:sbox=8'h46;  8'h99:sbox=8'hee;  8'h9a:sbox=8'hb8;  8'h9b:sbox=8'h14;  8'h9c:sbox=8'hde;  8'h9d:sbox=8'h5e;  8'h9e:sbox=8'h0b;  8'h9f:sbox=8'hdb;
            8'ha0:sbox=8'he0;  8'ha1:sbox=8'h32;  8'ha2:sbox=8'h3a;  8'ha3:sbox=8'h0a;  8'ha4:sbox=8'h49;  8'ha5:sbox=8'h06;  8'ha6:sbox=8'h24;  8'ha7:sbox=8'h5c;
            8'ha8:sbox=8'hc2;  8'ha9:sbox=8'hd3;  8'haa:sbox=8'hac;  8'hab:sbox=8'h62;  8'hac:sbox=8'h91;  8'had:sbox=8'h95;  8'hae:sbox=8'he4;  8'haf:sbox=8'h79;
            8'hb0:sbox=8'he7;  8'hb1:sbox=8'hc8;  8'hb2:sbox=8'h37;  8'hb3:sbox=8'h6d;  8'hb4:sbox=8'h8d;  8'hb5:sbox=8'hd5;  8'hb6:sbox=8'h4e;  8'hb7:sbox=8'ha9;
            8'hb8:sbox=8'h6c;  8'hb9:sbox=8'h56;  8'hba:sbox=8'hf4;  8'hbb:sbox=8'hea;  8'hbc:sbox=8'h65;  8'hbd:sbox=8'h7a;  8'hbe:sbox=8'hae;  8'hbf:sbox=8'h08;
            8'hc0:sbox=8'hba;  8'hc1:sbox=8'h78;  8'hc2:sbox=8'h25;  8'hc3:sbox=8'h2e;  8'hc4:sbox=8'h1c;  8'hc5:sbox=8'ha6;  8'hc6:sbox=8'hb4;  8'hc7:sbox=8'hc6;
            8'hc8:sbox=8'he8;  8'hc9:sbox=8'hdd;  8'hca:sbox=8'h74;  8'hcb:sbox=8'h1f;  8'hcc:sbox=8'h4b;  8'hcd:sbox=8'hbd;  8'hce:sbox=8'h8b;  8'hcf:sbox=8'h8a;
            8'hd0:sbox=8'h70;  8'hd1:sbox=8'h3e;  8'hd2:sbox=8'hb5;  8'hd3:sbox=8'h66;  8'hd4:sbox=8'h48;  8'hd5:sbox=8'h03;  8'hd6:sbox=8'hf6;  8'hd7:sbox=8'h0e;
            8'hd8:sbox=8'h61;  8'hd9:sbox=8'h35;  8'hda:sbox=8'h57;  8'hdb:sbox=8'hb9;  8'hdc:sbox=8'h86;  8'hdd:sbox=8'hc1;  8'hde:sbox=8'h1d;  8'hdf:sbox=8'h9e;
            8'he0:sbox=8'he1;  8'he1:sbox=8'hf8;  8'he2:sbox=8'h98;  8'he3:sbox=8'h11;  8'he4:sbox=8'h69;  8'he5:sbox=8'hd9;  8'he6:sbox=8'h8e;  8'he7:sbox=8'h94;
            8'he8:sbox=8'h9b;  8'he9:sbox=8'h1e;  8'hea:sbox=8'h87;  8'heb:sbox=8'he9;  8'hec:sbox=8'hce;  8'hed:sbox=8'h55;  8'hee:sbox=8'h28;  8'hef:sbox=8'hdf;
            8'hf0:sbox=8'h8c;  8'hf1:sbox=8'ha1;  8'hf2:sbox=8'h89;  8'hf3:sbox=8'h0d;  8'hf4:sbox=8'hbf;  8'hf5:sbox=8'he6;  8'hf6:sbox=8'h42;  8'hf7:sbox=8'h68;
            8'hf8:sbox=8'h41;  8'hf9:sbox=8'h99;  8'hfa:sbox=8'h2d;  8'hfb:sbox=8'h0f;  8'hfc:sbox=8'hb0;  8'hfd:sbox=8'h54;  8'hfe:sbox=8'hbb;  8'hff:sbox=8'h16;
            default: sbox = 8'h00;
        endcase
    endfunction

    function [7:0] xtime(input [7:0] b);
        xtime = {b[6:0], 1'b0} ^ (8'h1b & {8{b[7]}});
    endfunction

    function [31:0] subword(input [31:0] w);
        subword = {sbox(w[31:24]), sbox(w[23:16]), sbox(w[15:8]), sbox(w[7:0])};
    endfunction

    function [31:0] rotword(input [31:0] w);
        rotword = {w[23:0], w[31:24]};
    endfunction

    // Bir sonraki tur anahtari (FIPS-197 anahtar genisletme, 128-bit adim)
    function [127:0] key_next(input [127:0] k, input [7:0] rc);
        reg [31:0] w0, w1, w2, w3, t;
        begin
            w0 = k[127:96]; w1 = k[95:64]; w2 = k[63:32]; w3 = k[31:0];
            t  = subword(rotword(w3)) ^ {rc, 24'h000000};
            w0 = w0 ^ t;  w1 = w1 ^ w0;  w2 = w2 ^ w1;  w3 = w3 ^ w2;
            key_next = {w0, w1, w2, w3};
        end
    endfunction

    function [127:0] sub_bytes(input [127:0] s);
        sub_bytes = {sbox(s[127:120]), sbox(s[119:112]), sbox(s[111:104]), sbox(s[103:96]), sbox(s[95:88]), sbox(s[87:80]), sbox(s[79:72]), sbox(s[71:64]), sbox(s[63:56]), sbox(s[55:48]), sbox(s[47:40]), sbox(s[39:32]), sbox(s[31:24]), sbox(s[23:16]), sbox(s[15:8]), sbox(s[7:0])};
    endfunction

    // ShiftRows: satir r, r bayt sola dondurulur
    function [127:0] shift_rows(input [127:0] s);
        shift_rows = {s[127:120], s[ 87: 80], s[ 47: 40], s[  7:  0],
                      s[ 95: 88], s[ 55: 48], s[ 15:  8], s[103: 96],
                      s[ 63: 56], s[ 23: 16], s[111:104], s[ 71: 64],
                      s[ 31: 24], s[119:112], s[ 79: 72], s[ 39: 32]};
    endfunction

    function [31:0] mix_column(input [31:0] col);
        reg [7:0] a0, a1, a2, a3;
        begin
            a0 = col[31:24]; a1 = col[23:16]; a2 = col[15:8]; a3 = col[7:0];
            mix_column[31:24] = xtime(a0) ^ (xtime(a1) ^ a1) ^ a2 ^ a3;
            mix_column[23:16] = a0 ^ xtime(a1) ^ (xtime(a2) ^ a2) ^ a3;
            mix_column[15:8]  = a0 ^ a1 ^ xtime(a2) ^ (xtime(a3) ^ a3);
            mix_column[7:0]   = (xtime(a0) ^ a0) ^ a1 ^ a2 ^ xtime(a3);
        end
    endfunction

    // Tam tur: SubBytes -> ShiftRows -> (MixColumns) -> AddRoundKey
    function [127:0] aes_round(input [127:0] s, input [127:0] rk, input last);
        reg [127:0] sr;
        begin
            sr = shift_rows(sub_bytes(s));
            aes_round = (last ? sr
                              : {mix_column(sr[127:96]), mix_column(sr[95:64]),
                                 mix_column(sr[63:32]),  mix_column(sr[31:0])}) ^ rk;
        end
    endfunction

    //--------------------------------------------------------------------------
    // Tur anahtari saklama
    //--------------------------------------------------------------------------
    reg [127:0] rk [0:10];

    //--------------------------------------------------------------------------
    // Anahtar genisletme FSM (trigger disi)
    //--------------------------------------------------------------------------
    reg        ks_busy;
    reg [3:0]  ks_i;
    reg [7:0]  rcon;

    //--------------------------------------------------------------------------
    // Sifreleme FSM
    //--------------------------------------------------------------------------
    reg [127:0] state;
    reg [3:0]   enc_i;

    assign trig = busy;

    always @(posedge clk) begin
        if (rst) begin
            key_ready  <= 1'b0;
            ks_busy    <= 1'b0;
            ks_i       <= 4'd0;
            rcon       <= 8'h01;
            busy       <= 1'b0;
            done       <= 1'b0;
            enc_i      <= 4'd0;
            state      <= 128'd0;
            ciphertext <= 128'd0;
        end else begin
            done <= 1'b0;

            // ----- Anahtar genisletme -----
            if (key_load) begin
                rk[0]     <= key;
                ks_i      <= 4'd1;
                rcon      <= 8'h01;
                ks_busy   <= 1'b1;
                key_ready <= 1'b0;
            end else if (ks_busy) begin
                rk[ks_i] <= key_next(rk[ks_i-1], rcon);
                rcon     <= xtime(rcon);
                if (ks_i == 4'd10) begin
                    ks_busy   <= 1'b0;
                    key_ready <= 1'b1;
                end else begin
                    ks_i <= ks_i + 4'd1;
                end
            end

            // ----- Sifreleme -----
            if (enc_start && key_ready && !busy && !ks_busy) begin
                state <= plaintext ^ rk[0];   // tur 0: AddRoundKey
                enc_i <= 4'd1;
                busy  <= 1'b1;
            end else if (busy) begin
                if (enc_i == 4'd10) begin
                    ciphertext <= aes_round(state, rk[10], 1'b1);
                    busy       <= 1'b0;
                    done       <= 1'b1;
                end else begin
                    state <= aes_round(state, rk[enc_i], 1'b0);
                    enc_i <= enc_i + 4'd1;
                end
            end
        end
    end

endmodule
