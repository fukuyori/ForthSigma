#!/usr/bin/env python3
"""Run short programs made at random in emu/zx/zx.fs and in zx_model.py; compare after every picture: all dots,
the sound samples, every value that IN read, the registers and the T-state; and at the end all the RAM.
From the repository root: python3 emu/zx/tests/compare_zx.py SIGMA [programs] [seed] [pictures] [48|128]
The programs write the screen and the border, beep, read the keyboard and the floating bus, copy blocks, wait in
loops and in HALT, and use the stack, in memory with and without wait states, with interrupts in IM 1 and IM 2.
On the 128K they also change the page at $C000, the screen shown and the ROM (by OUT and by IN at $7FFD, now and
then locking it), write and read the AY, and use $C000-$FFFF (the stack, too) with the pages there."""
import random, struct, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from zx_model import Machine

HANDLER = bytes((0xF5, 0x3A, 0x00, 0x5F, 0x3C, 0x32, 0x00, 0x5F, 0xF1, 0xFB, 0xC9))  # count the interrupts at $5F00


def image(rnd, model=48):
    """64 KiB: a ROM of the test (JP to the program, the interrupt at $0038, the vector of IM 2 for I = $3C)
    and the program, at $6000 (with wait states) or $8000. On the 128K both ROMs start so."""
    mem = bytearray(65536); start = rnd.choice((0x6000, 0x8000)); sub = start + 0xF00
    if model == 128: start = 0x6000; sub = start + 0xF00   # page 5: at $C000 it is written only below $DF00
    mem[0:3] = bytes((0xC3, start & 255, start >> 8)); mem[0x38:0x38 + len(HANDLER)] = HANDLER
    mem[0x3CFF] = 0x38; mem[0x3D00] = 0; mem[0x7EFF] = 0x38; mem[0x7F00] = 0
    code = bytearray(); e = code.extend; b = lambda: rnd.randrange(256); w = lambda n: (n & 255, n >> 8)
    e((0x31,) + w(rnd.choice((0x7E80, 0xFE80 if model == 128 else 0xFF00))))
    e((0x3E, rnd.choice((0x3C, 0x7E)), 0xED, 0x47, 0xED, rnd.choice((0x56, 0x5E)), 0xFB))
    loop = start + len(code)
    for _ in range(rnd.randrange(5, 60)):
        if model == 128 and rnd.random() < .3: e(extra(rnd)); continue
        r = rnd.random()
        if r < .18:   # a write to the screen through HL
            e((0x26, rnd.choice((rnd.randrange(0x40, 0x5B), rnd.randrange(0x40, 0x60))), 0x2E, b()))
            e(rnd.choice(((0x36, b()), (0x70 | rnd.choice((0, 1, 2, 3, 7)),), (0x34,), (0x35,))))
        elif r < .26: e(rnd.choice(((0x7E,), (0xAE,), (0x86,), (0xCB, 0x46 | rnd.randrange(8) << 3), (0x46 | rnd.choice((0, 1, 2, 3, 7)) << 3,))))
        elif r < .34:
            e((0x3E, b(), 0x32) + w(rnd.randrange(0x4000, 0x6000)))
            if rnd.random() < .5: e((0x3A,) + w(b() << 8 | b()))
        elif r < .44: e((0x3E, rnd.choice((b(), b() & 0x17, 0x10, 0, 7)), 0xD3, rnd.choice((0xFE, 0xFE, b() & 0xFE))))
        elif r < .52: e((0x3E, rnd.choice((b(), 0xFE, 0x7F, rnd.randrange(0x40, 0x80))), 0xDB, rnd.choice((0xFE, 0xFF, 0x1F, b()))))
        elif r < .58:
            e((0x01, rnd.choice((0xFE, 0xFF, 0x1F, b())), rnd.choice((b(), rnd.randrange(0x40, 0x80), 0xFE))))
            e(rnd.choice(((0xED, 0x78), (0xED, 0x79))))
        elif r < .64:
            e((0x21,) + w(b() << 8 | b()) + (0x11,) + w(rnd.randrange(0x4000, 0x5E00)) + (0x01, rnd.randrange(1, 65), 0))
            e(rnd.choice(((0xED, 0xB0), (0xED, 0xA0))))
        elif r < .70: e((0x06, rnd.choice((1, 2, 7, 30, 100, 255)), 0x10, 0xFE))
        elif r < .74: k = rnd.randrange(4); e((0x18, k) + tuple(b() for _ in range(k)))
        elif r < .78: k = rnd.randrange(4); e((rnd.choice((0x20, 0x28, 0x30, 0x38)), k) + tuple(rnd.choice((0, 0x3C)) for _ in range(k)))
        elif r < .83:
            e((rnd.choice((0xC5, 0xD5, 0xE5, 0xF5)),))
            if rnd.random() < .5: e((0xE3,))
            e((rnd.choice((0xC1, 0xD1, 0xE1, 0xF1)),))
        elif r < .86: e((0xCD,) + w(sub))
        elif r < .90: e(bytes(rnd.choice((0x03, 0x13, 0x23, 0x0B, 0x1B, 0x2B)) for _ in range(rnd.randrange(1, 4))))
        elif r < .94: e(rnd.choice(((0xC6 | rnd.randrange(8) << 3, b()), (rnd.choice((0, 1, 2, 3, 7)) << 3 | rnd.choice((4, 5)),), (0x80 | rnd.randrange(8) << 3 | rnd.choice((0, 1, 2, 3, 7)),))))
        elif r < .96: e((0xFB, 0x76) if rnd.random() < .5 else (0xF3, 0x00, 0xFB))
        elif r < .98: e((0xDD, 0x21) + w(rnd.randrange(0x3F80, 0x6080)) + (0xDD, 0x7E, b()))
        else: e((0x3E, rnd.choice((0x3C, 0x7E)), 0xED, 0x47))
    e((0xC3,) + w(loop))
    assert len(code) < 0xF00
    mem[start:start + len(code)] = code
    mem[sub:sub + 4] = bytes(rnd.choice((0, 0x7E, 0x23)) for _ in range(3)) + b'\xC9'
    return bytes(mem)


def extra(rnd):
    """An instruction or two of the 128K."""
    b = lambda: rnd.randrange(256); w = lambda n: (n & 255, n >> 8); r = rnd.random()
    page = lambda: rnd.randrange(32) if rnd.random() < .97 else b()
    if r < .25:      # $7FFD, or another port that is it
        port = rnd.choice((0x7FFD, 0x7FFD, (b() & 0x7F) << 8 | (b() & 0xFD)))
        return (0x01,) + w(port) + (0x3E, page(), 0xED, 0x79)
    if r < .30: v = page(); return (0x3E, v & 0x7F, 0xD3, rnd.choice((0xFD, b() & 0xFD)))     # OUT (n),A: A is the high byte
    if r < .36:      # IN at a port that writes $7FFD: the keyboard, or nothing
        return (0x01,) + w(rnd.choice((0x7FFD, 0x7FFE, 0x7FFF, 0x3FFD, (b() & 0x7F) << 8 | (b() & 0xFD)))) + (0xED, 0x78)
    if r < .62:      # choose an AY register, write it
        reg = rnd.randrange(16) if rnd.random() < .95 else b(); value = b() if rnd.random() < .5 else rnd.randrange(16)
        out = (0x01,) + w(rnd.choice((0xFFFD, 0xFFFD, 0xC000 | (b() & 0x3FFD)))) + (0x3E, reg, 0xED, 0x79)
        return out + (0x06, rnd.choice((0xBF, 0xBF, 0x80 | (b() & 0x3F)))) + (0x3E, value, 0xED, 0x79)
    if r < .70: return (0x01,) + w(rnd.choice((0xFFFD, 0xFFFC, 0xBFFD, 0xC000 | b()))) + (0xED, 0x78)   # read the AY
    if r < .85:      # write at $C000: the screen of page 5 or 7 when there
        return (0x21,) + w(rnd.choice((rnd.randrange(0xC000, 0xDB00), rnd.randrange(0xC000, 0xDF00)))) + rnd.choice(((0x36, b()), (0x34,), (0x7E,)))
    if r < .92: return (0x3A,) + w(rnd.randrange(0xC000, 0x10000))
    return (0x21,) + w(rnd.randrange(0x4000, 0x10000)) + (0x11,) + w(rnd.randrange(0xC000, 0xDE00)) + (0x01, rnd.randrange(1, 65), 0, 0xED, 0xB0)


def keys(rnd):
    return [31 & ~(1 << rnd.randrange(5)) if rnd.random() < .1 else 31 for _ in range(8)]


def run(job):
    sigma, seed, count, pictures, model = job; bad = 0; text = []
    with tempfile.TemporaryDirectory() as d:
        lines = []; plan = []
        for n in range(count):
            rnd = random.Random(seed * 100000 + n); mem = image(rnd, model); pressed = [keys(rnd) for _ in range(pictures)]
            if model == 128:   # ROM 1 differs from ROM 0 past what the programs need; the other pages at random
                rom1 = bytearray(mem[:16384]); rom1[0x100:0x3C00] = rnd.randbytes(0x3B00)
                pages = {5: mem[0x4000:0x8000], 2: mem[0x8000:0xC000], 0: mem[0xC000:]}
                mem = mem[:16384] + bytes(rom1) + b''.join(pages.get(k) or rnd.randbytes(16384) for k in range(8))
            Path(d, f'{n}.img').write_bytes(mem); plan.append((mem, pressed))
            lines.append(f'S" {d}/{n}.img" {"IMAGE-128" if model == 128 else "IMAGE"} S" {d}/{n}.out" OUT-OPEN')
            lines += [' '.join(map(str, k)) + ' KEYS STEP' for k in pressed] + ['MEM OUT-CLOSE']
        Path(d, 'run.fs').write_text('\n'.join(lines) + '\n')
        r = subprocess.run([sigma, 'emu/zx/tests/replay.fs', '-e', f'INCLUDE {d}/run.fs', '-e', 'BYE'], capture_output=True, text=True)
        out = r.stdout.splitlines()
        for n, (mem, pressed) in enumerate(plan):
            if model == 128:
                m = Machine(mem[:16384], model=128, rom1=mem[16384:32768])
                for k in range(8): m.banks[k][:] = mem[32768 + 16384 * k:49152 + 16384 * k]
            else: m = Machine(mem[:16384]); m.mem[16384:] = mem[16384:]
            data = Path(d, f'{n}.out').read_bytes() if Path(d, f'{n}.out').exists() else b''
            wrong = ''; at = 0
            for f, k in enumerate(pressed):
                m.keys = k; m.reads = []
                try: picture, samples = m.frame()
                except ValueError as x: wrong = f'model: {x}'; break
                line = out.pop(0) if out else 'nothing'
                reads, _, state = line.partition('= '); got = [int(v) for v in state.split()]
                want = m.state() + [len(samples)]
                got_reads = [int(v) for v in reads.split()]
                if got_reads != m.reads:
                    k2 = next((i for i in range(min(len(got_reads), len(m.reads))) if got_reads[i] != m.reads[i]), min(len(got_reads), len(m.reads)))
                    wrong = f'picture {f}: IN read {k2} of {len(m.reads)}: {got_reads[k2:k2 + 6]} not {m.reads[k2:k2 + 6]}'
                elif got != want: wrong = f'picture {f}: state {got} not {want}'
                elif data[at:at + 76800] != picture:
                    k2 = next(i for i in range(76800) if data[at + i] != picture[i]); wrong = f'picture {f}: dot {k2 % 320},{k2 // 320} is {data[at + k2]} not {picture[k2]}'
                elif data[at + 76800:at + 76800 + 2 * len(samples)] != b''.join(struct.pack('<h', s) for s in samples): wrong = f'picture {f}: sound'
                if wrong: break
                at += 76800 + 2 * len(samples)
            ram = b''.join(m.banks) if model == 128 else bytes(m.mem[0x4000:])
            if not wrong and data[at:] != ram: wrong = 'RAM at the end'
            if wrong:
                bad += 1; text.append(f'seed {seed} program {n}: {wrong}')
                if r.stderr: text.append(r.stderr[-300:])
                break    # the lines of the later programs no longer fit
    return bad, text


def main():
    sigma = str(Path(sys.argv[1]).resolve()); programs = int(sys.argv[2]) if len(sys.argv) > 2 else 64
    seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1; pictures = int(sys.argv[4]) if len(sys.argv) > 4 else 6
    model = int(sys.argv[5]) if len(sys.argv) > 5 else 48
    per = 8; jobs = [(sigma, seed * 1000 + k, min(per, programs - k * per), pictures, model) for k in range((programs + per - 1) // per)]
    bad = 0
    with ThreadPoolExecutor(8) as pool:
        for b, text in pool.map(run, jobs):
            bad += b
            for t in text: print(t, flush=True)
    print(f'{model}K: {programs} programs of {pictures} pictures, {bad} different'); sys.exit(bad != 0)


if __name__ == '__main__': main()
