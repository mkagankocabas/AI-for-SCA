# AI-for-SCA

İTÜ HORNET (RISC-V) / Nexys 4 DDR üzerinde AES-128 EM yan-kanal (SCA) hedefleri.

| Klasör | İçerik | Durum |
|---|---|---|
| `/` (kök) | Hornet SoC + yazılım AES firmware'i, UART `v`/`k`/`p` | xsim PASS |
| `aes_sca_hw/` | Donanım AES-128 (RTL), bağımsız UART hedefi + bitstream | xsim PASS, bitstream hazır |

## Sonuçlar — 10.12.2026, Vivado 2026.1

### Donanım AES (`aes_sca_hw/`)
- Hedef: `xc7a100tcsg324-1` (Nexys 4 DDR), çekirdek saati 25 MHz, şifreleme 10 çevrim (400 ns)
- `tb_aes128_core`: PASS — 7 bilinen-cevap vektörü (FIPS-197 Ek B, Ek C.1; SP800-38A F.1.1 ×4; sıfır vektörü), tetik/gecikme, anahtarsız başlatma, işlem ortası reset
- `tb_aes_sca_top`: PASS — UART U1–U6 (açılış `R`, `v`→`H`, `k`→`K`, 2 şifreleme + tetik, geçersiz komut→`E`)
- Sentez / implementasyon / bitstream: 0 hata, 0 kritik uyarı, DRC 0 ihlal, routing hatası 0
- Zamanlama: tüm kısıtlar sağlandı — WNS +8.161 ns, WHS +0.137 ns
- Kaynak: LUT 1896 (%2.99), FF 2181 (%1.72), BRAM 4, DSP 0, IO 21
- Güç (tahmini): 0.112 W
- Lisans: Vivado BASIC
- Bitstream: `aes_sca_hw/output/aes_sca_hw.bit` — SHA-256 `4ab41c90a31d5212a737d4d474e5bea6da7bc8b01217d05f3abc16fb942070aa`
- Loglar: `aes_sca_hw/logs/` (`sim/`, `synth_1/`, `impl_1/`, `summary/`)

### Hornet yazılım AES (kök)
- Firmware: RISC-V GCC → `aes_sca.elf` (text 3380 B)
- xsim: UART çıkışı 35/35 bayt beklenenle aynı (`R`, `H`, `K`, 2 × 16 bayt ciphertext) → PASS
- Loglar: `logs/hornet_sw_sim/`

### Referans model
- `test/aes_ref.py` (= `aes_sca_hw/sw/aes_ref.py`): `cryptography` kütüphanesine karşı 2000 rastgele vektör, 0 uyuşmazlık

## Çalıştırma

| Sistem | Kartta çalışır mı | Çalıştırılacak dosya | Tetik pini |
|---|---|---|---|
| Donanım AES (`aes_sca_hw/`) | Evet, hazır bitstream | `aes_sca_hw/program.bat` | PMOD JC1 |
| Hornet yazılım AES (kök) | Bu repoda yalnızca simülasyon | `run_all.bat` (derleme + sim) | PMOD JA1 (Hornet GPIO 24) |

Hornet yazılım AES'i kartta çalıştırmak için labın Hornet bitstream'i (bootloader'lı) + `sw/examples/aes-uart-fpga/aes_sca_main.c` firmware'i gerekir; Hornet kart tepe modülü/XDC bu repoda yok.

Kart üzerinde UART kontrolü (osiloskopsuz): `python test/aes_collect.py --port COM4 --n 1000` (pyserial gerekir). MATLAB aynı COM portunu kullanırken çalıştırılmaz.

## Yapılmadı
- Kart üzerinde UART testi ve EM iz toplama (0 iz)
- Donanım AES'in Hornet'e MMIO entegrasyonu
- Hornet için kart tepe modülü / XDC / bitstream
