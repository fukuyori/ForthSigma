"""1751: speed with traces, 10 virtual seconds with buttons, two at a time, without a window."""
import glob, json, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
S = sys.argv[1]; G = [g['path'] for g in json.load(open('emu/arduboy/tools/core-set.json'))]+['.work/arduboy/1718/win/omega.arduboy']+glob.glob('.work/arduboy/1718/win/golf/*.hex')
def run(p):
    o = subprocess.run([S, '-e', f'INCLUDE emu/arduboy/arduboy.fs ALSO ARDUBOY CREATE SEQ 4 C, 8 C, 1 C, 2 C, 16 C, 32 C, 8 C, 4 C, 5 C, 24 C, : T S" {p}" AB@PLAY-LOAD AB-FAST-ON UTIME 80 0 DO I 2 MOD 0= IF I 2 / 10 MOD SEQ + C@ ELSE 0 THEN AB-BUTTONS! 2000000 AB-RUN-CYCLES DROP LOOP UTIME 2SWAP D- D>S ." us " . ; T BYE'], capture_output=True, text=True).stdout
    m = re.search(r'us (\d+)', o); return 1e9/int(m[1]) if m else o[-200:]
with ThreadPoolExecutor(2) as e: R = list(e.map(run, G))
for p, r in sorted(zip(G, R), key=lambda x: str(x[1])): print(p.split('/')[-1], r if isinstance(r, str) else f'{r:.0f}%')
