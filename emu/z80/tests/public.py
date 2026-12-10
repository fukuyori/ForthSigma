#!/usr/bin/env python3
"""Run the data of https://github.com/SingleStepTests/z80 (MIT License, ebe1875; not part of this repository) on emu/z80.
From the repository root: python3 emu/z80/tests/public.py SIGMA FOLDER [NAME ...]   (FOLDER holds the files of v1)
Compares all registers (with WZ, Q, the state after EI and after LD A,I or LD A,R), memory, and the bus in every
T-state: address, data and the kind of access, also in the cycles without memory."""
import json, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

KEYS = ['pc', 'sp', 'a', 'f', 'bc', 'de', 'hl', 'ix', 'iy', 'af_', 'bc_', 'de_', 'hl_', 'i', 'r', 'im', 'iff1', 'iff2', 'wz', 'ei', 'p', 'q']


def value(s, k):
    return s[k[0]] << 8 | s[k[1]] if k in ('bc', 'de', 'hl') else s[k]


def render(events, cycles):
    """The bus in every T-state from the accesses that the Forth side printed, in the form of the data."""
    starts = sorted([(t, 'c', a, None) for t, a in events['c']] + [(t, k, p, v) for k, p, v, t in events['io']])
    reads = {t: (a, v, ir) for a, v, t, ir in events['r']}; writes = {t: (a, v) for a, v, t in events['w']}
    out = []
    for n, (t, kind, a, v) in enumerate(starts):
        length = (starts[n + 1][0] if n + 1 < len(starts) else cycles) - t
        if kind == 'i': out += [[a, None, '----'], [a, None, '----'], [a, None, 'r--i'], [a, v, '----']]; continue
        if kind == 'o': out += [[a, None, '----'], [a, None, '----'], [a, v, '-w-i'], [a, None, '----']]; continue
        if t + 1 in reads and reads[t + 1][0] == a:
            b = reads[t + 1][1]
            if length == 4:
                out += [[a, None, '----'], [a, None, 'r-m-'], [reads[t + 1][2], b, '----'], [reads[t + 1][2], None, '----']]
            else: out += [[a, None, '----'], [a, None, 'r-m-'], [a, b, '----']]
        elif t + 1 in writes and writes[t + 1][0] == a: out += [[a, None, '----'], [a, writes[t + 1][1], '-wm-'], [a, None, '----']]
        else: out += [[a, None, '----']] * length
    return out


def run(job):
    sigma, path = job; cases = json.loads(path.read_text()); lines = []
    for c in cases:
        i = c['initial']; ram = i['ram']; port = c.get('ports', [[0, 0, 'r']])[0][1]
        lines.append(' '.join(f'{v} {a}' for a, v in ram) + f' {len(ram)} M')
        lines.append(' '.join(str(value(i, k)) for k in KEYS[:9]) + ' REGS')
        lines.append(' '.join(str(value(i, k)) for k in KEYS[9:]) + f' {port} MORE GO')
        lines.append(' '.join(str(a) for a, _ in reversed(c['final']['ram'])) + f" {len(c['final']['ram'])} M?")
    with tempfile.TemporaryDirectory() as d:
        f = Path(d, 'cases.fs'); f.write_text('\n'.join(lines) + '\n')
        r = subprocess.run([sigma, 'emu/z80/tests/steps.fs', '-e', f'INCLUDE {f}', '-e', 'BYE'], capture_output=True, text=True)
    got = r.stdout.splitlines(); bad = 0; first = ''
    for c, line in zip(cases, got):
        bus, _, state = line.partition(' = '); w = bus.split(); ev = {'c': [], 'r': [], 'w': [], 'io': []}; n = 0
        while n < len(w):
            k = w[n]; x, y = int(w[n + 1]), int(w[n + 2])
            if k == 'c': ev['c'].append((x, y)); n += 3
            elif k == 'r': ev[k].append((x, y, int(w[n + 3]), int(w[n + 4]))); n += 5
            elif k == 'w': ev[k].append((x, y, int(w[n + 3]))); n += 4
            else: ev['io'].append((k, x, y, int(w[n + 3]))); n += 4
        s = state.split(); e = c['final']
        want = [str(value(e, k)) for k in KEYS] + [str(len(c['cycles']))] + [str(v) for _, v in e['ram']] + ['0']
        problems = [f'{k} {g} not {x}' for k, g, x in zip(KEYS + ['cycles'], s, want) if g != x]
        if s[len(KEYS) + 1:] != want[len(KEYS) + 1:]: problems.append('memory')
        if not problems:
            bus_got = render(ev, len(c['cycles']))
            if bus_got != c['cycles']:
                k = next((k for k, (g, x) in enumerate(zip(bus_got, c['cycles'])) if g != x), min(len(bus_got), len(c['cycles'])))
                problems.append(f'bus at T {k}: {bus_got[k:k + 3]} not {c["cycles"][k:k + 3]}')
        if problems: bad += 1; first = first or f"{c['name']}: " + '; '.join(problems[:4])
    if len(got) != len(cases): bad += len(cases) - len(got); first = first or (r.stdout[-300:] + r.stderr[-300:])
    return path.stem, len(cases), bad, first


def main():
    sigma, folder = str(Path(sys.argv[1]).resolve()), Path(sys.argv[2])
    files = [folder / f'{n}.json' for n in sys.argv[3:]] or sorted(folder.glob('*.json'))
    total = wrong = 0; bad_files = 0
    with ThreadPoolExecutor(8) as pool:
        for name, n, bad, text in pool.map(run, [(sigma, f) for f in files]):
            total += n; wrong += bad
            if bad: bad_files += 1; print(f'{name}: {bad} of {n} different. {text[:400]}', flush=True)
    print(f'{len(files)} files, {total} cases, {wrong} different in {bad_files} files')
    sys.exit(wrong != 0)


if __name__ == '__main__': main()
