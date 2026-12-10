#!/usr/bin/env python3
"""Simulasyon icin UART giris dosyasi ve beklenen ciphertext uretir.
   soc_tb.sv:  +uart_in=uart_in.bin +uart_in_wait=1 +uart_hex
   Protokol:   'v' , 'k'+16 anahtar , 'p'+16 acikmetin  (acilista 'R' gelir)
"""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from aes_ref import aes128_encrypt

KEY = bytes.fromhex("000102030405060708090a0b0c0d0e0f")
PTS = [bytes.fromhex("00112233445566778899aabbccddeeff"),
       bytes.fromhex("f69f2445df4f9b17ad2b417be66c3710")]

seq  = b"v"                      # ping -> 'H'
seq += b"k" + KEY               # anahtar yukle -> 'K'
for p in PTS:
    seq += b"p" + p             # sifrele -> 16 ct bayti

open("uart_in.bin","wb").write(seq)
with open("expected.txt","w") as f:
    # acilis 'R'(0x52), 'H'(0x48), 'K'(0x4b), sonra her pt icin 16 ct bayti
    exp = [0x52, 0x48, 0x4b]
    for p in PTS:
        ct = aes128_encrypt(int.from_bytes(KEY,'big'), int.from_bytes(p,'big')).to_bytes(16,'big')
        exp += list(ct)
    f.write(" ".join("%02x"%b for b in exp) + "\n")
print("uart_in.bin (%d bayt) ve expected.txt yazildi" % len(seq))
for p in PTS:
    ct = aes128_encrypt(int.from_bytes(KEY,'big'), int.from_bytes(p,'big'))
    print("  pt", p.hex(), "-> ct", "%032x"%ct)
