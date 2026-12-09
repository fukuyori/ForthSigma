#!/usr/bin/env python3
"""Run the NES 6502 data of https://github.com/SingleStepTests/65x02 (MIT License, not part of this repository).
From the repository root: python3 emu/6502/tests/public.py SIGMA FOLDER   (FOLDER holds 00.json ... of nes6502/v1)
Compares registers, flags (not bit 4, B, which the CPU does not hold; some files of unofficial opcodes have it set), cycles, memory, and every bus access above page 1 with its cycle and order.
Pages 0 and 1 are always plain RAM in bus.fs, where nothing can see an access in between: there only the final bytes count."""
import json, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from compare import OPS


def discarded(op):
    """Cycles where the CPU reads an instruction byte and does not use it: the limit stated in cpu.fs."""
    name, mode = OPS[op]
    return {'RTS': {1, 5}, 'BRK': {1}}.get(name) or ({1} if mode in '-A' else {2, 3} if mode == 'r' else set())


def run(job):
    sigma, folder, op = job; cases = json.loads((folder / f'{op:02x}.json').read_text()); lines = []
    for c in cases:
        i = c['initial']; pairs = [f'{v} {a}' for a, v in i['ram']]
        lines += [' '.join(pairs[k:k + 8]) for k in range(0, len(pairs), 8)]
        lines.append(' '.join(map(str, (len(pairs), *(i[k] for k in ('pc', 'a', 'x', 'y', 's', 'p'))))) + ' CASE-RUN')
        lines.append(' '.join(str(a) for a, _ in reversed(c['final']['ram'])) + f" {len(c['final']['ram'])} CASE-RAM")
    with tempfile.TemporaryDirectory() as d:
        f = Path(d, 'cases.fs'); f.write_text('\n'.join(lines) + '\n')
        r = subprocess.run([sigma, 'emu/6502/tests/steps.fs', '-e', 'IO-MODE', '-e', f'INCLUDE {f}', '-e', 'BYE'], capture_output=True, text=True)
    got = r.stdout.splitlines(); bad = skipped = 0; first = ''
    for c, line in zip(cases, got):
        w = line.split(); log = []
        while w and w[0] in 'rw': log.append((int(w[3]), w[0], int(w[1]), int(w[2]))); w = w[4:]
        e = c['final']; state = [e[k] for k in ('pc', 'a', 'x', 'y', 's')] + [e['p'] & ~16] + [len(c['cycles'])] + [v for _, v in e['ram']] + [0]
        bus = {(n, k[0], a, v) for n, (a, v, k) in enumerate(c['cycles']) if a >= 512}; missing = bus - set(log); times = [n for n, *_ in log]
        if [str(v) for v in state] != w or set(log) - bus or times != sorted(set(times)) or any(n not in discarded(op) or k != 'r' for n, k, _, _ in missing):
            bad += 1; first = first or f"{c['name']}: expected {state} {sorted(bus)}, got {line}"
        skipped += len(missing)
    return op, len(cases), len(got), bad, skipped, r.returncode, first or r.stderr[-300:]


def main():
    sigma, folder = str(Path(sys.argv[1]).resolve()), Path(sys.argv[2]); total = wrong = skipped = 0
    with ThreadPoolExecutor(6) as pool:
        for op, n, got, bad, skip, code, text in pool.map(run, [(sigma, folder, op) for op in sorted(OPS)]):
            total += n; wrong += bad; skipped += skip
            if bad or got != n or code: wrong += not bad; print(f'{op:02x} {OPS[op]}: {n} cases, {got} results, {bad} different, exit {code}\n  {text[:600]}')
    print(f'{len(OPS)} opcodes, {total} cases, {wrong} different; {skipped} discarded instruction reads are not reproduced')
    sys.exit(wrong != 0)


if __name__ == '__main__': main()
