#!/usr/bin/env python3
"""Check the instructions of zx_model.py against the public data of SingleStepTests/z80 (MIT License, ebe1875; not
part of this repository): registers, memory, and the address on the bus in every T-state.
From the repository root: python3 emu/zx/tests/test_model.py FOLDER   (FOLDER holds the files of v1)"""
import json, sys
from pathlib import Path
from zx_model import Machine

MAIN = ([0x00, 0x36, 0x3A, 0x32, 0xD3, 0xDB, 0x18, 0x10, 0xC3, 0xCD, 0xC9, 0xE3, 0xF3, 0xFB, 0x76]
        + [r << 3 | 6 for r in range(8) if r != 6] + [0x01, 0x11, 0x21, 0x31] + [0x03, 0x13, 0x23, 0x0B, 0x1B, 0x2B]
        + [r << 3 | k for r in range(8) for k in (4, 5)] + [x for x in range(0x40, 0xC0) if x != 0x76]
        + [0xC6 | k << 3 for k in range(8)] + [0x20, 0x28, 0x30, 0x38] + [0xC5, 0xD5, 0xE5, 0xF5, 0xC1, 0xD1, 0xE1, 0xF1])
NAMES = [f'{x:02x}' for x in MAIN] + [f'cb {x:02x}' for x in range(0x40, 0x80)] + ['dd 21', 'dd 7e'] + [f'ed {x:02x}' for x in (0x78, 0x79, 0x47, 0x56, 0x5E, 0xA0, 0xB0)]
REGS = ['pc', 'sp', 'a', 'f', 'b', 'c', 'd', 'e', 'h', 'l', 'i', 'r', 'wz', 'ix', 'iff1', 'iff2', 'im']


def check(case):
    m = Machine(bytes(16384)); s = case['initial']
    for k in REGS: setattr(m, k, s[k])
    m.mem = bytearray(65536)
    for a, v in s['ram']: m.mem[a] = v
    m.trace = []; m.port_value = case['ports'][0][1] if case.get('ports') else 0
    m.step()
    e = case['final']; wrong = [f'{k} {getattr(m, k)} not {e[k]}' for k in REGS if getattr(m, k) != e[k]]
    wrong += [f'memory {a:04X}' for a, v in e['ram'] if m.mem[a] != v]
    want = [c[0] for c in case['cycles']]
    if m.trace != want: wrong.append(f'bus {m.trace} not {want}')
    if m.t != len(want): wrong.append(f'T-states {m.t} not {len(want)}')
    return wrong


def main():
    folder = Path(sys.argv[1]); total = bad = 0
    for name in NAMES:
        cases = json.loads((folder / f'{name}.json').read_text()); n = 0; first = ''
        for c in cases:
            w = check(c)
            if w: n += 1; first = first or f"{c['name']}: {'; '.join(w[:3])}"
        total += len(cases); bad += n
        if n: print(f'{name}: {n} of {len(cases)} different. {first[:300]}')
    print(f'{len(NAMES)} instructions, {total} cases, {bad} different'); sys.exit(bad != 0)


if __name__ == '__main__': main()
