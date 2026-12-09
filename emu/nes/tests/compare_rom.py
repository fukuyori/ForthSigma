#!/usr/bin/env python3
"""Run a ROM (mapper 0) in emu/nes/nes.fs and in nes_model.py; compare every picture, its sound, the RAM and the state of the CPU after each.
From the repository root: python3 emu/nes/tests/compare_rom.py SIGMA ROM [pictures] [seed for random buttons, 0 for none] [folder for PNG files]
Without a ROM file: python3 emu/nes/tests/compare_rom.py SIGMA random [programs] [seed]: short programs made at random, 12 pictures each."""
import random, struct, subprocess, sys, tempfile, zlib
from pathlib import Path
from nes_model import NES



def color(n):
    """About the color on an NTSC screen: the two signal levels of the chip, and the hue as a phase of 30 degrees a step."""
    from math import cos, pi, sin
    hue, level = n & 15, n >> 4; low, high = ((-.117, .397), (.0, .681), (.308, 1.0), (.715, 1.0))[level]
    if hue == 0: low = high
    if hue == 13: high = low
    if hue > 13: return bytes(3)
    y, s = (low + high) / 2, (high - low) / 2 * 1.1; a = pi * (6.3 - hue) / 6
    i, q = s * cos(a), s * sin(a)
    return bytes(round(255 * min(1, max(0, v)) ** .9) for v in (y + .956 * i + .619 * q, y - .272 * i - .647 * q, y - 1.106 * i + 1.703 * q))


RGB = b''.join(color(n) for n in range(64))


def png(path, dots):
    rows = b''.join(b'\0' + b''.join(RGB[3 * c:3 * c + 3] for c in dots[y * 256:y * 256 + 256]) for y in range(240))
    part = lambda k, d: struct.pack('>I', len(d)) + k + d + struct.pack('>I', zlib.crc32(k + d))
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>2I5B', 256, 240, 8, 2, 0, 0, 0)) + part(b'IDAT', zlib.compress(rows)) + part(b'IEND', b''))


def program(rnd):
    """An iNES file: random writes and reads of the registers, sprite DMA, waiting loops, and an NMI handler of the same kind."""
    def part(count, main):
        out = bytearray(); lda = lambda b: bytes((0xA9, b)); sta = lambda a: bytes((0x8D, a & 255, a >> 8)); any_ = lambda: rnd.randrange(256)
        for _ in range(count):
            r = rnd.random()
            if r < .16: out += lda(rnd.choice((0x80, 0x88, 0x90, 0xA0, 0x00, 0x80, any_()))) + sta(0x2000)                  # NMI on and off
            elif r < .24: out += lda(rnd.choice((0x1E, 0x1E, 0x18, 0x0A, 0x14, 0, any_()))) + sta(0x2001)
            elif r < .34: out += bytes((0x2C, 2, 0x20 + 8 * rnd.randrange(4)))                                             # BIT status
            elif r < .40: out += lda(any_()) + sta(0x2005) + lda(any_()) + sta(0x2005)
            elif r < .46: out += lda(rnd.choice((0x20, 0x23, 0x3F, 0x0F))) + sta(0x2006) + lda(any_()) + sta(0x2006) + sta(0x2007) * rnd.randrange(9)
            elif r < .50: out += bytes((0xAD, rnd.choice((4, 7)), 0x20, 0x9D, any_(), rnd.choice((2, 3))))                  # LDA register, STA page,X
            elif r < .57: out += lda(0) + sta(0x2003) * rnd.randrange(2) + lda(rnd.choice((2, 2, 2, 3, 0x80, 0x80, 0x20, 0x40))) + sta(0x4014)
            elif r < .63: out += lda(1) + sta(0x4016) + lda(0) + sta(0x4016) + bytes((0xAD, 0x16, 0x40, 0x4A, 0x26, 0x10)) * 8
            elif r < .70: out += bytes((0xEE, rnd.choice((0, 1, 5, 6, 7)), 0x20)) if rnd.random() < .5 else bytes((0xFE, any_(), 2))  # INC
            elif r < .78: out += bytes((0xA0, rnd.choice((1, 5, 30, 200, 255)), 0x88, 0xD0, 0xFD))                         # a delay
            elif r < .88 and main: out += bytes((0xA0, 0, 0x88, 0xF0, 5, 0x2C, 2, 0x20, rnd.choice((0x10, 0x50, 0x70)), 0xF8))  # wait for a flag, at most 255 times
            elif r < .93:
                for _ in range(rnd.randrange(1, 6)):                                                                       # sound, its interrupts and the DMC
                    reg = rnd.choice((0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 14, 15, 16, 16, 17, 18, 19, 21, 21, 23, 23)); out += lda({16: rnd.choice((0x8F, 0x0F, 0x4F, 0x8D, any_())), 19: rnd.choice((0, 1, any_())), 21: rnd.choice((31, 16, any_())), 23: rnd.choice((0, 0, 0x40, 0x80))}.get(reg, any_())) + sta(0x4000 + reg)
            elif r < .96: out += rnd.choice((b'\x58', b'\x58', b'\x58', b'\x78', b'\xAD\x15\x40\x85\x12', b'\xEE\x15\x40'))         # CLI, SEI, status
            else: out += rnd.choice((b'\xE8', b'\xEA', b'\xE6\x11', b'\xA6\x10', b'\x48\x68', b'\x08\x28', b'\x00\xEA' if main else b'\xEA'))
        return out
    if rnd.random() < .1:                # NMI switched on at the very end of vblank, then DMA at once: that NMI comes after the next picture has begun
        rest = rnd.randrange(29662, 29672) - 16 - 23 * 1281; k = (rest - 9) // 5; rest -= 5 * k + 1
        code = bytes((0xA2, 0xFF, 0x9A, 0xA9, 0x80)) + bytes((0xA0, 0, 0x88, 0xD0, 0xFD)) * 23 + bytes((0xA0, k, 0x88, 0xD0, 0xFD)) + bytes((0x24, 0)) * (rest % 2) + b'\xEA' * ((rest - rest % 2 * 3) // 2)
        code += bytes((0x8D, 0, 0x20, 0x8D, 0x14, 0x40)); here = 0x8000 + len(code); code += bytes((0x4C, here & 255, here >> 8)); nmi = 0x8000 + len(code); code += bytes((0xE6, 0x10, 0xA6, 0x10, 0x40))
        return image(rnd, code, nmi, nmi)
    if rnd.random() < .3:                # a looping DMC with or without its interrupt, or the frame interrupt, against a loop full of I/O: all the ways in which they can meet
        lda = lambda b: bytes((0xA9, b)); sta = lambda a: bytes((0x8D, a & 255, a >> 8)); frame = rnd.random() < .4; again = lda(0x10) + sta(0x4015)
        code = bytes((0xA2, 0xFF, 0x9A)) + lda(rnd.randrange(256)) + sta(0x4012) + lda(0) + sta(0x4013) + lda(rnd.choice((0x4F, 0x8F, 0x8F, 0x4E))) + sta(0x4010) + lda(0 if frame else 0x40) + sta(0x4017) + (b'' if frame else again) + b'\x58'
        top = 0x8000 + len(code); code += lda(1) + sta(0x4016) + lda(0) + sta(0x4016)
        for _ in range(rnd.choice((5, 12, 30))):
            port = rnd.choice((0x4000, 0x4016, 0x4016, 0x4017, 0x4015, 0x2002, 0x2007, 0x5123)); low, high = port & 255, port >> 8
            code += rnd.choice((bytes((0xAD, low, high, 0x9D, 0, 3, 0xE8)), bytes((0xAD, low, high, 0x9D, 0, 3, 0xE8)), bytes((0xAD, low, high, 0x9D, 0, 3, 0xE8)), bytes((0xEE, rnd.choice((0x11, 0x00)), 0x40)), bytes((0xEE, 7, 0x20)), b'\xE8', b'\xE8\xA5\x10', b'\xEA'))
        code += (b'' if frame else again) + bytes((0x4C, top & 255, top >> 8)); nmi = 0x8000 + len(code)
        code += bytes((0x48, 0x8A, 0x9D, 0, 2, 0xAD, 0x15, 0x40, 0x85, 0x13, 0xA9, 0x10, 0x8D, 0x15, 0x40, 0xE6, 0x10, 0x68, 0x40)); return image(rnd, code, nmi, nmi)
    code = bytes((0xA2, 0xFF, 0x9A)); top = 0x8000 + len(code); code += part(rnd.choice((8, 40, 200)), True); code += bytes((0x4C, top & 255, top >> 8))
    nmi = 0x8000 + len(code); code += b'\x48' + part(rnd.choice((0, 2, 8)), False) + b'\x68\x40'; irq = 0x8000 + len(code); code += bytes((0x48, 0xAD, 0x15, 0x40, 0x8D, 0x15, 0x40, 0x68, 0x40))
    return image(rnd, code, nmi, irq)


def image(rnd, code, nmi, irq):
    prg = bytearray(code + bytes(32768 - len(code))); trainer = rnd.randrange(4) == 0
    prg[32762:] = struct.pack('<3H', nmi, 0x8000, irq)
    return b'NES\x1a' + bytes((2, 1, rnd.randrange(2) + 4 * trainer)) + bytes(9) + rnd.randbytes(512 * trainer) + bytes(prg) + bytes(rnd.choice((0, 255, rnd.randrange(256))) for _ in range(8192))


def one(sigma, seed):
    rnd = random.Random(seed)
    with tempfile.TemporaryDirectory() as d:
        rom = Path(d, f'random-{seed}.nes'); rom.write_bytes(program(rnd))
        r = subprocess.run([sys.executable, __file__, sigma, str(rom), '12', str(seed)], capture_output=True, text=True); return r.returncode, (r.stdout + r.stderr[-600:]).strip()


def headers(sigma):
    """Files that LOAD-NES must refuse, and what it throws."""
    good = program(random.Random(1)); good = good[:6] + b'\0' + good[7:16] + bytes(40960); bad = 0
    for name, at, b, want in (('good', 0, b'N', 0), ('NES 2.0', 7, b'\x08', 0), ('no NES file', 0, b'X', -4601), ('no 26', 3, b'\0', -4601), ('mapper 1', 6, b'\x10', -4602), ('mapper 64', 7, b'\x40', -4602),
                              ('mapper 256', 7, b'\x08\x01', -4602), ('large', 7, b'\x08\0\x01', -4602), ('three PRG', 4, b'\x03', -4602), ('two CHR', 5, b'\x02', -4602), ('four screens', 6, b'\x08', -4602), ('short', None, b'', -4603)):
        data = good[:20000] if at is None else good[:at] + b + good[at + len(b):]
        with tempfile.TemporaryDirectory() as d:
            Path(d, 'x.nes').write_bytes(data)
            r = subprocess.run([sigma, 'emu/nes/tests/rom_replay.fs', '-e', f': TRY S" {d}/x.nes" [\'] LOAD-NES CATCH DUP IF NIP NIP THEN . DEPTH . ;', '-e', 'TRY BYE'], capture_output=True, text=True)
        if r.stdout.split() != [str(want), '0']: bad += 1; print(f'header {name}: {r.stdout[-200:]!r}, expected {want}')
    return bad


def main():
    if sys.argv[2] == 'random':
        from concurrent.futures import ThreadPoolExecutor
        from os import cpu_count
        n = int(sys.argv[3]) if len(sys.argv) > 3 else 60; seed = int(sys.argv[4]) if len(sys.argv) > 4 else 1
        with ThreadPoolExecutor(cpu_count()) as pool: results = list(pool.map(lambda i: one(sys.argv[1], seed * 100000 + i), range(n)))
        bad = [text for code, text in results if code]; print('\n'.join(bad[:8]))
        total = lambda word: sum(int(text.split(' ' + word)[0].split()[-1]) for code, text in results if not code)
        wrong = headers(sys.argv[1]); print(f'{n} programs, {total("instructions")} instructions, {total("NMIs")} NMIs, {total("IRQs")} IRQs, {total("DMC")} DMC bytes, {len(bad)} different, {wrong} headers wrong'); sys.exit(bool(bad or wrong))
    sigma = str(Path(sys.argv[1]).resolve()); rom = Path(sys.argv[2]); n = int(sys.argv[3]) if len(sys.argv) > 3 else 60; seed = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    rnd = random.Random(seed); held = 0; pads = []
    for i in range(n):
        if seed and i % 7 == 0: held = rnd.choice((0, 1, 2, 8, 8, 16, 32, 64, 128, 129, 65))
        pads.append(held)
    with tempfile.TemporaryDirectory() as d:
        Path(d, 'run.fs').write_text(''.join(f'{b} ONE-PICTURE\n' for b in pads)); Path(d, 'rom.nes').write_bytes(rom.read_bytes())
        r = subprocess.run([sigma, 'emu/nes/tests/rom_replay.fs', '-e', f'S" {d}/out" OUT-OPEN S" {d}/rom.nes" LOAD-NES', '-e', f'INCLUDE {d}/run.fs', '-e', 'OUT-CLOSE BYE'], capture_output=True, text=True)
        out = Path(d, 'out').read_bytes() if Path(d, 'out').exists() else b''
    states = [list(map(int, l.split())) for l in r.stdout.splitlines() if l.strip() and l.split()[0].isdigit()]; colors = set()
    if len(sys.argv) > 5:
        for i in range(0, len(states), max(1, n // 4)): start = 63488 * i + 16 * sum(s[7] for s in states[:i]); png(Path(sys.argv[5], f'{rom.stem}-{i:04}.png'), out[start:start + 61440])
    left = None; nes = NES(rom.read_bytes()); instructions = nmis = irqs = at = 0
    for i, want in enumerate(states):
        # the Forth side stops at the first end of an instruction at or after the start of line 242
        nes.held = pads[i]; count = want.pop()
        try:
            while nes.now < want[6]: nes.take and ((nmis := nmis + 1) if nes.nmi_next() else (irqs := irqs + 1)); nes.instruction(); instructions += 1
        except RuntimeError as e:
            if seed and i and 'not in this model' in str(e): left = i; break      # a random program whose stack has run over
            raise
        nes.p.run(max(nes.p.time, 3 * nes.now - 600)); got = nes.regs + [nes.now]
        if got != want: print(f'{rom.name}: picture {i}: CPU pc a x y s p cycles {want}, expected {got}'); sys.exit(1)
        a, b = b''.join(nes.p.frames[i]), out[at:at + 61440]; colors |= set(b); samples = nes.s.samples(); heard = out[at + 61440:at + 61440 + 16 * count]; at += 61440 + 16 * count; ram = out[at:at + 2048]; at += 2048
        if ram != nes.m.ram: k = next(j for j in range(2048) if ram[j] != nes.m.ram[j]); print(f'{rom.name}: picture {i}: RAM at {k:04x} is {ram[k]:02x}, expected {nes.m.ram[k]:02x}'); sys.exit(1)
        if struct.pack(f'<{2 * len(samples)}q', *(v for pair in samples for v in pair)) != heard: print(f'{rom.name}: picture {i}: the sound differs, {count} samples, expected {len(samples)}'); sys.exit(1)
        if a != b:
            k = next(j for j in range(61440) if a[j] != b[j]); print(f'{rom.name}: picture {i} differs at line {k >> 8} x {k & 255}'); sys.exit(1)
    print(f'{rom.name}: {len(states) if left is None else left} of {n} pictures equal, {instructions} instructions, {nmis} NMIs, {irqs} IRQs, {len(nes.s.fetches)} DMC bytes, {len(colors)} colors' + ('; then it left the model' if left is not None else '' if len(states) == n else f'; stopped: {r.stdout[-250:]!r} {r.stderr[-250:]!r}'))
    sys.exit(left is None and len(states) != n)


if __name__ == '__main__': main()
