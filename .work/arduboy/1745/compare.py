"""1749: games with buttons, interpreter against traces: ten points in 10 virtual seconds. Usage: compare.py SIGMA [JOBS]"""
import json, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
S = sys.argv[1]; G = [g['path'] for g in json.load(open('emu/arduboy/tools/core-set.json'))]
def run(a):
    p, on = a; o = subprocess.run([S, '-e', f'INCLUDE emu/arduboy/arduboy.fs ALSO ARDUBOY REQUIRE-EXTENSION ALSO EXTENSION INCLUDE .work/arduboy/1694/press.fs : T UTIME {"AB-FAST-ON" if on else ""} S" {p}" PRESS10 UTIME 2SWAP D- D>S CR ." us " . ; T ." traces " AB@FAST-COUNT ? ." flushes " AB@FAST-FLUSHES ? BYE'], capture_output=True, text=True).stdout
    return re.findall(r'^at .*', o, re.M), int((re.findall(r'us (\d+)', o) or [0])[0]), ' '.join(re.findall(r'traces.*', o)), o[-200:]
with ThreadPoolExecutor(int(sys.argv[2]) if len(sys.argv) > 2 else 6) as e: R = list(e.map(run, [(p, on) for p in G for on in (0, 1)]))
bad = 0
for i, p in enumerate(G):
    a, b = R[2*i], R[2*i+1]; ok = len(a[0]) == 10 and a[0] == b[0]; bad += not ok
    print('same' if ok else 'DIFFERENT', p.split('/')[-1], f'{1e9/max(a[1],1):.0f}% -> {1e9/max(b[1],1):.0f}% (x{a[1]/max(b[1],1):.2f})', b[2], '' if ok else (len(a[0]), len(b[0]), b[3]))
print('different', bad)
