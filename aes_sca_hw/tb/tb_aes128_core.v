`timescale 1ns / 1ps
//==============================================================================
// tb_aes128_core.v  -  aes128_core (SCA donanim AES) icin kendini denetleyen TB
//
// T1 FIPS-197 ve NIST SP800-38A bilinen-cevap vektorleri
// T2 Tetikleme (trig) zamanlamasi ve sifreleme gecikmesi (11 cevrim)
// T3 key_ready olmadan enc_start yok sayilmali
// T4 Islem ortasinda reset, ardindan dogru calisma
// Son satir: SIM_RESULT: PASS  veya  SIM_RESULT: FAIL
//==============================================================================
module tb_aes128_core;

    localparam integer NVEC = 7;

    reg          clk = 1'b0;
    reg          rst = 1'b1;
    reg          key_load = 1'b0;
    reg          enc_start = 1'b0;
    reg  [127:0] key = 128'd0;
    reg  [127:0] pt  = 128'd0;
    wire         key_ready, busy, done, trig;
    wire [127:0] ct;

    always #20 clk = ~clk;   // 25 MHz

    aes128_core dut (
        .clk(clk), .rst(rst),
        .key_load(key_load), .key(key),
        .enc_start(enc_start), .plaintext(pt),
        .key_ready(key_ready), .busy(busy), .done(done),
        .trig(trig), .ciphertext(ct)
    );

    reg [127:0] tv_key [0:NVEC-1];
    reg [127:0] tv_pt  [0:NVEC-1];
    reg [127:0] tv_ct  [0:NVEC-1];

    integer errors = 0;
    integer i, lat;

    initial begin
        // FIPS-197 Ek C.1
        tv_key[0]=128'h000102030405060708090a0b0c0d0e0f;
        tv_pt [0]=128'h00112233445566778899aabbccddeeff;
        tv_ct [0]=128'h69c4e0d86a7b0430d8cdb78070b4c55a;
        // FIPS-197 Ek B
        tv_key[1]=128'h2b7e151628aed2a6abf7158809cf4f3c;
        tv_pt [1]=128'h3243f6a8885a308d313198a2e0370734;
        tv_ct [1]=128'h3925841d02dc09fbdc118597196a0b32;
        // SP800-38A F.1.1 ECB-AES128 blok 1..4  (acilis/self-test vektoru dahil)
        tv_key[2]=128'h2b7e151628aed2a6abf7158809cf4f3c;
        tv_pt [2]=128'h6bc1bee22e409f96e93d7e117393172a;
        tv_ct [2]=128'h3ad77bb40d7a3660a89ecaf32466ef97;
        tv_key[3]=128'h2b7e151628aed2a6abf7158809cf4f3c;
        tv_pt [3]=128'hae2d8a571e03ac9c9eb76fac45af8e51;
        tv_ct [3]=128'hf5d3d58503b9699de785895a96fdbaaf;
        tv_key[4]=128'h2b7e151628aed2a6abf7158809cf4f3c;
        tv_pt [4]=128'h30c81c46a35ce411e5fbc1191a0a52ef;
        tv_ct [4]=128'h43b1cd7f598ece23881b00e3ed030688;
        tv_key[5]=128'h2b7e151628aed2a6abf7158809cf4f3c;
        tv_pt [5]=128'hf69f2445df4f9b17ad2b417be66c3710;
        tv_ct [5]=128'h7b0c785e27e8ad3f8223207104725dd4;
        // sinir: tum sifir
        tv_key[6]=128'h00000000000000000000000000000000;
        tv_pt [6]=128'h00000000000000000000000000000000;
        tv_ct [6]=128'h66e94bd4ef8a2c3b884cfa59ca342b2e;
    end

    // Zaman asimi korumasi
    initial begin
        #500000;
        $display("HATA: zaman asimi");
        $display("SIM_RESULT: FAIL");
        $finish;
    end

    task load_key(input [127:0] k);
        begin
            @(negedge clk); key = k; key_load = 1'b1;
            @(negedge clk); key_load = 1'b0;
            while (!key_ready) @(negedge clk);
        end
    endtask

    initial begin
        $display("==============================================================");
        $display(" DONANIM AES-128 (SCA) cekirdek dogrulamasi  tb_aes128_core");
        $display("==============================================================");
        repeat (3) @(negedge clk);
        rst = 1'b0;
        @(negedge clk);

        //------------------------------------------------------------------
        // T1: bilinen-cevap vektorleri
        //------------------------------------------------------------------
        $display("");
        $display("T1: FIPS-197 / SP800-38A bilinen-cevap vektorleri");
        for (i = 0; i < NVEC; i = i + 1) begin
            load_key(tv_key[i]);
            @(negedge clk); pt = tv_pt[i]; enc_start = 1'b1;
            @(negedge clk); enc_start = 1'b0;
            while (!done) @(negedge clk);
            if (ct !== tv_ct[i]) begin
                $display("  [HATA] vektor %0d: ct=%032h beklenen=%032h", i, ct, tv_ct[i]);
                errors = errors + 1;
            end else begin
                $display("  vektor %0d OK  ct=%032h", i, ct);
            end
        end

        //------------------------------------------------------------------
        // T2: tetikleme zamanlamasi ve gecikme
        //------------------------------------------------------------------
        $display("");
        $display("T2: tetikleme (trig) ve sifreleme gecikmesi");
        load_key(tv_key[0]);
        @(negedge clk); pt = tv_pt[0]; enc_start = 1'b1;
        @(negedge clk); enc_start = 1'b0;
        // trig, sifreleme boyunca yuksek olmali; dusunce done gelmeli
        lat = 0;
        while (!done) begin
            if (!trig) begin
                $display("  [HATA] sifreleme sirasinda trig dustu (cevrim %0d)", lat);
                errors = errors + 1;
            end
            lat = lat + 1;
            @(negedge clk);
        end
        $display("  gecikme = %0d cevrim (enc_start -> done; 10 AES turu)", lat);
        if (lat < 9 || lat > 12) begin
            $display("  [HATA] gecikme beklenen araligin disinda (9..12)", lat);
            errors = errors + 1;
        end
        @(negedge clk);
        if (trig) begin
            $display("  [HATA] done sonrasi trig hala yuksek");
            errors = errors + 1;
        end else begin
            $display("  trig sifreleme disinda dusuk (zero-jitter pencere)");
        end

        //------------------------------------------------------------------
        // T3: key_ready olmadan enc_start yok sayilmali
        //------------------------------------------------------------------
        $display("");
        $display("T3: anahtar yuklenmeden gelen enc_start yok sayiliyor");
        rst = 1'b1; @(negedge clk); rst = 1'b0; @(negedge clk);
        pt = tv_pt[1]; enc_start = 1'b1;
        @(negedge clk); enc_start = 1'b0;
        repeat (15) @(negedge clk);
        if (busy || done) begin
            $display("  [HATA] anahtar yokken sifreleme basladi");
            errors = errors + 1;
        end else begin
            $display("  anahtarsiz enc_start guvenli sekilde yok sayildi");
        end

        //------------------------------------------------------------------
        // T4: islem ortasinda reset
        //------------------------------------------------------------------
        $display("");
        $display("T4: islem ortasinda reset, ardindan dogru calisma");
        load_key(tv_key[1]);
        @(negedge clk); pt = tv_pt[1]; enc_start = 1'b1;
        @(negedge clk); enc_start = 1'b0;
        repeat (4) @(negedge clk);
        rst = 1'b1; @(negedge clk); rst = 1'b0; @(negedge clk);
        if (busy) begin
            $display("  [HATA] reset sonrasi busy=1"); errors = errors + 1;
        end
        load_key(tv_key[1]);
        @(negedge clk); pt = tv_pt[1]; enc_start = 1'b1;
        @(negedge clk); enc_start = 1'b0;
        while (!done) @(negedge clk);
        if (ct !== tv_ct[1]) begin
            $display("  [HATA] reset sonrasi ct=%032h", ct); errors = errors + 1;
        end else begin
            $display("  reset sonrasi islem dogru: %032h", ct);
        end

        //------------------------------------------------------------------
        $display("");
        $display("==============================================================");
        if (errors == 0) begin
            $display(" TUM TESTLER BASARILI");
            $display("SIM_RESULT: PASS");
        end else begin
            $display(" %0d HATA", errors);
            $display("SIM_RESULT: FAIL");
        end
        $display("==============================================================");
        $finish;
    end

endmodule
