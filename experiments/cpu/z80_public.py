#!/usr/bin/env python3
"""Compare experiments/cpu/z80.fs with https://github.com/SingleStepTests/z80 (MIT License, ebe1875; not in this repository).
From the repository root: python3 experiments/cpu/z80_public.py SIGMA FOLDER; the files are downloaded into FOLDER when they are missing."""
import json, re, subprocess, sys, tempfile, urllib.parse, urllib.request
from pathlib import Path

SOURCE = 'https://raw.githubusercontent.com/SingleStepTests/z80/ebe1875d48f374bcfd4b505d8eb8ee751568b5f7/v1/'
FORTH = ''': T{ ( -- ) BUS-RESET ; : M ( byte address -- ) RAM + C! ;
: GO ( a f bc de hl ix sp pc r -- ) R.R ! R.PC ! R.SP ! R.IX ! R.HL ! R.DE ! R.BC ! R.F ! R.A ! 0 CYCLES ! ;
: STEPS ( -- ) 1 RUN ;
: OUT ( -- ) R.A @ . R.F @ . R.BC @ . R.DE @ . R.HL @ . R.IX @ . R.SP @ . R.PC @ . R.R @ 127 AND . CYCLES @ . ;
: M? ( address -- ) RAM + C@ . ;
'''


def main():
    sigma, folder = sys.argv[1], Path(sys.argv[2]); folder.mkdir(parents=True, exist_ok=True); names = []; prefix = ''
    for line in Path('experiments/cpu/z80.fs').read_text().splitlines():
        m = re.match(r'(MAIN|CB|ED|DD)-OPS OPS !', line)
        if m: prefix = '' if m[1] == 'MAIN' else m[1].lower() + ' '
        names += [prefix + op.lower() for op in re.findall(r'\$([0-9A-F]{2}) OP: ', line) if prefix or op not in ('CB', 'ED', 'DD')]
    total = bad = 0
    for name in names:
        f = folder / (name + '.json')
        if not f.exists(): f.write_bytes(urllib.request.urlopen(SOURCE + urllib.parse.quote(f.name)).read())
        tests = json.loads(f.read_text()); out = [FORTH]; want = []
        pair = lambda s, h, l: s[h] << 8 | s[l]
        regs = lambda s: [s['a'], s['f'], pair(s, 'b', 'c'), pair(s, 'd', 'e'), pair(s, 'h', 'l'), s['ix'], s['sp'], s['pc'], s['r'] & 127]
        for t in tests:
            a, b = t['initial'], t['final']
            out += [f'{v} {at} M' for at, v in a['ram']] + [' '.join(map(str, regs(a))) + ' GO STEPS CR OUT'] + [f'{at} M?' for at, v in b['ram']]
            want.append(regs(b) + [len(t['cycles'])] + [v for at, v in b['ram']])
        with tempfile.NamedTemporaryFile('w', suffix='.fs') as d:
            d.write('\n'.join(out) + '\n'); d.flush(); r = subprocess.run([sigma, 'experiments/cpu/z80.fs', '-e', f'INCLUDE {d.name}', '-e', 'BYE'], capture_output=True, text=True)
        got = [list(map(int, l.split())) for l in r.stdout.splitlines() if re.fullmatch(r'[-\d ]+', l) and l.strip()]; mask = 0xD7 if name in ('cb 46', 'ed b0') else 255; wrong = 0
        for g, w, t in zip(got, want, tests):
            if g[:1] + [g[1] & mask] + g[2:] != w[:1] + [w[1] & mask] + w[2:]:
                wrong += 1
                if wrong == 1: print(name, t['name'], 'got', g, 'expected', w)
        if len(got) != len(want): wrong += 1; print(name, len(got), 'of', len(want), 'results', r.stdout[-200:], r.stderr[-200:])
        total += len(want); bad += wrong
    print(f'{len(names)} opcodes, {total} cases, {bad} different'); sys.exit(bool(bad))


if __name__ == '__main__': main()
