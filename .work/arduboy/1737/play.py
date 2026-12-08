"""1737: ArduboyCollection without the core set, 10 virtual seconds with and without the same buttons.
Usage: play.py SIGMA OUT.jsonl [JOBS]"""
import json, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
sigma, out, jobs = sys.argv[1], Path(sys.argv[2]), int(sys.argv[3]) if len(sys.argv) > 3 else 10
ROOT = Path('/home/fuk/source/zig/ForthSigma')
core = {str(ROOT/g['path']) for g in json.load(open(ROOT/'emu/arduboy/tools/core-set.json'))}
games = [(str(h.relative_to(ROOT/'emu/roms/ArduboyCollection')), str(h), 'survey') for h in sorted((ROOT/'emu/roms/ArduboyCollection').rglob('*.hex')) if str(h) not in core]
PROG = '''INCLUDE emu/arduboy/arduboy.fs DECIMAL REQUIRE-EXTENSION ALSO ARDUBOY ALSO EXTENSION
VARIABLE PRESS CREATE SEQ 4 C, 8 C, 1 C, 2 C, 16 C, 32 C, 8 C, 4 C, 5 C, 24 C,
: BITS! ( i -- ) DUP 2 MOD 0= PRESS @ AND IF 2 / 10 MOD SEQ + C@ ELSE DROP 0 THEN AB-BUTTONS! ;
: STEPS 80 0 DO I BITS! 2000000 AB-RUN-CYCLES DROP LOOP ;
: GO PRESS ! AB-LOAD ['] STEPS CATCH ." PLAYED code=" . ." cycles=" AB-CYCLES@ .
 ." screen=" 0 AB-FRAMEBUFFER CRC32 . ." memory=" 0 AB@STATE-DATA 2816 CRC32 . CR ." SHOT " AB-FRAMEBUFFER OVER + SWAP DO I C@ 0 <# # # #> TYPE LOOP CR ;
'''
def run(job):
    i, (title, path, before), press = job; t = time.time()
    try:
        p = subprocess.run([sigma, '-e', PROG.replace('\n', ' ').replace('0 <# # # #> TYPE', 'HEX 0 <# # # #> TYPE DECIMAL') + f' S" {path}" {-press} GO BYE'], capture_output=True, timeout=1500)
        rc, o = p.returncode, p.stdout.decode(errors='replace') + p.stderr.decode(errors='replace')
    except subprocess.TimeoutExpired: rc, o = 'timeout', ''
    line = next((l for l in o.splitlines() if l.startswith('PLAYED')), ''); shot = next((l[5:] for l in o.splitlines() if l.startswith('SHOT')), '')
    return dict(i=i, title=title, press=press, before=before, rc=rc, line=line, shot=shot, wall=round(time.time()-t, 1), tail='' if line.startswith('PLAYED code=0 ') else o.replace(shot or '\0', '')[-500:])
work = [(i, g, p) for i, g in enumerate(games) for p in (1,)]
if len(sys.argv) > 4: work = [w for w in work if w[0] in map(int, sys.argv[4].split(','))]
with ThreadPoolExecutor(jobs) as e, out.open('w') as f:
    for x in as_completed([e.submit(run, w) for w in work]): f.write(json.dumps(x.result(), ensure_ascii=False)+'\n'); f.flush()
print('done', len(work))
