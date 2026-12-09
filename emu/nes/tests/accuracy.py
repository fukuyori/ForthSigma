#!/usr/bin/env python3
"""Run AccuracyCoin (https://github.com/100thCoin/AccuracyCoin, MIT License; not in this repository) in emu/nes/nes.fs.
From the repository root: python3 emu/nes/tests/accuracy.py SIGMA FOLDER [page ...]; FOLDER holds AccuracyCoin.nes and AccuracyCoin.asm.
Each test starts from power-on, is chosen in the menu with the controller, and its result is read from RAM.
"""
import re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from os import cpu_count
from pathlib import Path

FORTH = r'''
: HOLD-FOR ( buttons n -- ) SWAP BUTTONS ! 0 DO RUN-PICTURE LOOP ;
: PRESS ( buttons -- ) 4 HOLD-FOR 0 8 HOLD-FOR ;
: CHOOSE ( page line -- ) 0 180 HOLD-FOR SWAP 0 ?DO 128 PRESS LOOP 0 20 HOLD-FOR 0 ?DO 32 PRESS LOOP ;
: RESULT ( address -- ) RAM + { at -- } 1 PRESS 1500 0 DO at C@ 3 AND 1 3 WITHIN IF LEAVE THEN 0 1 HOLD-FOR LOOP at C@ ." result " . ;
: ONE ( address page line -- ) CHOOSE RESULT ;
'''


def main():
    sigma, folder = str(Path(sys.argv[1]).resolve()), Path(sys.argv[2]).resolve(); pages = set(map(int, sys.argv[3:]))
    asm = (folder / 'AccuracyCoin.asm').read_text(errors='replace')
    address = {n: int(a, 16) for n, a in re.findall(r'^(result_\w+)\s*=\s*\$([0-9A-Fa-f]+)', asm, re.M)}
    suites = re.findall(r'Suite_\w+', asm[asm.index('\nTableTable:'):asm.index('\nEndTableTable:')]); tests = []
    for p, suite in enumerate(suites):
        body = asm[asm.index(f'\n{suite}:'):]; body = body[:body.index('.byte $FF')] if '.byte $FF' in body else body
        rows = re.findall(r'^\s+(?:table\s+"([^"]+)",\s*\$FF,\s*(\w+)|tblf[12]\s+"([^"]+)",[^\n]*?(result_\w+))', body, re.M)
        for k, (name, result) in enumerate((a or c, b or d) for a, b, c, d in rows):
            if result != 'result_DrawTest' and (not pages or p + 1 in pages): tests.append((p, k, name, address[result]))

    def run(t):
        p, k, name, at = t
        r = subprocess.run([sigma, 'emu/nes/nes.fs', '-e', 'ALSO NES-PPU ALSO M6502 ALSO NES DEFINITIONS DECIMAL', *sum((['-e', l] for l in FORTH.strip().splitlines()), []),
                            '-e', f'S" {folder}/AccuracyCoin.nes" LOAD-NES', '-e', f": TRY {at} {p} {k + 1} ['] ONE CATCH ?DUP IF .\" stopped \" . PC@ RAM + C@ .\" opcode \" . THEN ;", '-e', 'TRY BYE'], capture_output=True, text=True)
        m = re.search(r'result (\d+)', r.stdout)
        if not m: return r.stdout.strip()[-200:] or r.stderr.strip()[-200:]
        v = int(m[1]); return 'pass' + (f' (variant {v >> 2})' if v >> 2 else '') if v & 3 == 1 else f'FAIL {v >> 2:X}' if v & 3 == 2 else 'no result'
    with ThreadPoolExecutor(cpu_count()) as pool: results = list(pool.map(run, tests))
    for (p, k, name, at), text in zip(tests, results): print(f'page {p + 1:2} {name:28} {text}')
    count = lambda word: sum(word in x for x in results)
    print(f'{len(tests)} tests: {count("pass")} pass, {count("FAIL")} fail, {count("-4500")} stop at an unofficial opcode, {count("no result")} without a result')


if __name__ == '__main__': main()
