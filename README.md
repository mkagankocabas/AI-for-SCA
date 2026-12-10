# AI-for-SCA

İTÜ GSTL EM yan-kanal düzeneği için AES-128 hedefleri. Kart: Nexys 4 DDR (Artix-7 XC7A100T). İki ayrı sistem var; **ana sistem yazılım AES'tir**.

Ortak UART protokolü (115200 8N1), MATLAB toplama kodu ikisinde de değişmeden çalışır:

| PC → FPGA | FPGA → PC |
|---|---|
| `v` | `H` |
| `k` + 16 bayt anahtar | `K` |
| `p` + 16 bayt açık metin | 16 bayt şifreli metin (tetikli) |
| diğer | `E` |
| (açılış) | `R` self-test geçti / `X` kaldı |

---

## 1. Yazılım AES — Hornet RISC-V (ana sistem, kök klasör)

**Mantık:** STM32 veri setindeki AES mikrodenetleyicide yazılımla çalışıyor. Aynı veri setinin RISC-V karşılığı için AES, Hornet işlemcisinde C koduyla çalıştırılır. Sızıntı tipi (bayt bayt S-box) ve SCAAML saldırı noktaları STM32 ile aynı kalır.

**İçerik**
| Yol | |
|---|---|
| `sw/examples/aes-uart-fpga/aes_sca_main.c` | Firmware: AES-128 + UART protokolü + tetik |
| `rtl/` | Hornet RV32IMF SoC (GSTL-ITU) |
| `tb/soc_tb.sv`, `sim.tcl` | Hornet + firmware simülasyonu |
| `test/` | `aes_ref.py` referans AES, `aes_collect.py` UART toplama/doğrulama, beklenen çıktılar |
| `logs/hornet_sw_sim/` | Derleme + simülasyon logları |

**Çalıştırma**
- `run_all.bat` — firmware'i derler (RISC-V GCC) ve Vivado xsim'de çalıştırır, sonuç `reports/RESULT.txt`
- Kartta: labın Hornet bitstream'i (bootloader'lı) yüklenir, firmware labın yöntemiyle yüklenir. Hornet kart tepe modülü / XDC bu repoda yok.
- Tetik: GPIO 24 → **PMOD JA1** → osiloskop AUX In. Şifreleme süresi ~170 µs.
- UART kontrolü (osiloskopsuz, MATLAB kapalıyken): `python test/aes_collect.py --port COM4 --n 1000`

**Sonuç (10.12.2026, Vivado 2026.1)**
- Firmware: `aes_sca.elf`, text 3380 B
- xsim: UART çıkışı 35/35 bayt beklenenle aynı (`R`, `H`, `K`, 2 × 16 bayt ciphertext) → PASS
- Referans `test/aes_ref.py`: `cryptography` kütüphanesine karşı 2000 rastgele vektör, 0 uyuşmazlık

---

## 2. Donanım AES — FPGA devresi (ek çalışma, `aes_sca_hw/`)

**Mantık:** AES işlemcide değil, doğrudan FPGA mantığında bir devre olarak çalışır; işlemci ve yazılım yoktur. Aynı UART protokolüyle donanım AES'in EM izlerini karşılaştırmak için. Bir blok 10 saat çevriminde (400 ns) biter, tetiği devre üretir. Sızıntı tipi yazılım AES'ten farklıdır; STM32 veri setiyle birebir kıyas için uygun değildir.

**Çalıştırma**
- `aes_sca_hw/program.bat` — hazır bitstream'i karta yükler (`sim.bat` simülasyon, `build.bat` yeniden derleme)
- Tetik: **PMOD JC1** (K1) → AUX In, GND: PMOD JC5
- Ayrıntı: `aes_sca_hw/README.md`

**Sonuç (10.12.2026, Vivado 2026.1, BASIC lisans)**
- `tb_aes128_core` PASS (7 bilinen-cevap vektörü, tetik/gecikme, reset testleri); `tb_aes_sca_top` PASS (UART U1–U6)
- Sentez / implementasyon / bitstream: 0 hata, 0 kritik uyarı, DRC 0 ihlal; zamanlama sağlandı (WNS +8.161 ns)
- Kaynak: LUT 1896 (%2.99), FF 2181 (%1.72), BRAM 4, IO 21; güç ~0.112 W
- Bitstream: `aes_sca_hw/output/aes_sca_hw.bit` (SHA-256 `4ab41c90a31d5212a737d4d474e5bea6da7bc8b01217d05f3abc16fb942070aa`)
- Loglar: `aes_sca_hw/logs/`

---

## Yapılmadı
- Kart üzerinde EM iz toplama (henüz 0 iz)
- Hornet için kart tepe modülü / XDC / bitstream (labınki kullanılacak)
