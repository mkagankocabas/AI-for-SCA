#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
compare.py - Simulasyon UART ciktisini beklenen degerle karsilastirir.
  reports/sim_bytes.txt (sim.tcl'in cikardigi baytlar) veya reports/simulate.log
  test/expected.txt   = 52 48 4b <ct1 x16> <ct2 x16>   (R H K + 2 ciphertext)
  -> reports/RESULT.txt  (SIM_RESULT: PASS/FAIL + ayrinti)
"""
import os, re, sys
ROOT = os.path.dirname(os.path.abspath(__file__))
os.chdir(ROOT)

def read_bytes_from_log():
    p = os.path.join("reports", "sim_bytes.txt")
    if os.path.isfile(p):
        s = open(p).read().split()
        if s:
            return [int(x, 16) for x in s]
    p = os.path.join("reports", "simulate.log")
    if os.path.isfile(p):
        b = [int(h, 16) for h in re.findall(r"UART byte ([0-9a-fA-F]{2})", open(p, encoding="utf-8", errors="ignore").read())]
        return b
    return None

def read_expected():
    s = open(os.path.join("test", "expected.txt")).read().split()
    return [int(x, 16) for x in s]

out = []
def say(*a):
    s = " ".join(str(x) for x in a); out.append(s); print(s)

act = read_bytes_from_log()
exp = read_expected()

if act is None:
    say("SIM_RESULT: FAIL  (simulate.log/sim_bytes.txt bulunamadi - sim calismadi mi?)")
    open(os.path.join("reports", "RESULT.txt"), "w", encoding="utf-8").write("\n".join(out) + "\n")
    sys.exit(1)

hx = lambda xs: " ".join("%02x" % b for b in xs)
say("Beklenen (%d bayt): %s" % (len(exp), hx(exp)))
say("Alinan   (%d bayt): %s" % (len(act), hx(act)))
say("")

ok = True
def check(name, a, e):
    global ok
    good = (a == e)
    ok = ok and good
    say("  [%s] %-16s  alinan=%s  beklenen=%s" % ("OK" if good else "XX", name, hx(a), hx(e)))

if len(act) < 3:
    say("SIM_RESULT: FAIL  (3 bayttan az alindi; acilis 'R' bile yok)")
    ok = False
else:
    # 0: boot self-test R(0x52)/X(0x58)
    b0 = act[0]
    say("  [%s] boot self-test   alinan=%02x (%s)  beklenen=52 ('R')" %
        ("OK" if b0 == 0x52 else "XX", b0, {0x52:"R PASS",0x58:"X self-test FAIL"}.get(b0,"?")))
    if b0 != 0x52: ok = False
    check("ping 'H'", act[1:2], exp[1:2])
    check("key  'K'", act[2:3], exp[2:3])
    if len(act) >= 19: check("ciphertext #1", act[3:19], exp[3:19])
    else: say("  [XX] ciphertext #1     eksik (yeterli bayt yok)"); ok = False
    if len(act) >= 35: check("ciphertext #2", act[19:35], exp[19:35])
    else: say("  [XX] ciphertext #2     eksik (yeterli bayt yok)"); ok = False

say("")
say("SIM_RESULT: " + ("PASS" if ok else "FAIL"))
open(os.path.join("reports", "RESULT.txt"), "w", encoding="utf-8").write("\n".join(out) + "\n")
sys.exit(0 if ok else 1)
