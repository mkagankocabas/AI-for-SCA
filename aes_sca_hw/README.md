# Donanım AES-128 — İTÜ HORNET / Nexys 4 DDR EM Yan-Kanal (SCA) Hedefi

Bu depo, **Vivado'da tasarlanmış donanım (RTL) AES-128** çekirdeğini ve onu
`sca-common-tektronix` ölçüm düzeneğinde kullanmak için gereken her şeyi içerir.
Dokümantasyonda (`Tektronix_User_Manual`) tarif edilen mevcut sistem AES'i **Hornet
üzerinde yazılım olarak** çalıştırıyordu; bu teslim, aynı işi **FPGA mantığında
donanım olarak** yapan bir AES hedefi ekler.

| | |
|---|---|
| Algoritma | AES-128 şifreleme (FIPS-197) |
| Hedef kart | Nexys 4 DDR (Artix-7 XC7A100T), çekirdek saati 25 MHz (Hornet ile aynı) |
| Arayüz | USB-UART 115200 8N1, dokümandaki **Tablo 5** protokolü (`v`/`k`/`p`) |
| Tetikleme | `TRIG_OUT` = PMOD JC Pin 1 (FPGA K1) → osiloskop AUX In, zero-jitter |
| Doğrulama | Vivado xsim: FIPS-197/SP800-38A vektörleri + UART protokol + trigger → **PASS** |

> **Önemli ayrım:** Bu bir *şifreleme* çekirdeğidir — standart, kamuya açık bir
> kriptografik ilkel (FIPS-197). Yan-kanal araştırması, donanımın güvenliğini
> *değerlendirmek* içindir (korumasız AES'in sızdırdığını göstermek, sonra
> korumalı/maskelenmiş tasarımları doğrulamak). Buradaki "anahtar", deneyi yapan
> tarafından yüklenen bilinen bir anahtardır; ölçüm düzeneğini karakterize etmek
> ve SCAAML veri setini RISC-V platformunda üretmek için kullanılır.

---

## 1. Yazılım AES vs. Donanım AES — neden bu teslim?

| | Yazılım AES (mevcut) | **Donanım AES (bu teslim)** |
|---|---|---|
| Şifrelemeyi kim yapar | Hornet'in C kodu (`aes_sca_main.c`) | FPGA'daki RTL devresi (`aes128_core`) |
| Bir bloğun süresi | binlerce çevrim (~170 µs) | **10 çevrim (~400 ns @ 25 MHz)** |
| EM izinin şekli | komut komut, yazılım adımları | turlar, paralel bayt işleme |
| Protokol | UART `v`/`k`/`p` | **aynı** UART `v`/`k`/`p` |

Donanım AES'in fiziksel izleri yazılım AES'inkinden farklıdır; bu yüzden SCAAML
modeli yeni platformun izleriyle yeniden eğitilmeli/değerlendirilmelidir. Bu tam
olarak Form-4-2'de tarif edilen "ölçülen hedefi de RISC-V'ye taşıma" adımıdır.

---

## 2. İki entegrasyon yolu

### Yol A — Bağımsız UART hedefi (`aes_sca_top.v`) — en hızlı yol
AES çekirdeği + UART protokolü + trigger, tek bir bitstream'de. **Hornet kaynağına
ihtiyaç duymaz.** MATLAB capture kodu (`matlab/yusuf-aes`, `yusuf-aes-tvla`) bu
hedefi **hiç değiştirilmeden** sürer; çünkü o kod hedefe sadece UART `v`/`k`/`p`
protokolüyle konuşur — AES'in yazılım mı donanım mı olduğunu bilmez. Hemen donanım
AES izleri toplamak istiyorsan bu yolu kullan.

```
PC (MATLAB)  --USB-UART-->  aes_sca_top  --(donanim)-->  aes128_core
                                 |
                                 +--> TRIG_OUT (K1) --> osiloskop AUX In
EM probu -> amplifikator -> osiloskop CH4/CH1
```

### Yol B — Hornet çevre birimi (`aes_mmio.v` + `firmware/aes_sca_main.c`)
"İTÜ RISC-V üstünde AES" ifadesinin birebir karşılığı: Hornet, donanım AES'i
bellek-eşlemeli bir çevre birimi olarak sürer. C firmware aynı UART protokolünü
uygular ama şifrelemeyi register'lar üzerinden donanıma yaptırır. Hornet'in gerçek
veri yoluna (Wishbone / AXI-Lite / özel load-store) `aes_mmio`'yu bağlamak için
`AES_BASE` adresini firmware'de ayarla.

Her iki yolda da **tetikleme donanım tarafından** üretilir (çekirdek, şifreleme
turları boyunca `trig`'i yükseltir) — dokümandaki Bit-Flip testindeki "aynı saat
vuruşunda, sıfır-jitter" davranışının aynısı.

---

## 3. Klasör yapısı

```
aes_sca_hw/
├── rtl/
│   ├── aes128_core.v        AES-128 çekirdeği: ayrı anahtar genişletme + trigger
│   ├── aes_sca_top.v        Yol A: bağımsız UART hedefi (bitstream'in tepesi)
│   ├── aes_mmio.v           Yol B: Hornet için bellek-eşlemeli AES peripheral
│   ├── uart_rx.v / uart_tx.v
│
├── firmware/
│   └── aes_sca_main.c       Yol B: Hornet C sürücüsü (UART v/k/p, HW AES)
├── tb/
│   ├── tb_aes128_core.v     Çekirdek: FIPS-197/SP800-38A + trigger + reset testleri
│   └── tb_aes_sca_top.v     UART protokolü uçtan uca (boot R, v/k/p, trigger)
├── constraints/nexys4ddr_sca.xdc   clk, UART, TRIG_OUT=K1, LED
├── scripts/*.tcl            Vivado proje / build / program
├── sw/aes_ref.py           Python referans AES (TB vektörleri için)
├── build.bat / sim.bat / program.bat
├── output/aes_sca_hw.bit   Bitstream (Vivado 2026.1, BASIC lisans)
└── logs/                   Sim, sentez, implementasyon logları ve raporlar
```

---

## 4. UART protokolü (dokümandaki Tablo 5 ile birebir)

| Host gönderir | Hedef yanıtlar | Anlam |
|---|---|---|
| `'v'` | `'H'` | Ping |
| `'k'` + 16 anahtar baytı | `'K'` | Yeni anahtar yükle (tetikleme yok) |
| `'p'` + 16 açık metin baytı | 16 şifreli metin baytı | **Tetiklemeli şifreleme** |
| diğer her şey | `'E'` | Hata / yeniden senkron |
| (açılışta) | `'R'` / `'X'` | Self-test geçti / kaldı |

Baytlar en anlamlı bayt önce gönderilir (FIPS-197 sırası). Açılış self-test'i,
açılış anahtarı `2b7e1516…4f3c` ile `6bc1bee2…172a`'yı şifreler ve
`3ad77bb4…ef97` ile karşılaştırır (dokümandaki known-answer test).

---

## 5. Doğrulama (Vivado simülasyonu)

- `sim.bat` çift tık → iki testbench. Her logun sonunda `SIM_RESULT: PASS` olmalı.
- `tb_aes128_core`: FIPS-197 Ek B/C.1 + NIST SP800-38A 4 blok + sıfır sınırı;
  trigger'ın şifreleme boyunca yüksek kaldığı ve gecikmenin 10 çevrim olduğu;
  anahtarsız `enc_start`'ın yok sayıldığı; işlem ortası reset.
- `tb_aes_sca_top`: açılış `'R'`, ping, iki anahtarla şifreleme, `'E'`, ve her
  şifrelemede `TRIG_OUT`'un yükseldiği — yani MATLAB host'unun göreceği davranış.

Beklenen değerler `sw/aes_ref.py` referans modelinden; o da `cryptography`
kütüphanesiyle 2000 rastgele vektörde doğrulanmıştır.

---

## 6. Bitstream ve karta yükleme

1. `build.bat` → proje + simülasyon + sentez + `output/aes_sca_hw.bit`.
2. `program.bat` → bitstream'i Nexys 4 DDR'a yükler.

### Vivado lisansı
- Vivado 2026.1 açılmak ve sentez için geçerli lisans ister. Bu bitstream **BASIC** (ücretsiz, 7-serisi) ile üretildi.
- Lisans dosyasında süresi dolmuş Enterprise veya ALVEO kayıtları varsa Vivado onları seçer → sentez hatası. Yalnız BASIC kalmalı.
- Sadece karta yükleme için **Vivado Lab Edition** yeterli (lisans gerektirmez).
- Bitstream RAM'e yüklenir; kart kapanınca silinir.

---

## 7. Osiloskop / ölçüm bağlantıları (dokümanla aynı)

| Sinyal | Bağlantı |
|---|---|
| Tetikleme | `TRIG_OUT` = PMOD JC Pin 1 (K1) → osiloskop **AUX In**, 1.5 V yükselen kenar |
| Toprak | PMOD JC Pin 5 (GND) → AUX In toprak klipsi |
| EM | EM probu → geniş bantlı amplifikatör → osiloskop CH4 (veya CH1) |
| UART | Nexys 4 DDR USB-UART, 115200 (ör. COM4) |

MATLAB `aes_sca_config.m` ayarları çoğunlukla aynı kalır. **Tek önemli fark:**
donanım AES bir bloğu ~400 ns'de bitirir (yazılımın ~170 µs'si yerine). Bu yüzden
`RecordLength` / `SampleRate` penceresini çok daha kısa tutmalısın; dokümandaki
`profile_trigger_window` ile pencereyi yeniden ölç. Round-1 S-box sızıntısı
(`HW_SBOX_OUT` modeli) trigger'dan hemen sonradır.

---

## 8. Durum: ne hazır, ne eksik

Hazır: donanım AES RTL'si, UART protokol hedefi, Hornet MMIO peripheral + C
sürücüsü, trigger, XDC, Vivado simülasyonları (PASS), bitstream
(`output/aes_sca_hw.bit`, zamanlama sağlandı — sonuç özeti kök `README.md`).

Eksik / sıradaki: (1) kart üzerinde UART testi + EM ölçümü (henüz 0 iz);
(2) Yol B için labdaki gerçek Hornet projesine `aes_mmio` entegrasyonu ve
`AES_BASE`/UART adreslerinin ayarı (firmware'deki adresler örnek değerdir);
(3) MATLAB penceresinin donanım AES süresine (~400 ns) göre yeniden ölçülmesi.
