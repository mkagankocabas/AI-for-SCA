#!/usr/bin/env python3
"""Hornet'te kosan yazilim AES'ten UART ile RISC-V EM veri seti toplar.
   Her iz icin: acik metin gonder -> sifreli metni oku -> (referansla dogrula) ->
   (pt, ct) kaydet. EM izi osiloskop/MATLAB tarafinda trigger ile ayrica alinir.

   pip install pyserial
   python aes_collect.py --port COM4 --n 5000 --out aes_riscv_dataset.npz
"""
import argparse, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from aes_ref import aes128_encrypt
try:
    import serial
except ImportError:
    print("pyserial gerekli: pip install pyserial"); sys.exit(1)

KEY_DEFAULT = "2b7e151628aed2a6abf7158809cf4f3c"   # acilis anahtari

def ping(s):   s.write(b"v");                 return s.read(1)
def setkey(s,k): s.write(b"k"+k);             return s.read(1)
def enc(s,p):  s.write(b"p"+p); r=s.read(16); return r

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--port", required=True)
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--n", type=int, default=1000)
    ap.add_argument("--key", default=KEY_DEFAULT)
    ap.add_argument("--out", default="aes_riscv_dataset.npz")
    a=ap.parse_args()

    key=bytes.fromhex(a.key)
    s=serial.Serial(a.port, a.baud, timeout=2.0); time.sleep(0.1); s.reset_input_buffer()

    if ping(s)!=b"H": print("UYARI: ping yaniti beklenmedik"); 
    if setkey(s,key)!=b"K": print("UYARI: anahtar yukleme yaniti beklenmedik")

    pts=[]; cts=[]; bad=0; t0=time.time()
    for i in range(a.n):
        p=os.urandom(16)
        c=enc(s,p)
        if len(c)!=16: print("HATA: 16 bayt gelmedi (%d). COM/port?"%len(c)); break
        ref=aes128_encrypt(int.from_bytes(key,'big'), int.from_bytes(p,'big')).to_bytes(16,'big')
        if c!=ref: bad+=1; print("[HATA] iz %d ct uyusmadi"%i)
        pts.append(p); cts.append(c)
    dt=time.time()-t0
    print("%d iz, %d hata, %.1f s"%(len(pts),bad,dt))

    # SCAAML'e yakin: pt, ct, key kaydet (EM izleri ayrica eklenir)
    try:
        import numpy as np
        np.savez(a.out,
                 plaintext=np.frombuffer(b"".join(pts),dtype=np.uint8).reshape(-1,16),
                 ciphertext=np.frombuffer(b"".join(cts),dtype=np.uint8).reshape(-1,16),
                 key=np.frombuffer(key,dtype=np.uint8))
        print("kaydedildi:", a.out)
    except ImportError:
        with open(a.out.replace(".npz",".txt"),"w") as f:
            for p,c in zip(pts,cts): f.write(p.hex()+" "+c.hex()+"\n")
        print("numpy yok; .txt olarak kaydedildi")

if __name__=="__main__": main()
