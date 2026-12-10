/*============================================================================
 * aes_sca_main.c  -  Hornet RV32IMF firmware: DONANIM AES-128 SCA hedefi
 *
 * ITU GSTL sca-common-tektronix duzenegi icin. Dokumandaki yazilimsal AES ile
 * AYNI UART protokolunu konusur (Kilavuz Tablo 5), ama sifrelemeyi yazilimda
 * yapmak yerine FPGA icindeki donanim AES cekirdegine (aes_mmio.v) yaptirir.
 * Boylece MATLAB capture kodu (matlab/yusuf-aes, yusuf-aes-tvla) hic degismeden
 * bu firmware ile calisir; toplanan izler DONANIM AES'in izleridir.
 *
 * UART protokolu (115200 8N1):
 *   acilista          -> 'R' self-test gecti  /  'X' kaldi
 *   'v'               -> 'H'            (ping)
 *   'k' + 16 anahtar  -> 'K'            (anahtar yukle, tetikleme yok)
 *   'p' + 16 ac.metin -> 16 sifreli b.  (tetiklemeli sifreleme)
 *   diger             -> 'E'
 *
 * Tetikleme: donanim AES cekirdegi, sifreleme turlari boyunca trig_o cikisini
 * kendisi yukseltir (sifir-jitter). Bu pin PMOD JC Pin 1 -> osiloskop AUX In'e
 * baglanir. C kodunun GPIO oynatmasina gerek yoktur.
 *
 * ADRESLER: Asagidaki taban adreslerini labdaki Hornet'in GERCEK bellek
 * haritasina gore ayarlayin. aes_mmio cevre birimi Hornet'in veri yoluna
 * nasil baglanirsa, AES_BASE o adres olur (README'deki ornege bakin).
 *==========================================================================*/
#include <stdint.h>

/*--------------------------------------------------------------------------
 * Donanima bagli adresler  --  LABDAKI HORNET'E GORE AYARLAYIN
 *------------------------------------------------------------------------*/
#define AES_BASE   0x40000000u          /* aes_mmio taban adresi            */
#define UART_BASE  0x10000000u          /* Hornet UART taban adresi         */

/* aes_mmio register haritasi (bkz. rtl/aes_mmio.v) */
#define AES_KEY0   (*(volatile uint32_t *)(AES_BASE + 0x00))
#define AES_KEY1   (*(volatile uint32_t *)(AES_BASE + 0x04))
#define AES_KEY2   (*(volatile uint32_t *)(AES_BASE + 0x08))
#define AES_KEY3   (*(volatile uint32_t *)(AES_BASE + 0x0C))
#define AES_PT0    (*(volatile uint32_t *)(AES_BASE + 0x10))
#define AES_PT1    (*(volatile uint32_t *)(AES_BASE + 0x14))
#define AES_PT2    (*(volatile uint32_t *)(AES_BASE + 0x18))
#define AES_PT3    (*(volatile uint32_t *)(AES_BASE + 0x1C))
#define AES_CTRL   (*(volatile uint32_t *)(AES_BASE + 0x20))
#define AES_STAT   (*(volatile uint32_t *)(AES_BASE + 0x24))
#define AES_CT0    (*(volatile uint32_t *)(AES_BASE + 0x30))
#define AES_CT1    (*(volatile uint32_t *)(AES_BASE + 0x34))
#define AES_CT2    (*(volatile uint32_t *)(AES_BASE + 0x38))
#define AES_CT3    (*(volatile uint32_t *)(AES_BASE + 0x3C))

#define CTRL_KEY_LOAD   0x1u
#define CTRL_ENC_START  0x2u
#define STAT_KEY_READY  0x1u
#define STAT_BUSY       0x2u
#define STAT_DONE       0x4u

/*--------------------------------------------------------------------------
 * UART ilkel fonksiyonlari  --  Hornet UART'iniza gore uyarlayin.
 * Asagidaki 16550-benzeri yerlesim yalnizca ornektir; HORNET deposundaki
 * mevcut aes_sca_main.c'deki uart_getc/uart_putc varsa onlari kullanin.
 *------------------------------------------------------------------------*/
#define UART_TX    (*(volatile uint32_t *)(UART_BASE + 0x00))
#define UART_RX    (*(volatile uint32_t *)(UART_BASE + 0x00))
#define UART_STAT  (*(volatile uint32_t *)(UART_BASE + 0x08))
#define UART_TX_RDY 0x1u    /* gonderme tamponu bos  */
#define UART_RX_RDY 0x2u    /* alinan bayt var       */

static inline void uart_putc(uint8_t c) {
    while (!(UART_STAT & UART_TX_RDY)) { }
    UART_TX = c;
}
static inline uint8_t uart_getc(void) {
    while (!(UART_STAT & UART_RX_RDY)) { }
    return (uint8_t)UART_RX;
}

/*--------------------------------------------------------------------------
 * Donanim AES surucusu
 *------------------------------------------------------------------------*/
/* 16 bayti (bayt 0 = en anlamli) 4 kelimeye yerlestirip anahtar yukle */
static void aes_load_key(const uint8_t k[16]) {
    AES_KEY0 = ((uint32_t)k[0]  << 24) | ((uint32_t)k[1]  << 16) |
               ((uint32_t)k[2]  << 8)  |  (uint32_t)k[3];
    AES_KEY1 = ((uint32_t)k[4]  << 24) | ((uint32_t)k[5]  << 16) |
               ((uint32_t)k[6]  << 8)  |  (uint32_t)k[7];
    AES_KEY2 = ((uint32_t)k[8]  << 24) | ((uint32_t)k[9]  << 16) |
               ((uint32_t)k[10] << 8)  |  (uint32_t)k[11];
    AES_KEY3 = ((uint32_t)k[12] << 24) | ((uint32_t)k[13] << 16) |
               ((uint32_t)k[14] << 8)  |  (uint32_t)k[15];
    AES_CTRL = CTRL_KEY_LOAD;
    while (!(AES_STAT & STAT_KEY_READY)) { }
}

/* 16 bayt acik metni sifrele (donanim trigger'i turlar boyunca yukselir),
 * 16 bayt sifreli metni out'a yaz */
static void aes_encrypt(const uint8_t pt[16], uint8_t out[16]) {
    AES_PT0 = ((uint32_t)pt[0]  << 24) | ((uint32_t)pt[1]  << 16) |
              ((uint32_t)pt[2]  << 8)  |  (uint32_t)pt[3];
    AES_PT1 = ((uint32_t)pt[4]  << 24) | ((uint32_t)pt[5]  << 16) |
              ((uint32_t)pt[6]  << 8)  |  (uint32_t)pt[7];
    AES_PT2 = ((uint32_t)pt[8]  << 24) | ((uint32_t)pt[9]  << 16) |
              ((uint32_t)pt[10] << 8)  |  (uint32_t)pt[11];
    AES_PT3 = ((uint32_t)pt[12] << 24) | ((uint32_t)pt[13] << 16) |
              ((uint32_t)pt[14] << 8)  |  (uint32_t)pt[15];

    AES_CTRL = CTRL_ENC_START;              /* <-- tetiklemeli sifreleme   */
    while (!(AES_STAT & STAT_DONE)) { }

    uint32_t c0 = AES_CT0, c1 = AES_CT1, c2 = AES_CT2, c3 = AES_CT3;
    out[0]=c0>>24; out[1]=c0>>16; out[2]=c0>>8; out[3]=c0;
    out[4]=c1>>24; out[5]=c1>>16; out[6]=c1>>8; out[7]=c1;
    out[8]=c2>>24; out[9]=c2>>16; out[10]=c2>>8; out[11]=c2;
    out[12]=c3>>24; out[13]=c3>>16; out[14]=c3>>8; out[15]=c3;
}

/*--------------------------------------------------------------------------
 * Acilis self-test ve ana dongu
 *------------------------------------------------------------------------*/
/* FIPS-197 / SP800-38A acilis vektoru (dokumandaki known-answer test) */
static const uint8_t POR_KEY[16] = {
    0x2b,0x7e,0x15,0x16,0x28,0xae,0xd2,0xa6,
    0xab,0xf7,0x15,0x88,0x09,0xcf,0x4f,0x3c };
static const uint8_t ST_PT[16] = {
    0x6b,0xc1,0xbe,0xe2,0x2e,0x40,0x9f,0x96,
    0xe9,0x3d,0x7e,0x11,0x73,0x93,0x17,0x2a };
static const uint8_t ST_CT[16] = {
    0x3a,0xd7,0x7b,0xb4,0x0d,0x7a,0x36,0x60,
    0xa8,0x9e,0xca,0xf3,0x24,0x66,0xef,0x97 };

int main(void) {
    uint8_t buf[16], ct[16];
    int i, ok;

    /* --- acilis self-test: acilis anahtariyla bilinen vektoru sifrele --- */
    aes_load_key(POR_KEY);
    aes_encrypt(ST_PT, ct);
    ok = 1;
    for (i = 0; i < 16; i++) if (ct[i] != ST_CT[i]) ok = 0;
    uart_putc(ok ? 'R' : 'X');

    /* --- komut dongusu --- */
    for (;;) {
        uint8_t cmd = uart_getc();
        if (cmd == 'v') {
            uart_putc('H');
        } else if (cmd == 'k') {
            for (i = 0; i < 16; i++) buf[i] = uart_getc();
            aes_load_key(buf);
            uart_putc('K');
        } else if (cmd == 'p') {
            for (i = 0; i < 16; i++) buf[i] = uart_getc();
            aes_encrypt(buf, ct);                 /* donanim trigger'i burada */
            for (i = 0; i < 16; i++) uart_putc(ct[i]);
        } else {
            uart_putc('E');
        }
    }
    return 0;
}
