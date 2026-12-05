# 1487 acceptance on Linux: core set, 10 virtual seconds, control (no input) and input runs.
# Input: A at 3s, B at 5s, Right at 7s, each 0.5s (same as run-games.ps1 core mode).
# Usage: python3 run_core.py OUTDIR [JOBS]   (run from the repo root)
import sys, os, subprocess, json, re, time, concurrent.futures as cf
from pathlib import Path
out = Path(sys.argv[1]); jobs = int(sys.argv[2]) if len(sys.argv) > 2 else 12
sigma = Path('.work/arduboy/1487/sigma-u8-native/bin/sigma').resolve()
out.mkdir(parents=True, exist_ok=True)
items = json.load(open('emu/arduboy/tools/core-set.json'))
CYCLES = 160000000
KEYS = 'CREATE AB@GAME-KEYS 48000000 , 16 , 56000000 , 0 , 80000000 , 32 , 88000000 , 0 , 112000000 , 8 , 120000000 , 0 ,'
# slow ROMs first (3s survey wall > 100s)
prior = json.loads(os.environ.get('PRIOR', '{}'))
def run(task):
    i, kind = task
    it = items[i]; stem = f'{i:03d}-{kind}'
    res = out / f'{stem}.json'
    if res.exists(): return json.loads(res.read_text())
    raw = (out / f'{stem}.raw').resolve()
    if kind == 'control':
        body = f'S" {it["path"]}" {CYCLES} AB@GAME-RUN'
    else:
        body = f'{KEYS} S" {it["path"]}" {CYCLES} AB@GAME-KEYS 6 AB@GAME-INPUT'
    prog = f'INCLUDE emu/arduboy/tools/game-runner.fs {body} S" {raw}" AB@GAME-SAVE BYE'
    t = time.time()
    p = subprocess.run([str(sigma), '-e', prog], capture_output=True)
    stdout = p.stdout.decode(errors='replace')
    (out / f'{stem}.log').write_text(stdout)
    line = next((l for l in stdout.splitlines() if l.startswith('RESULT ')), '')
    r = {'index': i, 'title': it['title'], 'kind': kind, 'rc': p.returncode, 'wall': round(time.time() - t, 1),
         'result': line, **dict(re.findall(r'(\w+)=(\S+)', line))}
    res.write_text(json.dumps(r, ensure_ascii=False, indent=1))
    print(stem, it['title'], r['wall'], line, flush=True)
    return r
tasks = [(i, k) for i in range(len(items)) for k in ('control', 'input')]
slow = {1, 4, 6, 9, 18}  # Bangi, Helii, Ardu-man, Nohzdyve, Galaxion
tasks.sort(key=lambda t: t[0] not in slow)
with cf.ThreadPoolExecutor(jobs) as ex:
    rows = list(ex.map(run, tasks))
rows.sort(key=lambda r: (r['index'], r['kind']))
for i, it in enumerate(items):
    a, b = out / f'{i:03d}-control.raw', out / f'{i:03d}-input.raw'
    for r in rows:
        if r['index'] == i: r['frame_changed'] = a.exists() and b.exists() and a.read_bytes() != b.read_bytes()
(out / 'results.json').write_text(json.dumps(rows, ensure_ascii=False, indent=1))
subprocess.run(['python3', 'emu/arduboy/tools/framebuffer-png.py', str(out)], check=True)
print('done', len(rows))
