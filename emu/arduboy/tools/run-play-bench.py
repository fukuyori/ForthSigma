"""Speed of the core set (1690). From the repository root, with a fast build of Sigma:

  python emu/arduboy/tools/run-play-bench.py SIGMA OUTPUT.jsonl [headless|ui|both] [JOBS] [TITLE,TITLE...]

Three runs per game and mode, each in its own process. "headless" opens nothing. "ui" opens
a window and plays sound, so use JOBS=1; on Linux without DISPLAY it uses Xvfb. Games whose
ROM is absent are skipped. A run during which the system clock was set is repeated once.
"""
import json, os, re, subprocess, sys, threading, time
from pathlib import Path

sigma, output = os.path.abspath(sys.argv[1]), Path(sys.argv[2])
mode = sys.argv[3] if len(sys.argv) > 3 else 'headless'
jobs = int(sys.argv[4]) if len(sys.argv) > 4 else 1
games = json.loads(Path('emu/arduboy/tools/core-set.json').read_text(encoding='utf-8'))
if len(sys.argv) > 5:
    games = [g for g in games if g['title'] in sys.argv[5].split(',')]
missing = [g['title'] for g in games if not Path(g['path']).exists()]
games = [g for g in games if g['title'] not in missing]
print('games', len(games), 'missing', missing, flush=True)
work = [(g, m, n) for n in range(3) for g in games for m in (('headless', 'ui') if mode == 'both' else (mode,))]
work.reverse()
results, lock = [], threading.Lock()
output.parent.mkdir(parents=True, exist_ok=True)
out = output.open('w', encoding='utf-8')


def run(game, kind):
    command = [sigma, '-e', f'INCLUDE emu/arduboy/bench/play-bench.fs S" {game["path"]}" BENCH-{kind.upper()} BYE']
    if kind == 'ui' and sys.platform == 'linux' and not os.environ.get('DISPLAY'):
        command = ['xvfb-run', '-a', '-s', '-screen 0 800x600x24'] + command
    wall, steady = time.time(), time.perf_counter()
    p = subprocess.run(command, capture_output=True, text=True, encoding='utf-8', errors='replace')
    moved = (time.time() - wall) - (time.perf_counter() - steady)
    line = next((l for l in p.stdout.splitlines() if l.startswith('BENCH')), None)
    result = {'title': game['title'], 'mode': kind, 'clock_moved_ms': round(moved * 1000, 1)}
    if line is None or p.returncode:
        result['error'] = [p.returncode, p.stdout[-300:], p.stderr[-300:]]
    else:
        result.update({k: int(v) for k, v in re.findall(r'(\w+)=(-?\d+)', line)})
    return result


def worker():
    while True:
        with lock:
            if not work:
                return
            game, kind, number = work.pop()
        result = run(game, kind)
        if abs(result['clock_moved_ms']) > 50:
            result = dict(run(game, kind), repeated=True)
        result['run'] = number
        with lock:
            results.append(result)
            out.write(json.dumps(result, ensure_ascii=False) + '\n')
            out.flush()


threads = [threading.Thread(target=worker) for _ in range(jobs)]
[t.start() for t in threads]
[t.join() for t in threads]
print('runs', len(results), 'errors', sum('error' in r for r in results), 'clock set', sum(abs(r['clock_moved_ms']) > 50 for r in results))
print('| game | mode | speed % (min/median/max) | frame p95 ms | underruns |')
for game in games:
    for kind in ('headless', 'ui'):
        r = sorted((x for x in results if x['title'] == game['title'] and x['mode'] == kind and 'permille' in x), key=lambda x: x['permille'])
        if r:
            m = r[len(r) // 2]
            print(f"| {game['title']} | {kind} | {r[0]['permille']/10:.1f}/{m['permille']/10:.1f}/{r[-1]['permille']/10:.1f} | {m['p95us']/1000:.0f} | {m.get('underruns', '')} |")
