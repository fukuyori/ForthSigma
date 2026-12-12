#!/usr/bin/env python3
"""Run a ROM (mappers 0 to 4) in emu/nes/nes.fs and in nes_model.py; compare every picture, its sound, the RAM (also that of the cartridge) and the state of the CPU after each.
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


def program(rnd, mapper=0):
    """An iNES file: random writes and reads of the registers, sprite DMA, waiting loops, and an NMI handler of the same kind."""
    def part(count, main):
        out = bytearray(); lda = lambda b: bytes((0xA9, b)); sta = lambda a: bytes((0x8D, a & 255, a >> 8)); any_ = lambda: rnd.randrange(256)
        for _ in range(count):
            if mapper == 4 and rnd.random() < .06:     # the picture off, and bit 12 of the address switched with $2006, as the test ROMs of the MMC3 do
                out += lda(0) + sta(0x2001) + b''.join(lda(rnd.choice((0, 0x10, 0x0F, 0x1F, 0x3F))) + sta(0x2006) + lda(any_()) + sta(0x2006) for _ in range(rnd.randrange(1, 6))) + (lda(0x1E) + sta(0x2001)) * rnd.randrange(2); continue
            if mapper == 4 and rnd.random() < .2: out += lda(rnd.choice((8, 16, 0x88, 0x90, 0x28, 0x20, 0xA0, 0x30, 24, 0))) + sta(0x2000) + (lda(0x1E) + sta(0x2001)) * rnd.randrange(2); continue
            if mapper and rnd.random() < .25: out += banks(rnd, mapper); continue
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
    if rnd.random() < .1 and not mapper: # NMI switched on at the very end of vblank, then DMA at once: that NMI comes after the next picture has begun
        rest = rnd.randrange(29662, 29672) - 16 - 23 * 1281; k = (rest - 9) // 5; rest -= 5 * k + 1
        code = bytes((0xA2, 0xFF, 0x9A, 0xA9, 0x80)) + bytes((0xA0, 0, 0x88, 0xD0, 0xFD)) * 23 + bytes((0xA0, k, 0x88, 0xD0, 0xFD)) + bytes((0x24, 0)) * (rest % 2) + b'\xEA' * ((rest - rest % 2 * 3) // 2)
        code += bytes((0x8D, 0, 0x20, 0x8D, 0x14, 0x40)); here = 0x8000 + len(code); code += bytes((0x4C, here & 255, here >> 8)); nmi = 0x8000 + len(code); code += bytes((0xE6, 0x10, 0xA6, 0x10, 0x40))
        return image(rnd, code, nmi, nmi)
    if rnd.random() < .3 and not mapper: # a looping DMC with or without its interrupt, or the frame interrupt, against a loop full of I/O: all the ways in which they can meet
        lda = lambda b: bytes((0xA9, b)); sta = lambda a: bytes((0x8D, a & 255, a >> 8)); frame = rnd.random() < .4; again = lda(0x10) + sta(0x4015)
        code = bytes((0xA2, 0xFF, 0x9A)) + lda(rnd.randrange(256)) + sta(0x4012) + lda(0) + sta(0x4013) + lda(rnd.choice((0x4F, 0x8F, 0x8F, 0x4E))) + sta(0x4010) + lda(0 if frame else 0x40) + sta(0x4017) + (b'' if frame else again) + b'\x58'
        top = 0x8000 + len(code); code += lda(1) + sta(0x4016) + lda(0) + sta(0x4016)
        for _ in range(rnd.choice((5, 12, 30))):
            port = rnd.choice((0x4000, 0x4016, 0x4016, 0x4017, 0x4015, 0x2002, 0x2007, 0x5123)); low, high = port & 255, port >> 8
            code += rnd.choice((bytes((0xAD, low, high, 0x9D, 0, 3, 0xE8)), bytes((0xAD, low, high, 0x9D, 0, 3, 0xE8)), bytes((0xAD, low, high, 0x9D, 0, 3, 0xE8)), bytes((0xEE, rnd.choice((0x11, 0x00)), 0x40)), bytes((0xEE, 7, 0x20)), b'\xE8', b'\xE8\xA5\x10', b'\xEA'))
        code += (b'' if frame else again) + bytes((0x4C, top & 255, top >> 8)); nmi = 0x8000 + len(code)
        code += bytes((0x48, 0x8A, 0x9D, 0, 2, 0xAD, 0x15, 0x40, 0x85, 0x13, 0xA9, 0x10, 0x8D, 0x15, 0x40, 0xE6, 0x10, 0x68, 0x40)); return image(rnd, code, nmi, nmi)
    code = bytes((0xA2, 0xFF, 0x9A))
    if mapper and rnd.random() < .5:     # a sample that goes on while the banks change
        for reg, v in ((0x12, rnd.choice((0xC0, 0xE0, rnd.randrange(256)))), (0x13, 255), (0x10, rnd.choice((0x4F, 0x4C))), (0x17, 0x40), (0x15, 16)): code += bytes((0xA9, v, 0x8D, reg, 0x40))
    top = 0x8000 + len(code); code += part(rnd.choice((8, 40, 100 if mapper == 4 else 200)), True)
    if mapper == 4 and rnd.random() < .3: code += (b''.join(bytes((0xEE, 4 * rnd.randrange(64) + 1, 2)) for _ in range(8)) + bytes((0xA9, 2, 0x8D, 0x14, 0x40))) * rnd.randrange(2) + bytes((0xA0, rnd.choice((20, 60, 200)), 0xA2, 0, 0xCA, 0xD0, 0xFD, 0x88, 0xD0, 0xF8))     # a long wait without I/O, perhaps after a sprite DMA with other tiles: the interrupt must be planned at the end of a picture
    code += bytes((0x4C, top & 255, top >> 8))
    nmi = 0x8000 + len(code); code += b'\x48' + part(rnd.choice((0, 2, 8)), False) + b'\x68\x40'; irq = 0x8000 + len(code); code += bytes((0x48, 0xAD, 0x15, 0x40, 0x8D, 0x15, 0x40)) + (bytes((0x8D, 0, 0xE0, 0xE6, 0x15)) + rnd.choice((b'', b'\x8D\x01\xE0')) if mapper == 4 else b'') + bytes((0x68, 0x40))
    return image(rnd, code, nmi, irq, mapper)


def banks(rnd, mapper):
    """Switch banks, or read what is there now into RAM."""
    lda = lambda b: bytes((0xA9, b)); any_ = lambda: rnd.randrange(256); high = lambda: rnd.choice((0x80, 0x9F, 0xA0, 0xB0, 0xC0, 0xDF, 0xE0, 0xF0)); sta = lambda a: bytes((0x8D, any_(), a)); r = rnd.random()
    if mapper == 4 and .12 < r < .40: return bytes((0xAD, any_(), rnd.choice((0x98, 0x9F, 0xB8, 0xBE, 0xD8, 0xDF, 0xF8, 0xFE)), 0x9D, any_(), rnd.choice((2, 3)), 0xE8))
    if mapper == 4 and r > .52:          # the line counter, or a bank
        even = lambda h, k, v: lda(v) + bytes((0x8D, any_() & 254 | k, h)); line = lambda: even(0xC0, 0, rnd.choice((0, 1, 2, 7, 30, 100, any_())))
        return rnd.choice((lambda: line() + even(0xC1, 1, 0) + even(0xE0, 1, 0) + b'\x58', line, lambda: even(0xDF, 1, 0), lambda: even(0xE0, 0, 0), lambda: even(0xFF, 1, 0) + b'\x58', lambda: even(0xA0, 0, any_()), lambda: even(0x80, 0, any_()) + even(0x80, 1, any_()), lambda: even(0x80, 0, any_()) + even(0x9F, 1, any_())))()
    if r < .12: return lda(rnd.choice((rnd.randrange(32), 0, 16))) + b'\x8D\x06\x20' + lda(rnd.choice((0, any_()))) + b'\x8D\x06\x20' + rnd.choice((b'\x8D\x07\x20' * 3, b'\xAD\x07\x20' + bytes((0xAD, 7, 0x20, 0x9D, any_(), 3)) * 3))   # patterns
    if r < .40: return bytes((0xAD, any_(), rnd.choice((0xB0, 0xB7, 0xBF, 0xF0, 0xF7, 0xFE)), 0x9D, any_(), rnd.choice((2, 3)), 0xE8))        # LDA bank, STA page,X, INX
    if r < .45: return rnd.choice((b'\x8D', b'\xAD', b'\xEE')) + bytes((any_(), rnd.choice((0x60, 0x7F)))) + b'\x85\x14'                          # the RAM of the cartridge
    if r < .52: return rnd.choice((b'\xEE', b'\xCE', b'\x0E')) + bytes((any_(), high()))                                                          # INC, DEC, ASL: two writes
    if mapper != 1: return lda(any_()) + sta(high())
    if r < .58: return lda(rnd.choice((0x80, 0xFF, 0, 1))) + sta(high())
    at = high(); v = rnd.randrange(16 if at >= 0xE0 and rnd.random() < .8 else 32);          # a value above 127 would be a reset
    return lda(v) + (sta(at) + b'\x4A') * 5


def image(rnd, code, nmi, irq, mapper=0):
    """With a mapper, each bank of 16 KiB (mapper 4: 8 KiB) holds the same code and vectors, so that it can run in any bank, and its own data after that."""
    trainer = rnd.randrange(4) == 0; vectors = struct.pack('<3H', nmi, 0x8000, irq); tiles = lambda n: bytes(rnd.choice((0, 255, rnd.randrange(256))) for _ in range(n)); flags = rnd.randrange(2) + 4 * trainer
    if not mapper: c = rnd.random() < .7; return b'NES\x1a' + bytes((2, c, flags)) + bytes(9) + rnd.randbytes(512 * trainer) + bytes(code + bytes(32762 - len(code)) + vectors) + tiles(8192 * c)
    size = 0x2000 if mapper == 4 else 0x4000; room = size - 0x800 if mapper == 4 else 0x3000; assert len(code) < room; n = rnd.choice(((), (2, 4, 8, 16, 32, 32), (2, 8, 16, 6), (1, 2), (2, 4, 16, 32))[mapper]); c = rnd.choice(((), (0, 0, 0, 1, 2, 16), (0, 0, 1), (1, 2, 4, 3), (0, 1, 4, 16, 32))[mapper])
    new = rnd.random() < .5; return b'NES\x1a' + bytes((n, c, flags | mapper << 4, 8 * new, rnd.choice((0, 16, 32)) if new and mapper in (2, 3) else 0)) + bytes(7) + rnd.randbytes(512 * trainer) \
        + b''.join(bytes(code) + bytes(room - len(code)) + rnd.randbytes(size - room - 6) + vectors for _ in range(n * 16384 // size)) + tiles(8192 * c)


def one(sigma, seed, mapper):
    rnd = random.Random(seed)
    with tempfile.TemporaryDirectory() as d:
        rom = Path(d, f'random-{seed}.nes'); rom.write_bytes(program(rnd, mapper))
        r = subprocess.run([sys.executable, __file__, sigma, str(rom), '12', str(seed)], capture_output=True, text=True); return r.returncode, (r.stdout + r.stderr[-600:]).strip()


def headers(sigma):
    """Files that LOAD-NES must refuse, and what it throws."""
    good = program(random.Random(1)); good = good[:5] + b'\1\0' + good[7:16] + bytes(40960); bad = 0
    for name, at, b, want in (('good', 0, b'N', 0), ('NES 2.0', 7, b'\x08', 0), ('no NES file', 0, b'X', -4601), ('no 26', 3, b'\0', -4601), ('mapper 1', 6, b'\x10', 0), ('mapper 5', 6, b'\x50', -4602), ('old tool', 7, b'DiskDude!', 0), ('no PRG', 4, b'\0', -4602), ('submapper', 6, b'\x10\x08\x50', -4602), ('PAL', 7, b'\x08\0\0\0\0\x01', 0), ('Dendy', 7, b'\x08\0\0\0\0\x03', -4602), ('both regions', 7, b'\x08\0\0\0\0\x02', 0), ('arcade', 7, b'\x09', -4602), ('CHR RAM 4 KiB', 5, b'\0\0\x08\0\0\0\x06', -4602), ('CHR RAM 8 KiB', 5, b'\0\0\x08\0\0\0\x07', 0), ('8 and 8 KiB at $6000', 7, b'\x08\0\0\x77', -4602), ('8 KiB with battery', 7, b'\x08\0\0\x70', 0), ('32 KiB at $6000', 7, b'\x08\0\0\x09', -4602), ('CHR RAM 16 KiB', 5, b'\0\0\x08\0\0\0\x08', -4602), ('mapper 64', 7, b'\x40', -4602),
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
        with ThreadPoolExecutor(cpu_count()) as pool: results = list(pool.map(lambda i: one(sys.argv[1], seed * 100000 + i, i % 5), range(n)))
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
        for i in range(0, len(states), max(1, n // 4)): start = 71680 * i + 16 * sum(s[7] for s in states[:i]); png(Path(sys.argv[5], f'{rom.stem}-{i:04}.png'), out[start:start + 61440])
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
        a, b = b''.join(nes.p.frames[i]), out[at:at + 61440]; colors |= set(b); samples = nes.s.samples(); heard = out[at + 61440:at + 61440 + 16 * count]; at += 61440 + 16 * count; ram = out[at:at + 10240]; at += 10240; real = bytes(nes.m.ram + nes.m.more)
        if ram != real: k = next(j for j in range(10240) if ram[j] != real[j]); print(f'{rom.name}: picture {i}: RAM at {k:04x} is {ram[k]:02x}, expected {real[k]:02x} (from 0800 on: $6000)'); sys.exit(1)
        if struct.pack(f'<{2 * len(samples)}q', *(v for pair in samples for v in pair)) != heard: print(f'{rom.name}: picture {i}: the sound differs, {count} samples, expected {len(samples)}'); sys.exit(1)
        if a != b:
            k = next(j for j in range(61440) if a[j] != b[j]); print(f'{rom.name}: picture {i} differs at line {k >> 8} x {k & 255}'); sys.exit(1)
    if seed and left is None and len(states) < n and 'ERROR #-4500' in r.stdout:      # a random program that runs into data: the model must stop at the same place
        place = r.stdout.split('stopped at ')[-1].split()[0]
        try:
            for _ in range(40000): nes.instruction()
        except RuntimeError as e:
            if str(e).startswith('opcode') and int(str(e).split()[-1], 16) == int(place): left = len(states)
            elif 'not in this model' in str(e): left = len(states)      # it ran through the registers before: the model cannot follow
            else: print(f'{rom.name}: stopped at {int(place):04x}, the model: {e}')
    print(f'{rom.name}: {len(states) if left is None else left} of {n} pictures equal, {instructions} instructions, {nmis} NMIs, {irqs} IRQs, {len(nes.s.fetches)} DMC bytes, {len(colors)} colors' + ('; then it left the model' if left is not None else '' if len(states) == n else f'; stopped: {r.stdout[-250:]!r} {r.stderr[-250:]!r}'))
    sys.exit(left is None and len(states) != n)


if __name__ == '__main__': main()
