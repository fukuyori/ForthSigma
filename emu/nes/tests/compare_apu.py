#!/usr/bin/env python3
"""Compare emu/nes/apu.fs with apu_model.py: random accesses at random cycles; every sample, status byte, DMC fetch and interrupt.
From the repository root: python3 emu/nes/tests/compare_apu.py SIGMA [runs] [seed]"""
import random, subprocess, sys, tempfile
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from apu_model import APU
NEVER = 1 << 62


def script(rnd):
    """(cycle, 'w', byte, register), (cycle, 'r') and (cycle, 'e')"""
    out = []; c = 8; focus = rnd.choice((None, None, 'frame', 'dmc', 'high', 'edge', 'clock'))
    for part in range(rnd.choice((3, 12))):
        end = c + rnd.choice((300, 9000, 29781, 37000))
        while c < end:
            r = rnd.random(); b = rnd.randrange(256)
            if focus == 'edge':                                     # reads around the frame interrupt; the DMC stopped just after its start
                if r < .5: out.append((c, 'w', rnd.choice((0, 0x40)), 23)); c += 29826 + rnd.randrange(8); out += [(c, 'r'), (c + (k := rnd.randrange(1, 4)), 'r'), (c + k + rnd.randrange(1, 4), 'r')]; c += 8; continue
                out += [(c, 'w', 0, 21), (c + 4000, 'w', 1, 19), (c + 4004, 'w', 16, 21), (c + 4004 + rnd.randrange(1, 7), 'w', 0, 21), (c + 4020, 'r')]; c += 4030; continue
            if focus == 'clock':                                    # a halt flag or a length written in or next to a cycle that clocks lengths
                m = rnd.choice((0, 0x80)); start = c + (2 if c % 2 else 3); out.append((c, 'w', m | 0x40, 23))
                out += [(c + 1, 'w', 0x0F, 21), (c + 2, 'w', rnd.choice((0x18, 0x08, 0xF8)), rnd.choice((3, 7, 11, 15)))]
                at = start + rnd.choice((0, 14913, 29829, 37281, 37282)) + rnd.randrange(-1, 2)
                if at > c + 2:
                    reg = rnd.choice((0, 4, 8, 12, 3, 7, 11, 15)); out.append((at, 'w', rnd.choice((0x10, 0x30, 0x80, 0x00, 0x18, 0x08)), reg))
                c = max(c + 3, at + 1); c += rnd.randrange(3); out += [(c, 'r'), (c + 1, 'e')]; c += 2; continue
            if focus == 'frame' and r < .5: out.append((c, 'w', rnd.choice((0, 0, 0x40, 0x80, 0xC0)), 23)); c += rnd.choice((1, 2, 7, 29828 + rnd.randrange(12), 14909 + rnd.randrange(12)))
            elif focus == 'dmc' and r < .5:
                reg = rnd.choice((16, 16, 17, 18, 19, 21, 21, 21)); b = {16: rnd.choice((0x8F, 0x0F, 0x4F, 0x8E, b)), 19: rnd.choice((0, 0, 1, b)), 21: rnd.choice((0x10, 0x10, 0, b))}.get(reg, b); out.append((c, 'w', b, reg))
            elif r < .12: out.append((c, 'r'))
            elif r < .24: out.append((c, 'w', rnd.choice((15, 31, 31, b)), 21))
            elif r < .30: out.append((c, 'w', b, 23))
            else:
                reg = rnd.choice((0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 14, 15, 16, 17, 18, 19)); b = rnd.choice((b, b, 0, 255, b & 15 | 0x10))
                if focus == 'high' and reg in (3, 7, 11): b &= 0xF8
                out.append((c, 'w', b, reg))
            c += rnd.choice((1, 2, 3, 4, 4, 6, rnd.randrange(60), rnd.randrange(2000), rnd.randrange(9000)))
        out.append((c, 'e')); c += 1
    return out


def model(ops):
    memory = lambda a: (a * 37 ^ a >> 8) & 255; s = APU(memory); lines = []; seen = 0
    for op in ops:
        s.run(op[0])
        if op[1] == 'w': s.write(op[3], op[2])
        elif op[1] == 'r': lines.append(f'r {s.status()}')
        else:
            got = s.samples(); lines.append(' '.join(map(str, ['s', len(got)] + [v for pair in got for v in pair])))
            wait = sum(3 + f % 2 for f in s.fetches[seen:]); seen = len(s.fetches)
            lines.append(('x', wait, s.line()))
    return lines, len(s.fetches), sum(b for t, b in s.irq_log)


def one(job):
    sigma, seed = job; rnd = random.Random(seed); ops = script(rnd)
    with tempfile.TemporaryDirectory() as d:
        Path(d, 'run.fs').write_text(''.join(f'{o[2]} {o[3]} {o[0]} W\n' if o[1] == 'w' else f'{o[0]} {o[1].upper()}\n' for o in ops))
        r = subprocess.run([sigma, 'emu/nes/tests/apu_replay.fs', '-e', f'INCLUDE {d}/run.fs', '-e', 'BYE'], capture_output=True, text=True)
    got = [l.strip() for l in r.stdout.splitlines() if l.strip()]; want, fetches, irqs = model(ops); asked = [o for o in ops if o[1] != 'w']; asked = [x for o in asked for x in ([o] if o[1] == 'r' else [o, o])]
    for i, w in enumerate(want):
        g = got[i] if i < len(got) else 'nothing: ' + (r.stdout + r.stderr)[-200:]
        if w[0] == 'x': f = g.split(); ok = len(f) == 4 and f[0] == 'x' and int(f[1]) == w[1] and (int(f[2]) != NEVER) == w[2]
        elif w[0] == 's' and w != g:
            a, b = w.split(), g.split(); k = next((j for j in range(min(len(a), len(b))) if a[j] != b[j]), -1); return f'seed {seed}: samples up to cycle {asked[i][0]}: number {(k - 2) // 2} of group {k % 2} is {b[k]}, expected {a[k]}; {len(b)} and {len(a)} numbers', 0, 0, 0
        else: ok = w == g
        if not ok: return f'seed {seed}: at cycle {asked[i][0]} {g[:200]}, expected {w}', 0, 0, 0
    return '', sum(int(w.split()[1]) for w in want if w[0] == 's'), fetches, irqs


if __name__ == '__main__':
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 100; seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    with ProcessPoolExecutor() as pool: results = list(pool.map(one, [(sys.argv[1], seed * 100000 + i) for i in range(n)]))
    bad = [r[0] for r in results if r[0]]; print('\n'.join(bad[:8]))
    print(f'{n} runs, {sum(r[1] for r in results)} samples, {sum(r[2] for r in results)} DMC bytes, {sum(r[3] for r in results)} interrupts, {len(bad)} different'); sys.exit(bool(bad))
