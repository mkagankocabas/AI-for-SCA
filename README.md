# AI-for-SCA

İTÜ GSTL EM yan-kanal düzeneği için AES-128 hedefleri. Kart: Nexys 4 DDR (Artix-7 XC7A100T). **Ana sistem: Hornet RISC-V üzerinde yazılım AES.**

Ortak UART protokolü (115200 8N1), MATLAB toplama kodu hepsinde değişmeden çalışır:

| PC → FPGA | FPGA → PC |
|---|---|
| `v` | `H` |
| `k` + 16 bayt anahtar | `K` |
| `p` + 16 bayt açık metin | 16 bayt şifreli metin (tetikli) |
| diğer | `E` |
| (açılış) | `R` self-test geçti / `X` kaldı |

---

## 1. Yazılım AES — Hornet RISC-V (ana sistem)

**Mantık:** STM32 veri setindeki AES mikrodenetleyicide yazılımla çalışıyor. RISC-V karşılığı için AES, Hornet işlemcisinde C koduyla çalışır; sızıntı tipi (bayt bayt S-box) ve SCAAML saldırı noktaları aynı kalır.

Firmware: `sw/examples/aes-uart-fpga/aes_sca_main.c` — AES-128 + UART protokolü + tetik.
Tetik: şifreleme boyunca GPIO 24 yüksek → **PMOD JA1** (LED0 ayna). Şifreleme ~170 µs.

### 1A. Firmware gömülü Hornet bitstream'i

Hornet SoC + AES firmware'i tek bitstream'de; yüklenince çalışır.

| Dosya | Ne yapar |
|---|---|
| `build_bitstream.bat` | Firmware'i derler (yoksa), kart tepe modülü simülasyonu + sentez + `output/hornet_aes_sw.bit` |
| `program.bat` | `output/hornet_aes_sw.bit`'i karta yükler |
| `fpga/hornet_nexys4ddr_top.v` | Kart tepe modülü: 100→25 MHz, UART C4/D4, gpio[31:24]→PMOD JA, gpio[15:0]→LED |
| `fpga/hornet_nexys4ddr.xdc` | Pinler |
| `fpga/tb_hornet_nexys4ddr_top.sv` | Gerçek 115200 baud ile `R`, `H`, `K`, 2 şifreleme + JA1 tetik, `E` testi |

Durum: kaynaklar ve build scripti hazır; bitstream henüz üretilmedi, kartta test edilmedi.

### 1B. Labın Hornet bitstream'i + firmware yükleme

Kartta labın Hornet bitstream'i varsa yalnızca firmware değişir.

1. `run_all.bat` — firmware'i derler (`build/aes_sca.elf`) ve Hornet + firmware'i xsim'de doğrular
2. Firmware'i labın yöntemiyle (bootloader/UART) yükle
3. Tetik pinini labın bitstream'ine göre doğrula: firmware GPIO 24 kullanır (JA = gpio[31:24] ise JA1). GSTL'in eski Hornet tasarımında tetik JA8'dedir.

### Ortak doğrulama

| Yol | |
|---|---|
| `run_all.bat` | Derleme + xsim, sonuç `reports/RESULT.txt` |
| `test/aes_collect.py` | Kartta UART kontrolü (osiloskopsuz, MATLAB kapalıyken): `python test/aes_collect.py --port COM4 --n 1000` |
| `test/aes_ref.py` | Referans AES |
| `logs/hornet_sw_sim/` | Derleme + simülasyon logları |

Sonuç (10.12.2026, Vivado 2026.1):
- Firmware `aes_sca.elf`, text 3380 B
- xsim: UART çıkışı 35/35 bayt beklenenle aynı (`R`, `H`, `K`, 2 × 16 bayt ciphertext) → PASS
- `test/aes_ref.py`: `cryptography` kütüphanesine karşı 2000 rastgele vektör, 0 uyuşmazlık

---

## 2. Donanım AES — FPGA devresi (ek çalışma, `aes_sca_hw/`)

**Mantık:** AES işlemcide değil, doğrudan FPGA mantığında bir devre olarak çalışır; işlemci ve yazılım yoktur. Bir blok 10 saat çevriminde (400 ns) biter, tetiği devre üretir. Sızıntı tipi yazılım AES'ten farklıdır; STM32 veri setiyle birebir kıyas için uygun değildir.

- `aes_sca_hw/program.bat` — hazır bitstream'i yükler (`sim.bat` simülasyon, `build.bat` yeniden derleme)
- Tetik: **PMOD JC1** (K1) → AUX In, GND: PMOD JC5
- Ayrıntı: `aes_sca_hw/README.md`

Sonuç (10.12.2026, Vivado 2026.1, BASIC lisans):
- `tb_aes128_core` PASS (7 bilinen-cevap vektörü, tetik/gecikme, reset testleri); `tb_aes_sca_top` PASS (UART U1–U6)
- Sentez / implementasyon / bitstream: 0 hata, 0 kritik uyarı, DRC 0 ihlal; zamanlama sağlandı (WNS +8.161 ns)
- Kaynak: LUT 1896 (%2.99), FF 2181 (%1.72), BRAM 4, IO 21; güç ~0.112 W
- Bitstream: `aes_sca_hw/output/aes_sca_hw.bit` (SHA-256 `4ab41c90a31d5212a737d4d474e5bea6da7bc8b01217d05f3abc16fb942070aa`)
- Loglar: `aes_sca_hw/logs/`

---

## Yapılmadı
- Kart üzerinde EM iz toplama (henüz 0 iz)
- 1A bitstream üretimi ve kart testi
