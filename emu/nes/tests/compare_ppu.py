#!/usr/bin/env python3
"""Compare emu/nes/ppu.fs with ppu_model.py: random pictures, and register accesses at random dots.
From the repository root: python3 emu/nes/tests/compare_ppu.py SIGMA [cases] [seed]"""
import random, subprocess, sys, tempfile
from pathlib import Path
from ppu_model import PPU
from test_model import scene

FRAME = 341 * 262


def accesses(rnd, s, start, end):
    """(time, register, byte or None for a read). Three kinds of cases: quiet, changes by line, and wild."""
    out = []; kind = rnd.choice(('quiet', 'lines', 'wild', 'wild', 'toggle', 'poll', 'poll', 'offset'))
    on = lambda: rnd.choice((0x1E, 0x1E, 0x18, 0x1A, 0x1C, 0x0A, 0x14, 0x1F, 0x00))
    def one(t):
        r = rnd.random()
        if r < .25: out.extend([(t, 5, rnd.randrange(256)), (t + 12, 5, rnd.randrange(256))])
        elif r < .40: out.extend([(t, 6, rnd.randrange(256)), (t + 12, 6, rnd.randrange(256))])
        elif r < .52: out.append((t, 0, rnd.randrange(256) & 0xBF))
        elif r < .64: out.append((t, 1, on()))
        elif r < .72: out.append((t, 2, None))
        elif r < .77: out.append((t, 7, None))
        elif r < .80: out.append((t, rnd.choice((4, 4, 0)), None))
        elif r < .85: out.append((t, 7, rnd.randrange(256)))
        elif r < .88: out.append((t, rnd.choice((3, 4, 4)), rnd.choice((0, rnd.randrange(256)))))
        elif r < .94: out.extend([(t, 2, None), (t + 3, 6, 0x3F), (t + 6, 6, rnd.randrange(32)), (t + 9, 7, rnd.randrange(64))])
        else: out.extend([(t, 5, rnd.randrange(256))])
    if kind == 'lines':
        for line in range(start // 341, end // 341):
            if rnd.random() < .3: one(line * 341 + rnd.randrange(250, 330))
    elif kind == 'wild':
        for _ in range(rnd.choice((20, 200, 1500))): one(rnd.randrange(start, end))
    elif kind == 'poll':          # waits for sprite 0 with a status read every few cycles, then changes something
        t = start
        while t < end: t += 3 * rnd.choice((7, 9, 9, 10, 12, 400 if rnd.random() < .02 else 9)); out.append((t, 2, None))
        for _ in range(rnd.choice((0, 3, 60))): one(rnd.randrange(start, end))
    elif kind == 'toggle':        # the picture off and on inside tiles
        for _ in range(300): t = rnd.randrange(start, end); out.extend([(t, 1, 0), (t + rnd.randrange(1, 40), 1, on() | 8)])
        for _ in range(60): one(rnd.randrange(start, end))
    elif kind == 'offset':        # the sprite search starts between sprites and finds many; OAMADDR is 0 again before it ends
        top = rnd.randrange(200); s['oam'] = bytes(rnd.choice((240, 250)) if i % 4 == 0 else top + rnd.randrange(8) & (0xE3 if i % 4 == 2 else 255) for i in range(256))
        for line in range(start // 341, end // 341):
            t = line * 341
            if rnd.random() < .5: out += [(t + rnd.randrange(30, 66), 3, rnd.choice((1, 2, 3, rnd.randrange(256)))), (t + rnd.randrange(66, 120), 3, 0), (t + rnd.randrange(120, 340), 2, None)]
    edges = (0, 1, 2, 8, 9, 255, 256, 257, 258, 279, 280, 281, 303, 304, 305, 306, 320, 321, 322, 328, 329, 336, 337, 339, 340)
    if kind != 'quiet':           # where something starts or ends
        for _ in range(30): one(FRAME * rnd.randrange(1, 4) + 341 * rnd.choice((-1, -1, 0, rnd.randrange(240))) + rnd.choice(edges))
        out[:] = [a for a in out if start <= a[0] < end]
    if rnd.random() < .6:         # status reads around the start of vblank
        for _ in range(10): out.append((241 * 341 + FRAME * rnd.randrange(1, 3) + rnd.randrange(-3, 6), 2, None))
    else:                         # no read clears the flag, and the NMI is switched on just when it goes
        t = 261 * 341 + FRAME * 2; out = [a for a in out if not t - 7000 < a[0] < t + 30] + [(t - 30, 0, 0), (t + rnd.randrange(-2, 4), 0, 128)]
    return kind, sorted(out, key=lambda a: a[0])


def case(job):
    sigma, seed = job; rnd = random.Random(seed); s = scene(rnd); ram = rnd.random() < .3
    p = PPU(s['chr'], s['mirror'], ram); p.vram[:] = s['vram']; p.oam[:] = s['oam']; start = 245 * 341; end = start + 2 * FRAME + 250 * 341
    setup = [(start, 2, None), (start, 6, 0x3F), (start, 6, 0)] + [(start, 7, b) for b in s['palette']]
    setup += [(start, 0, s['ctrl'] | rnd.choice((0, 128))), (start, 5, s['sx']), (start, 5, s['sy']), (start, 1, s['mask'])]
    kind, list_ = accesses(rnd, s, start + 1, end); p.oam[:] = s['oam']; lines, reads = [], []
    for t, reg, b in setup + list_:
        p.run(t)
        if b is None: reads.append(p.cpu_read(reg)); lines.append(f'{t} {reg} R')
        else: p.cpu_write(reg, b); lines.append(f'{t} {reg} {b} W')
    stop = end + 2000; p.run(stop)
    state = [p.v, p.t, p.x, p.w, p.status, p.line, p.dot, p.time, p.last_nmi, p.oamaddr, p.found, sum((i + 1) * b for i, b in enumerate(p.oam)), 0]
    with tempfile.TemporaryDirectory() as d:
        Path(d, 'chr').write_bytes(s['chr']); Path(d, 'vram').write_bytes(s['vram']); Path(d, 'oam').write_bytes(s['oam']); Path(d, 'cases.fs').write_text('\n'.join(lines) + '\n')
        e = [f'CHR 8192 S" {d}/chr" LOAD-BYTES VRAM 2048 S" {d}/vram" LOAD-BYTES', f'OAM 256 S" {d}/oam" LOAD-BYTES', f"{' '.join(map(str, s['mirror']))} MIRROR! {int(ram)} CHR-RAM? !",
             f'PATTERNS-UPDATE VRAM-UPDATE S" {d}/out" OUT-OPEN', f'INCLUDE {d}/cases.fs', f'{stop} SHOW-STATE OUT-CLOSE BYE']
        r = subprocess.run([sigma, 'emu/nes/tests/ppu_replay.fs'] + [x for l in e for x in ('-e', l)], capture_output=True, text=True)
        out = Path(d, 'out').read_bytes() if Path(d, 'out').exists() else b''
    text = r.stdout.split('\n'); want = [b''.join(f) for f in p.frames]; errors = []
    got = [out[i:i + 61440] for i in range(0, len(out), 61440)]
    if r.returncode: errors.append(f'exit {r.returncode} {r.stdout[-200:]} {r.stderr[-200:]}')
    if len(got) != len(want): errors.append(f'{len(got)} pictures, expected {len(want)}')
    for n, (a, b) in enumerate(zip(want, got)):
        bad = [i for i in range(61440) if a[i] != b[i]] if a != b else []
        if bad: errors.append(f'picture {n}: {len(bad)} dots differ, first line {bad[0] >> 8} x {bad[0] & 255}')
    numbers = ' '.join(text).split()
    if numbers[:-13] != [str(v) for v in reads]:
        k = next((i for i, (a, b) in enumerate(zip(numbers, map(str, reads))) if a != b), -1); errors.append(f'read {k} of {len(reads)} differs')
    if numbers[-13:] != [str(v) for v in state]: errors.append(f'state {numbers[-13:]}, expected {state}')
    return seed, kind, len(lines), errors


def main():
    from concurrent.futures import ProcessPoolExecutor
    sigma = str(Path(sys.argv[1]).resolve()); n = int(sys.argv[2]) if len(sys.argv) > 2 else 40; seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    bad = total = 0; kinds = {}
    with ProcessPoolExecutor(8) as pool:
        for s, kind, count, errors in pool.map(case, [(sigma, seed * 100000 + i) for i in range(n)]):
            total += count; kinds[kind] = kinds.get(kind, 0) + 1
            if errors:
                bad += 1
                if bad <= 8: print(f'case {s} ({kind}, {count} accesses):', '; '.join(errors)[:400])
    print(f'{n} cases {kinds}, {total} accesses, {bad} different'); sys.exit(bad != 0)


if __name__ == '__main__': main()
