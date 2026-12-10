# aes_sca_hw — Donanım AES-128 SCA hedefi (Nexys 4 DDR)

Ek çalışma. Ana sistem kök klasördeki Hornet yazılım AES'tir.

FPGA'da yalnızca AES-128 devresi + UART + tetik çalışır. İşlemci (Hornet) ve yazılım yoktur.

## Çalıştırma

| Dosya | Ne yapar |
|---|---|
| `program.bat` | Hazır `output/aes_sca_hw.bit`'i karta yükler |
| `sim.bat` | 2 simülasyonu çalıştırır (`SIM_RESULT: PASS` beklenir) |
| `build.bat` | Simülasyon + sentez + bitstream'i yeniden üretir |

Gerekenler: Vivado 2026.1 (BASIC lisans). Sadece karta yüklemek için Vivado Lab Edition yeterli. Bitstream RAM'e yüklenir; kart kapanınca silinir.

## Bağlantılar

| Sinyal | Nexys 4 DDR | Nereye |
|---|---|---|
| `TRIG_OUT` | PMOD JC pin 1 (K1) | Osiloskop AUX In, 1.5 V yükselen kenar |
| GND | PMOD JC pin 5 | AUX In toprak |
| UART | micro-USB (PROG/UART), 115200 8N1 | PC COM portu |
| Reset | CPU_RESET düğmesi | Yeniden başlatır, açılışta `R` gönderir |

## UART protokolü

| PC → FPGA | FPGA → PC |
|---|---|
| `v` | `H` |
| `k` + 16 bayt anahtar | `K` |
| `p` + 16 bayt açık metin | 16 bayt şifreli metin (tetikli) |
| diğer | `E` |
| (açılış) | `R` self-test geçti / `X` kaldı |

Baytlar en anlamlı bayt önce (FIPS-197 sırası).

## Özellikler

- Çekirdek saati 25 MHz (100 MHz / 4); şifreleme 10 çevrim = 400 ns; tetik bu süre boyunca yüksek
- Anahtar genişletme `k` komutunda yapılır, tetik penceresinde çalışmaz
- Açılış self-test: anahtar `2b7e1516…09cf4f3c`, açık metin `6bc1bee2…7393172a` → `3ad77bb4…2466ef97`
- LED1 self-test geçti, LED0 anahtar hazır, LED4–11 şifreleme sayacı

## Dosyalar

| Yol | İçerik |
|---|---|
| `rtl/aes128_core.v` | AES-128 çekirdeği |
| `rtl/aes_sca_top.v` | Bitstream'in tepe modülü (UART + tetik) |
| `rtl/uart_rx.v`, `rtl/uart_tx.v` | UART |
| `constraints/nexys4ddr_sca.xdc` | Pinler |
| `tb/` | Testbench'ler |
| `scripts/` | Vivado Tcl (proje, build, programlama) |
| `sw/aes_ref.py` | Python referans AES |
| `output/aes_sca_hw.bit` | Bitstream |
| `logs/` | Simülasyon, sentez, implementasyon logları |
| `rtl/aes_mmio.v`, `firmware/` | Hornet'e bağlamak için (bitstream'de yok, test edilmedi) |

Sonuç özeti: kök `README.md`.
