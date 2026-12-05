# 1487 survey on Linux: every .hex, no input, fixed cycle budget, one process per ROM.
# Usage: python3 run_survey.py OUTDIR CYCLES [JOBS]   (run from the repo root)
import sys, subprocess, json, re, time, concurrent.futures as cf
from pathlib import Path
out = Path(sys.argv[1]); cycles = int(sys.argv[2]); jobs = int(sys.argv[3]) if len(sys.argv) > 3 else 6
sigma = Path('.work/arduboy/1487/sigma-u8-native/bin/sigma').resolve()
out.mkdir(parents=True, exist_ok=True)
roms = sorted(Path('emu/roms/ArduboyCollection').rglob('*.hex'))
only = {int(x) for x in __import__('os').environ.get('ONLY', '').split(',') if x}
def meta(h):
    d = {'title': h.stem, 'genre': h.parts[3] if len(h.parts) > 4 else '', 'author': '', 'license': ''}
    ini = h.parent / 'game.ini'
    if ini.exists():
        for l in ini.read_text(encoding='utf-8', errors='replace').splitlines():
            k, _, v = l.partition('=')
            k = k.strip().lower()
            if k in ('title', 'author', 'license'): d[k] = v.strip()
    return d
def run(i_h):
    i, h = i_h
    res = out / f'{i:03d}.json'
    if res.exists(): return json.loads(res.read_text())
    fb = (out / f'{i:03d}.fb').resolve()
    prog = f'INCLUDE emu/arduboy/tools/game-runner.fs S" {h}" {cycles} AB@GAME-RUN S" {fb}" AB@GAME-SAVE BYE'
    t = time.time()
    try:
        p = subprocess.run([str(sigma), '-e', prog], capture_output=True, timeout=int(__import__("os").environ.get("RUN_TIMEOUT","600")))
        stdout, rc = p.stdout.decode(errors='replace'), p.returncode
    except subprocess.TimeoutExpired as e:
        stdout, rc = (e.stdout or b'').decode(errors='replace'), 'timeout'
    line = next((l for l in stdout.splitlines() if l.startswith('RESULT ')), '')
    r = {'index': i, 'path': str(h), **meta(h), 'rc': rc, 'wall': round(time.time() - t, 2), 'result': line,
         **dict(re.findall(r'(\w+)=(\S+)', line))}
    if not line: r['tail'] = stdout[-2000:]
    res.write_text(json.dumps(r, ensure_ascii=False, indent=1))
    return r
with cf.ThreadPoolExecutor(jobs) as ex:
    rows = list(ex.map(run, [x for x in enumerate(roms) if not only or x[0] in only]))
(out / 'results.json').write_text(json.dumps(rows, ensure_ascii=False, indent=1))
print('done', len(rows))
