#!/usr/bin/env python3
"""Snapshots for emu/zx/load.fs: random .sna and .z80 files (versions 1-3, packed and not, with the oddities of
the format) of the 48K and of the 128K, each written here from the format as libspectrum 1.5.0 reads it, then
read by the Forth; the machine, the registers, the T-state and all the RAM must be what the file holds, and for
the 128K the state of port $7FFD and of the AY. Broken files must give error -4593 and leave the machine as it was.

    python3 emu/zx/tests/snapshots.py SIGMA [count] [seed]     (from the repository root)
"""
import os
import random
import subprocess
import sys
import tempfile

QUARTER = 69888 // 4
QUARTER128 = 70908 // 4
AY_MASKS = [255, 15, 255, 15, 255, 15, 31, 255, 31, 31, 31, 255, 255, 15, 255, 255]
REGS = ["pc", "sp", "af", "bc", "de", "hl", "ix", "iy", "af'", "bc'", "de'", "hl'",
        "i", "r", "iff1", "iff2", "im", "border", "t"]


def w(n):
    return bytes([n & 255, (n >> 8) & 255])


def pack(data):
    """The .z80 runs as libspectrum's compress_block makes them: 5 or more equal bytes, or 2 or more EDs, become
    ED ED n b (n at most 255); no run starts just after a single ED."""
    out = bytearray()
    i = 0
    last_ed = False
    while i < len(data):
        if i == len(data) - 1:
            out.append(data[i])
            i += 1
            continue
        if data[i] == data[i + 1] and not last_ed:
            last_ed = False
            b = data[i]
            n = 2
            i += 2
            while i < len(data) and data[i] == b and n < 255:
                n += 1
                i += 1
            out += bytes([0xED, 0xED, n, b]) if n >= 5 or b == 0xED else bytes([b]) * n
        else:
            last_ed = data[i] == 0xED
            out.append(data[i])
            i += 1
    return bytes(out)


def unpack(data):
    out = bytearray()
    i = 0
    while i < len(data):
        if i + 1 < len(data) and data[i] == 0xED and data[i + 1] == 0xED:
            out += bytes([data[i + 3]]) * data[i + 2]
            i += 4
        else:
            out.append(data[i])
            i += 1
    return bytes(out)


def random_ram(rng):
    """48 KiB with runs of equal bytes and of EDs in it, so that packing has something to do"""
    ram = bytearray(rng.randrange(256) for _ in range(49152))
    for _ in range(rng.randrange(0, 200)):
        at = rng.randrange(49152)
        n = rng.choice([2, 3, 4, 5, 6, 200, 255, 256, 600])
        b = rng.choice([0, 0xED, rng.randrange(256)])
        ram[at:at + n] = bytes([b]) * len(ram[at:at + n])
    if rng.random() < 0.3:  # a single ED just before a run
        at = rng.randrange(49000)
        ram[at:at + 10] = bytes([0xED] + [7] * 9)
    return ram


def random_state(rng):
    s = {k: rng.randrange(65536) for k in ["af", "bc", "de", "hl", "ix", "iy", "af'", "bc'", "de'", "hl'"]}
    s.update(i=rng.randrange(256), r=rng.randrange(256), im=rng.randrange(3), border=rng.randrange(8))
    return s


def sna(rng, ram, s):
    s["sp"] = rng.randrange(0x4000, 0xFFFF)  # the PC is popped from there
    s["iff1"] = s["iff2"] = rng.randrange(2)
    s["t"] = 0
    sp = s["sp"] - 0x4000
    s["pc"] = ram[sp] | ram[sp + 1] << 8
    head = (bytes([s["i"]]) + w(s["hl'"]) + w(s["de'"]) + w(s["bc'"]) + w(s["af'"]) + w(s["hl"]) + w(s["de"])
            + w(s["bc"]) + w(s["iy"]) + w(s["ix"]) + bytes([4 * s["iff2"], s["r"]]) + w(s["af"]) + w(s["sp"])
            + bytes([s["im"], s["border"]]))
    s["sp"] = (s["sp"] + 2) & 0xFFFF
    return head + bytes(ram)


def z80_head(rng, s, pc, packed_v1=False, byte12_255=False):
    s["sp"] = rng.randrange(65536)
    s["iff1"], s["iff2"] = rng.randrange(2), rng.randrange(2)
    flags = (s["r"] >> 7) | s["border"] << 1 | (32 if packed_v1 else 0) | rng.choice([0, 16, 64, 128])
    if byte12_255:  # read as 1: R bit 7 set, border 0, not packed
        flags = 255
        s["r"] |= 128
        s["border"] = 0
    iff1 = rng.choice([1, 2, 255]) if s["iff1"] else 0
    iff2 = rng.choice([1, 77]) if s["iff2"] else 0
    return (w(s["af"] >> 8 | (s["af"] & 255) << 8) + w(s["bc"]) + w(s["hl"]) + w(pc) + w(s["sp"])
            + bytes([s["i"], (s["r"] & 127) | rng.choice([0, 128]), flags]) + w(s["de"]) + w(s["bc'"]) + w(s["de'"])
            + w(s["hl'"]) + bytes([s["af'"] >> 8, s["af'"] & 255]) + w(s["iy"]) + w(s["ix"])
            + bytes([iff1, iff2, s["im"] | rng.choice([0, 4, 8, 64, 128])]))


def z80_v1(rng, ram, s):
    s["pc"] = rng.randrange(1, 65536)
    s["t"] = 0
    choice = rng.randrange(3)
    head = z80_head(rng, s, s["pc"], packed_v1=choice == 1, byte12_255=choice == 2)
    if choice == 1:
        body = pack(bytes(ram))
        assert unpack(body) == bytes(ram)
        return head + body + bytes([0, 0xED, 0xED, 0])
    return head + bytes(ram)


def z80_v23(rng, ram, s, version):
    s["pc"] = rng.randrange(65536)
    head = z80_head(rng, s, 0)
    ext_len = 23 if version == 2 else rng.choice([54, 55])
    ext = bytearray(ext_len)
    ext[0:2] = w(s["pc"])
    ext[2] = rng.choice([0, 1, 2] + ([3] if version == 3 else []))
    if version == 3: ext[51] = rng.choice([0, 1, 16])  # the M.G.T., read for machine 3
    ext[5] = rng.choice([0, 0x80])  # 16K in Spectaculator's files: read as a 48K
    s["t"] = 0
    if version == 3:
        t = rng.randrange(69888)
        if rng.random() < 0.15:  # a counter out of range gives 0
            low, high = rng.randrange(65536), rng.randrange(256)
            t = ((high + 1) % 4 + 1) * QUARTER - (low + 1)
            if not 0 <= t < 69888:
                t = 0
        else:
            low, high = QUARTER - t % QUARTER - 1, (t // QUARTER + 3) % 4
        ext[23:25] = w(low)
        ext[25] = high
        s["t"] = t
    pages = [(8, 0), (4, 16384), (5, 32768)]
    rng.shuffle(pages)
    body = b""
    for number, at in pages:
        data = bytes(ram[at:at + 16384])
        if rng.random() < 0.5:
            packed = pack(data)
            body += w(len(packed)) + bytes([number]) + packed
        else:
            body += w(0xFFFF) + bytes([number]) + data
    if rng.random() < 0.2:  # a page that a 48K has not, read and left
        body += w(0xFFFF) + bytes([rng.choice([1, 2, 3, 6, 7, 9, 10, 11, 18])]) + bytes(16384)
    if rng.random() < 0.2:  # .slt data after the pages, left
        body += b"\0\0\0SLT" + bytes(rng.randrange(256) for _ in range(20))
    return head + w(ext_len) + bytes(ext) + body


def random_pages(rng):
    """The 8 pages of a 128K, built like random_ram"""
    data = random_ram(rng) + random_ram(rng) + random_ram(rng)[:32768]
    return [bytes(data[k * 16384:(k + 1) * 16384]) for k in range(8)]


def port_7ffd(rng):
    return rng.randrange(32) | rng.choice([0, 0, 32, 64, 128, 192])


def expect_128(s, pages, v7ffd, chosen=0, regs=None):
    s["machine"] = 128; s["pages"] = pages
    s["port"] = [v7ffd & 7, v7ffd >> 4 & 1, 7 if v7ffd & 8 else 5, 1 if v7ffd & 32 else 0]
    regs = regs or [0] * 16
    s["ay"] = [chosen & 15] + [regs[k] & AY_MASKS[k] for k in range(16)]


def sna128(rng, s, longer=None):
    pages = random_pages(rng); v = port_7ffd(rng); paged = v & 7
    s["sp"] = rng.randrange(65536); s["pc"] = rng.randrange(65536)
    s["iff1"] = s["iff2"] = rng.randrange(2); s["t"] = 0
    head = (bytes([s["i"]]) + w(s["hl'"]) + w(s["de'"]) + w(s["bc'"]) + w(s["af'"]) + w(s["hl"]) + w(s["de"])
            + w(s["bc"]) + w(s["iy"]) + w(s["ix"]) + bytes([4 * s["iff2"], s["r"]]) + w(s["af"]) + w(s["sp"])
            + bytes([s["im"], s["border"]]))
    rest = [pages[k] for k in range(8) if k not in (2, 5, paged)]
    if longer is None: longer = paged in (2, 5) or rng.random() < 0.3
    if longer and len(rest) == 5: rest.append(bytes(rng.randrange(256) for _ in range(16384)))  # read past
    expect_128(s, pages, v)
    return head + pages[5] + pages[2] + pages[paged] + w(s["pc"]) + bytes([v, rng.randrange(2)]) + b"".join(rest)


def z80_128(rng, s):
    version = rng.choice([2, 3])
    s["pc"] = rng.randrange(65536)
    head = z80_head(rng, s, 0)
    ext_len = 23 if version == 2 else rng.choice([54, 55])
    ext = bytearray(ext_len)
    ext[0:2] = w(s["pc"])
    ext[2] = rng.choice(([3, 4] if version == 2 else [4, 5, 6]) + [12])
    if version == 3: ext[51] = rng.choice([0, 1, 16])  # the M.G.T., read for machine 6
    v = port_7ffd(rng); ext[3] = v
    ext[5] = rng.choice([0, 0x80])  # the +2 in Spectaculator's files
    chosen = rng.randrange(256); regs = [rng.randrange(256) for _ in range(16)]
    ext[6] = chosen; ext[7:23] = bytes(regs)
    s["t"] = 0
    if version == 3:
        t = rng.randrange(70908)
        if rng.random() < 0.15:
            low, high = rng.randrange(65536), rng.randrange(256)
            t = ((high + 1) % 4 + 1) * QUARTER128 - (low + 1)
            if not 0 <= t < 70908: t = 0
        else:
            low, high = QUARTER128 - t % QUARTER128 - 1, (t // QUARTER128 + 3) % 4
        ext[23:25] = w(low); ext[25] = high; s["t"] = t
    pages = random_pages(rng)
    numbers = list(range(3, 11)); rng.shuffle(numbers)
    body = b""
    for number in numbers:
        data = pages[number - 3]
        if rng.random() < 0.5:
            packed = pack(data); body += w(len(packed)) + bytes([number]) + packed
        else: body += w(0xFFFF) + bytes([number]) + data
    if rng.random() < 0.2:  # ROM pages, the Multiface, pages a 128K has not: read and left
        body += w(0xFFFF) + bytes([rng.choice([1, 2, 11, 12, 18])]) + bytes(16384)
    if rng.random() < 0.2: body += b"\0\0\0SLT" + bytes(rng.randrange(256) for _ in range(20))
    expect_128(s, pages, v, chosen, regs)
    return head + w(ext_len) + bytes(ext) + body


def broken(rng, ram):
    """Files that must give -4593"""
    global BROKEN_KIND
    s = random_state(rng)
    kind = BROKEN_KIND = rng.randrange(15)
    if kind == 14:  # version 3 with an M.G.T. of an unknown kind
        while True:
            f = bytearray(z80_128(rng, s) if rng.random() < 0.5 else z80_v23(rng, ram, s, 3))
            if f[30] != 23: break
        f[34] = 6 if f[34] in (4, 5, 6, 12) else 3; f[83] = rng.choice([2, 3, 15, 17, 255])
        return "z80", bytes(f)
    if kind == 9:  # 128K .sna: the short file with page 5 or 2 at $C000 needs a sixth page
        f = bytearray(sna128(rng, s, longer=False))
        while f[49181] & 7 not in (2, 5): f = bytearray(sna128(rng, s, longer=False))
        return "sna", bytes(f[:131103])
    if kind == 10:  # 128K .sna: page 5 or 2 at $C000, the copy not the same
        f = bytearray(sna128(rng, s))
        while f[49181] & 7 not in (2, 5): f = bytearray(sna128(rng, s))
        f[32795 + rng.randrange(16384)] ^= 1 << rng.randrange(8)
        return "sna", bytes(f)
    if kind == 11:  # 128K .z80: a page left out, or one given twice
        f = z80_128(rng, s); head = 32 + f[30] + f[31] * 256; blocks = []; at = head
        while at < len(f) and f[at:at + 3] != b"\0\0\0":
            n = f[at] | f[at + 1] << 8; n = 16384 if n == 0xFFFF else n; blocks.append(f[at:at + 3 + n]); at += 3 + n
        blocks = [b for b in blocks if 3 <= b[2] <= 10]
        if rng.random() < 0.5: del blocks[rng.randrange(len(blocks))]
        else: blocks.insert(rng.randrange(len(blocks) + 1), rng.choice(blocks))
        return "z80", f[:head] + b"".join(blocks)
    if kind == 12:  # a 48K .z80 with a page given twice that libspectrum keeps
        f = z80_v23(rng, ram, s, rng.choice([2, 3])); head = 32 + f[30] + f[31] * 256  # before any .slt data
        n = rng.choice([6, 7, 9, 10, 12, 18])
        return "z80", f[:head] + 2 * (w(0xFFFF) + bytes([n]) + bytes(16384)) + f[head:]
    if kind == 13:  # 128K .z80 cut short
        f = z80_128(rng, s)
        return "z80", f[:rng.randrange(20, len(f) - 1)]
    if kind == 7:  # cut inside the second header
        f = z80_v23(rng, ram, s, rng.choice([2, 3]))
        return "z80", f[:rng.randrange(32, 32 + f[30] + 1)]
    if kind == 8:  # a page of the 48K left out, or given twice
        f = bytearray(z80_head(rng, s, 0) + w(23) + bytes(23))
        numbers = rng.choice([[8, 4], [8, 5], [4, 5], [8, 8, 4], [5, 4, 4]])
        return "z80", bytes(f) + b"".join(w(0xFFFF) + bytes([n]) + bytes(16384) for n in numbers)
    if kind == 0:
        return "sna", sna(rng, ram, s)[:-1]
    if kind == 1:
        f = bytearray(sna(rng, ram, s))
        f[23:25] = w(rng.choice([0x3FFF, 0, 0xFFFF]))
        return "sna", bytes(f)
    if kind == 2:  # 128K with the pages of a 48K
        f = bytearray(z80_v23(rng, ram, s, 2))
        f[34] = 3
        return "z80", bytes(f)
    if kind == 3:  # a 128K with the pages of a 48K, or another machine
        f = bytearray(z80_v23(rng, ram, s, 3))
        f[34] = rng.choice([4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 128])
        return "z80", bytes(f)
    if kind == 4:  # cut short
        f = z80_v23(rng, ram, s, rng.choice([2, 3]))
        return "z80", f[:rng.randrange(20, len(f) - 1)]
    if kind == 5:  # a page that is not 16 KiB
        f = bytearray(z80_head(rng, s, 0) + w(23) + bytes(23))
        packed = pack(bytes(ram[:16000]))
        return "z80", bytes(f) + w(len(packed)) + bytes([8]) + packed
    f = bytearray(z80_head(rng, s, 0) + w(rng.choice([22, 24, 56])) + bytes(60))  # unknown header length
    return "z80", bytes(f)


FORTH = r"""INCLUDE emu/zx/load.fs
ALSO Z80 ALSO SPECTRUM DECIMAL
VARIABLE OUT
: SHOW ( -- )
 R.PC @ . R.SP @ . AF@ . R.BC @ . R.DE @ . R.HL @ . R.IX @ . R.IY @ . R.AF' @ . R.BC' @ . R.DE' @ . R.HL' @ .
 R.I @ . R-REG . IFF1 @ . IFF2 @ . R.IM @ . BORDER @ . CYCLES @ . IS-128K @ IF
  PAGED @ . ROM# @ . SHOWN @ . LOCKED @ 0<> 1 AND . AY-CHOSEN @ . 16 0 DO AY-REGS I + C@ . LOOP
  ZX-SELECT @ . 15 0 DO I ZX-R@ . LOOP THEN CR ;
: RAM-OUT ( c-addr u -- ) W/O BIN CREATE-FILE THROW >R
 IS-128K @ IF 8 0 DO I BANK-HOST 16384 R@ WRITE-FILE THROW LOOP ELSE MEMORY $4000 + 49152 R@ WRITE-FILE THROW THEN
 R> CLOSE-FILE THROW ;
: GOOD ( c-addr u xt c-addr' u' -- ) 2>R CATCH ?DUP IF ." error " . 2DROP CR ELSE SHOW 2R@ RAM-OUT THEN 2R> 2DROP ;
: MIX ( hash n -- hash' ) + 31 * $FFFFFFFFFFFF AND ;
: SUM ( hash addr len -- hash' ) 0 ?DO DUP I + @ ROT SWAP MIX SWAP 8 +LOOP DROP ;
: MACHINE-NOW ( -- hash ) \ all that a snapshot sets
 0 MEMORY 65536 SUM BANKS 131072 SUM R.PC @ MIX R.SP @ MIX AF@ MIX R.BC @ MIX R.DE @ MIX R.HL @ MIX R.IX @ MIX
 R.IY @ MIX R.AF' @ MIX R.BC' @ MIX R.DE' @ MIX R.HL' @ MIX R.I @ MIX R-REG MIX IFF1 @ MIX IFF2 @ MIX R.IM @ MIX
 BORDER @ MIX CYCLES @ MIX IS-128K @ MIX 128K? @ MIX PAGED @ MIX ROM# @ MIX SHOWN @ MIX LOCKED @ MIX
 AY-CHOSEN @ MIX AY-REGS 16 0 DO DUP I + C@ ROT SWAP MIX SWAP LOOP DROP ZX-SELECT @ MIX 15 0 DO I ZX-R@ MIX LOOP ;
: BAD ( c-addr u xt -- ) \ the machine must stay as it was
 MACHINE-NOW >R CATCH ." error " . MACHINE-NOW R> = IF ." kept" ELSE ." changed" THEN CR ;
: AS-128K ( -- ) \ a 128K running, with page 3 at $C000 and the AY set
 128K POWER 12345 R.PC ! 3 PAGING 7 $FFFD PORT-WRITE-128 $2A $BFFD PORT-WRITE-128 100 CYCLES ! ;
"""


def main():
    sigma = sys.argv[1]
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 60
    rng = random.Random(int(sys.argv[3]) if len(sys.argv) > 3 else 1)
    with tempfile.TemporaryDirectory() as tmp:
        script = [FORTH, "POWER 12345 R.PC !"]
        expected = []
        for n in range(count):
            ram = random_ram(rng)
            s = random_state(rng)
            kind = n % 6
            if kind == 0:
                name, data = "sna", sna(rng, ram, s)
            elif kind == 1:
                name, data = "z80", z80_v1(rng, ram, s)
            elif kind == 4:
                name, data = "sna", sna128(rng, s)
            elif kind == 5:
                name, data = "z80", z80_128(rng, s)
            else:
                name, data = "z80", z80_v23(rng, ram, s, kind)
            path = os.path.join(tmp, f"{n}.{name}")
            with open(path, "wb") as f:
                f.write(data)
            word = "SNA-LOAD" if name == "sna" else "Z80-LOAD"
            script.append(f'S" {path}" \' {word} S" {path}.ram" GOOD')
            expected.append(("good", path, s, ram))
        for n in range(count // 2):
            name, data = broken(rng, random_ram(rng))
            path = os.path.join(tmp, f"bad{n}-kind{BROKEN_KIND}.{name}")
            with open(path, "wb") as f:
                f.write(data)
            word = "SNA-LOAD" if name == "sna" else "Z80-LOAD"
            start = "AS-128K" if n % 2 else "48K POWER 12345 R.PC !"
            script.append(f'{start} S" {path}" \' {word} BAD')
            expected.append(("bad", path, None, None))
        script.append("BYE")
        fs = os.path.join(tmp, "run.fs")
        with open(fs, "w") as f:
            f.write("\n".join(script) + "\n")
        out = subprocess.run([sigma, fs], capture_output=True, text=True, timeout=600).stdout
        lines = [x for x in out.splitlines() if x.strip() and not x.startswith("WARNING")]
        failures = 0
        if len(lines) != len(expected):
            print("lines:", len(lines), "expected:", len(expected))
            print(out[-2000:])
            sys.exit(1)
        for line, (kind, path, s, ram) in zip(lines, expected):
            if kind == "bad":
                if line.split() != ["error", "-4593", "kept"]:
                    failures += 1
                    print("FAIL", path, line)
                continue
            got = line.split()
            want = [s[k] for k in REGS]
            if s.get("machine") == 128:
                ay = s["ay"]; want += s["port"] + ay + [ay[0]] + ay[1:16]
                ram = b"".join(s["pages"])
            if got[0] == "error" or [int(x) for x in got] != want:
                failures += 1
                print("FAIL", path, "\n  got ", got, "\n  want", want)
                continue
            with open(path + ".ram", "rb") as f:
                if f.read() != bytes(ram):
                    failures += 1
                    print("FAIL RAM", path)
        print(f"{len(expected)} files, {failures} failed")
        sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
