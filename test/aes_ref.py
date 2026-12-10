#!/usr/bin/env python3
"""
Saf Python AES-128 referans modeli (harici kütüphane gerektirmez).

RTL ile aynı veri düzenini kullanır:
  128-bit sayı, byte 0 = bit [127:120]  (FIPS-197'deki in[0])
  durum (state) sütun sütun: sütun c = bit [127-32c -: 32], üst byte = satır 0

Hem test vektörü üretimi hem de karttaki UART testinde referans olarak kullanılır.
"""


def _build_sbox():
    # GF(2^8) çarpımsal ters + afin dönüşüm ile S-box üretimi (FIPS-197 Bölüm 5.1.1)
    def gmul(a, b):
        p = 0
        for _ in range(8):
            if b & 1:
                p ^= a
            hi = a & 0x80
            a = (a << 1) & 0xFF
            if hi:
                a ^= 0x1B
            b >>= 1
        return p

    inv = [0] * 256
    for x in range(1, 256):
        for y in range(1, 256):
            if gmul(x, y) == 1:
                inv[x] = y
                break
    sbox = []
    for x in range(256):
        b = inv[x]
        s = b
        for i in range(1, 5):
            s ^= ((b << i) | (b >> (8 - i))) & 0xFF
        sbox.append(s ^ 0x63)
    return sbox


SBOX = _build_sbox()


def xtime(b):
    b <<= 1
    if b & 0x100:
        b ^= 0x11B
    return b & 0xFF


def _to_bytes(x):
    return list(x.to_bytes(16, "big"))


def _from_bytes(b):
    return int.from_bytes(bytes(b), "big")


def sub_bytes(s):
    return [SBOX[v] for v in s]


def shift_rows(s):
    # s[r + 4c]  ->  çıkış[r + 4c] = giriş[r + 4((c + r) mod 4)]
    return [s[(i % 4) + 4 * (((i // 4) + (i % 4)) % 4)] for i in range(16)]


def mix_columns(s):
    out = []
    for c in range(4):
        a0, a1, a2, a3 = s[4 * c:4 * c + 4]
        out += [
            xtime(a0) ^ (xtime(a1) ^ a1) ^ a2 ^ a3,
            a0 ^ xtime(a1) ^ (xtime(a2) ^ a2) ^ a3,
            a0 ^ a1 ^ xtime(a2) ^ (xtime(a3) ^ a3),
            (xtime(a0) ^ a0) ^ a1 ^ a2 ^ xtime(a3),
        ]
    return out


def next_round_key(k, rcon):
    w = [k[4 * i:4 * i + 4] for i in range(4)]
    t = [SBOX[w[3][1]] ^ rcon, SBOX[w[3][2]], SBOX[w[3][3]], SBOX[w[3][0]]]
    n0 = [a ^ b for a, b in zip(w[0], t)]
    n1 = [a ^ b for a, b in zip(w[1], n0)]
    n2 = [a ^ b for a, b in zip(w[2], n1)]
    n3 = [a ^ b for a, b in zip(w[3], n2)]
    return n0 + n1 + n2 + n3


def aes128_encrypt(key, pt, trace=None):
    """key, pt: 128-bit int. Dönüş: 128-bit int şifreli metin.
    trace verilirse her turun sonundaki durum listeye eklenir (dalga formu karşılaştırması için)."""
    k = _to_bytes(key)
    s = [a ^ b for a, b in zip(_to_bytes(pt), k)]
    if trace is not None:
        trace.append(_from_bytes(s))
    rcon = 0x01
    for rnd in range(1, 11):
        k = next_round_key(k, rcon)
        rcon = xtime(rcon)
        s = shift_rows(sub_bytes(s))
        if rnd != 10:
            s = mix_columns(s)
        s = [a ^ b for a, b in zip(s, k)]
        if trace is not None:
            trace.append(_from_bytes(s))
    return _from_bytes(s)


if __name__ == "__main__":
    vecs = [
        (0x000102030405060708090a0b0c0d0e0f, 0x00112233445566778899aabbccddeeff,
         0x69c4e0d86a7b0430d8cdb78070b4c55a),
        (0x2b7e151628aed2a6abf7158809cf4f3c, 0x3243f6a8885a308d313198a2e0370734,
         0x3925841d02dc09fbdc118597196a0b32),
    ]
    for k, p, c in vecs:
        got = aes128_encrypt(k, p)
        print(f"{got:032x}", "OK" if got == c else "HATA")
