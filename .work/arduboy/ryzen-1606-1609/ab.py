# Arduboy 1606-1609 cumulative check: emu/arduboy at 50a78c2 (before 1606) vs 8043096 (after 1609),
# same sigma binary, --no-native-code, CPU 2. Timed: child CPU time between BENCH-READY and BENCH-DONE.
# Order base new new base, 6 runs each, first of each group dropped. Output: table.txt and out/.
import os, sys, json, ctypes, subprocess, statistics, tempfile, time
from pathlib import Path
here = Path(__file__).resolve().parent; root = here.parents[2]
exe = Path(os.environ.get('SIGMA', here / 'bin' / 'sigma')).resolve()  # macOS: build from source and set SIGMA
EXPECT = {'long': '6891 583833198 189034 2809268015', 'short': '13349 521235909 189034 896960056'}
REVS = {'base': '50a78c2', 'new': '8043096'}
if hasattr(os, 'sched_setaffinity'): os.sched_setaffinity(0, {2})
tmp = Path(tempfile.mkdtemp(prefix='ab1609-'))
trees = {}
for name, rev in REVS.items():
    t = tmp / name; (t / 'emu').mkdir(parents=True)
    a = subprocess.run(['git', '-C', str(root), 'archive', rev, 'emu/arduboy'], check=True, capture_output=True).stdout
    subprocess.run(['tar', 'x', '-C', str(t)], input=a, check=True)
    (t / 'emu' / 'roms').symlink_to(root / 'emu' / 'roms')
    trees[name] = t
libc = ctypes.CDLL(None)
HAVE_CPU = hasattr(libc, 'clock_getcpuclockid') and sys.platform.startswith('linux')  # macOS: wall time READY->DONE
def sample(tree, wl):
    p = subprocess.Popen([str(exe), '--no-native-code', str(here / (wl + '.fs'))], cwd=tree,
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    def line():
        l = p.stdout.readline()
        if not l: raise RuntimeError('child exited early')
        return l.decode().strip()
    assert line() == 'BENCH-READY'
    if HAVE_CPU:
        cid = ctypes.c_int(); libc.clock_getcpuclockid(p.pid, ctypes.byref(cid)); clk = lambda: time.clock_gettime_ns(cid.value)
    else: clk = time.perf_counter_ns
    t0 = clk(); p.stdin.write(b'x'); p.stdin.flush()
    l = line(); t1 = clk()
    assert l.startswith('BENCH-DONE'), l
    p.stdin.write(b'x'); p.stdin.flush(); s = line()
    p.stdin.write(b'x'); p.stdin.flush(); p.wait()
    assert s.split(None, 1)[1].strip() == EXPECT[wl], s
    return (t1 - t0) / 1e6
res = {}
for wl in ('long', 'short'):
    for name in ('base', 'new', 'new', 'base'):
        for i in range(6):
            ms = sample(trees[name], wl)
            if i: res.setdefault(wl, {}).setdefault(name, []).append(ms)
(here / 'out').mkdir(exist_ok=True)
(here / 'out' / 'ab.json').write_text(json.dumps(res, indent=1))
cpu = next((l.split(':', 1)[1].strip() for l in open('/proc/cpuinfo') if l.startswith('model name')), '?') if os.path.exists('/proc/cpuinfo') else subprocess.run(['sysctl', '-n', 'machdep.cpu.brand_string'], capture_output=True, text=True).stdout.strip()
cpu += ' (' + ('cpu time' if HAVE_CPU else 'wall time') + ', sigma ' + str(exe) + ')'
rows = [f'CPU: {cpu}', 'workload  base ms  new ms  new/base  (median of 10; min-max)']
for wl, d in res.items():
    b, n = statistics.median(d['base']), statistics.median(d['new'])
    rows.append(f"{wl:6} {b:9.1f} {n:8.1f} {n/b:8.3f}   base {min(d['base']):.1f}-{max(d['base']):.1f} new {min(d['new']):.1f}-{max(d['new']):.1f}")
(here / 'table.txt').write_text('\n'.join(rows) + '\n'); print('\n'.join(rows))
