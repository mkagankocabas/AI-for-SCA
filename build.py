#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
build.py - HORNET uzerinde yazilim AES-128 firmware'ini derler.

  * RISC-V GCC'yi (xPack riscv-none-elf- tercihli) otomatik bulur.
  * common.mk ile birebir ayni bayraklarla derler (ISA=rv32im).
  * ELF -> $readmemh imaji (imem.hex / dmem.hex) : BAGIMSIZ, pyelftools GEREKMEZ.
  * Her seyi reports/build_log.txt'ye yazar.

Kullanim:  python build.py
Cikti   :  build/aes_sca.elf .dump .map  ve  build/aes_sca.imem.hex .dmem.hex
"""
import os, sys, struct, subprocess, shutil, glob

ROOT = os.path.dirname(os.path.abspath(__file__))
os.chdir(ROOT)
os.makedirs("build", exist_ok=True)
os.makedirs("reports", exist_ok=True)
LOG = open(os.path.join("reports", "build_log.txt"), "w", encoding="utf-8")

def say(*a):
    s = " ".join(str(x) for x in a)
    print(s); LOG.write(s + "\n"); LOG.flush()

# ----------------------------------------------------------- 1) toolchain bul
def find_gcc():
    names = ["riscv-none-elf-gcc", "riscv64-unknown-elf-gcc", "riscv32-unknown-elf-gcc"]
    # a) PATH
    for n in names:
        p = shutil.which(n) or shutil.which(n + ".exe")
        if p:
            return p
    # b) yaygin xPack / Arduino konumlari (Windows)
    env = os.environ
    roots = []
    for v in ("APPDATA", "LOCALAPPDATA", "USERPROFILE", "ProgramFiles", "ProgramFiles(x86)"):
        if env.get(v):
            roots.append(env[v])
    pats = []
    for r in roots:
        pats += [
            os.path.join(r, "xPacks", "@xpack-dev-tools", "riscv-none-elf-gcc", "*", ".content", "bin"),
            os.path.join(r, "xPacks", "riscv-none-elf-gcc", "*", ".content", "bin"),
            os.path.join(r, "Arduino15", "packages", "*", "tools", "*riscv*", "*", "bin"),
            os.path.join(r, "AppData", "Roaming", "xPacks", "@xpack-dev-tools", "riscv-none-elf-gcc", "*", ".content", "bin"),
        ]
    pats += [
        r"C:\xpack-riscv-none-elf-gcc*\bin",
        r"C:\xPacks\*riscv*\*\.content\bin",
        r"C:\Program Files\xPacks\*riscv*\*\.content\bin",
        r"C:\riscv*\bin",
    ]
    for pat in pats:
        for d in glob.glob(pat):
            for n in names:
                for ext in ("", ".exe"):
                    cand = os.path.join(d, n + ext)
                    if os.path.isfile(cand):
                        return cand
    return None

GCC = find_gcc()
if not GCC:
    say("HATA: RISC-V GCC bulunamadi (riscv-none-elf-gcc / riscv64-unknown-elf-gcc).")
    say("      xPack GCC'yi PATH'e ekleyin veya kurun.  Aranan yerler: PATH, %APPDATA%\\xPacks, Arduino15.")
    LOG.close(); sys.exit(2)

PREFIX = GCC[:-3] if GCC.lower().endswith("gcc") else GCC[:-7]  # ".../riscv-none-elf-"
def tool(suffix):
    for ext in ("", ".exe"):
        p = PREFIX + suffix + ext
        if os.path.isfile(p):
            return p
    return PREFIX + suffix
say("RISC-V GCC :", GCC)
try:
    v = subprocess.run([GCC, "--version"], capture_output=True, text=True).stdout.splitlines()[0]
    say("Surum      :", v)
except Exception as e:
    say("surum okunamadi:", e)

# ----------------------------------------------------------- 2) derleme
FW  = "sw/examples/aes-uart-fpga/aes_sca_main.c"
DRV = ["sw/common/crt0.S", "sw/common/syscalls.c",
       "sw/drivers/uart.c", "sw/drivers/gpio.c",
       "sw/drivers/timer.c", "sw/drivers/irq.c"]
CFLAGS = ["-march=rv32im_zicsr_zifencei", "-mabi=ilp32", "-O2", "-g", "-Wall",
          "-mstrict-align", "-ffunction-sections", "-fdata-sections", "-Isw/drivers"]
LDFLAGS = ["-nostartfiles", "-specs=nano.specs", "-T", "sw/common/link.ld",
           "-Wl,--gc-sections",
           "-Wl,--defsym=__imem_size=0x10000", "-Wl,--defsym=__dmem_size=0x10000",
           "-Wl,--defsym=__stack_size=0x1000", "-Wl,--defsym=__imem_origin=0x0",
           "-Wl,--defsym=__dmem_skip=0x0", "-Wl,-Map=build/aes_sca.map",
           "-Wl,--no-warn-rwx-segments"]
ELF = "build/aes_sca.elf"
cmd = [GCC] + CFLAGS + [FW] + DRV + LDFLAGS + ["-lm", "-o", ELF]
say("\n=== DERLEME ===")
say(" ".join(cmd))
r = subprocess.run(cmd, capture_output=True, text=True)
if r.stdout: say(r.stdout)
if r.stderr: say(r.stderr)
if r.returncode != 0:
    say("HATA: derleme basarisiz (gcc rc=%d)" % r.returncode)
    LOG.close(); sys.exit(1)
say("ELF yazildi:", ELF)

# disassembly + bolut boyutlari (bilgi amacli, hata olsa da devam)
try:
    dis = subprocess.run([tool("objdump"), "-d", "-S", ELF], capture_output=True, text=True)
    open("build/aes_sca.dump", "w", encoding="utf-8").write(dis.stdout)
    sz = subprocess.run([tool("size"), ELF], capture_output=True, text=True)
    say("\n=== BOYUT ===\n" + sz.stdout)
except Exception as e:
    say("objdump/size atlandi:", e)

# ----------------------------------------------------------- 3) ELF -> hex (bagimsiz)
def load_segments(path):
    """ELF32 little-endian PT_LOAD bolutlerini {paddr: byte} olarak dondurur."""
    with open(path, "rb") as f:
        d = f.read()
    if d[:4] != b"\x7fELF":
        sys.exit("gecersiz ELF")
    if d[4] != 1:  # EI_CLASS 1=32bit
        sys.exit("yalnizca ELF32 destekli")
    if d[5] != 1:  # EI_DATA  1=little
        sys.exit("yalnizca little-endian destekli")
    e_phoff   = struct.unpack_from("<I", d, 0x1C)[0]
    e_phentsz = struct.unpack_from("<H", d, 0x2A)[0]
    e_phnum   = struct.unpack_from("<H", d, 0x2C)[0]
    image = {}
    PT_LOAD = 1
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsz
        p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_flags, p_align = \
            struct.unpack_from("<8I", d, off)
        if p_type != PT_LOAD or p_filesz == 0:
            continue
        seg = d[p_offset:p_offset + p_filesz]
        for j, b in enumerate(seg):
            image[p_paddr + j] = b
    return image

def write_hex(image, out, base, size, pad=True):
    words = {}
    for a, b in image.items():
        if base <= a < base + size:
            w = (a - base) >> 2
            words[w] = words.get(w, 0) | (b << (8 * (a & 3)))
    n = 0
    with open(out, "w") as f:
        for w in range(size // 4):
            f.write("%08x\n" % words.get(w, 0))
            n += 1
    return len(words)

say("\n=== ELF -> HEX (bagimsiz cevirici) ===")
img = load_segments(ELF)
nz_imem = write_hex(img, "build/aes_sca.imem.hex", 0x00000000, 0x10000)
nz_dmem = write_hex(img, "build/aes_sca.dmem.hex", 0x10000000, 0x10000)
shutil.copyfile("build/aes_sca.imem.hex", "build/imem.hex")
shutil.copyfile("build/aes_sca.dmem.hex", "build/dmem.hex")
say("imem.hex : %d dolu kelime (toplam 16384)" % nz_imem)
say("dmem.hex : %d dolu kelime (toplam 16384)" % nz_dmem)
if nz_imem == 0:
    say("UYARI: imem bos - baglama hatasi olabilir."); LOG.close(); sys.exit(1)
say("\nDERLEME TAMAM. build/aes_sca.imem.hex ve dmem.hex hazir.")
LOG.close()
