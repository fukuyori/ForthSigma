# 1614 U8 (quick drawing words; base = U6) timing check on another machine: base (U6) vs u8 sigma, 40 items, --no-native-code, CPU 2.
# Time: child CPU time between BENCH-READY and BENCH-DONE (Linux), wall time otherwise.
# Warm-up 1 + RUNS per item, order alternated. Output: table.txt and out.json next to this file.
# Linux x86_64: uses the bundled base-baseline / t6-baseline binaries.
# Other machines: set SIGMA_BASE and SIGMA_U8 to self-built binaries (see README.txt).
import os, sys, json, ctypes, subprocess, statistics, time, math
from pathlib import Path
here = Path(__file__).resolve().parent; root = here.parents[3]
RUNS = int(os.environ.get('RUNS', '5'))
CONFIG = os.environ.get('CONFIG', 'baseline')  # bundled binaries: baseline or native
exe = {'base': Path(os.environ.get('SIGMA_BASE', here / f'base-{CONFIG}/bin/sigma')).resolve(),
       'u8': Path(os.environ.get('SIGMA_U8', here / f'u8-{CONFIG}/bin/sigma')).resolve()}
items = json.loads((here / 'items.json').read_text())
if hasattr(os, 'sched_setaffinity'): os.sched_setaffinity(0, {2})
libc = ctypes.CDLL(None)
HAVE_CPU = sys.platform.startswith('linux') and hasattr(libc, 'clock_getcpuclockid')
def sample(v, name):
    p = subprocess.Popen([str(exe[v]), '--no-native-code', '-e', items[name]], cwd=root,
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    def until(mark):
        while True:
            l = p.stdout.readline()
            if not l: raise RuntimeError((v, name, 'child exited early'))
            if mark in l: return l.decode().strip()
    until(b'BENCH-READY')
    if HAVE_CPU:
        cid = ctypes.c_int(); libc.clock_getcpuclockid(p.pid, ctypes.byref(cid)); clk = lambda: time.clock_gettime_ns(cid.value)
    else: clk = time.perf_counter_ns
    t0 = clk(); p.stdin.write(b'x'); p.stdin.flush()
    done = until(b'BENCH-DONE'); t1 = clk()
    p.stdin.write(b'xxx'); p.stdin.flush(); p.communicate(timeout=300)
    return (t1 - t0) / 1e6, done
res = {}; outp = here / f'out-{CONFIG}.json'
for name in items:
    rows = {'base': [], 'u8': []}; results = set()
    for i in range(RUNS + 1):
        order = ['base', 'u8'] if i % 2 == 0 else ['u8', 'base']
        for v in order:
            ms, done = sample(v, name); results.add(done)
            if i: rows[v].append(ms)
    assert len(results) == 1, (name, results)
    res[name] = rows; outp.write_text(json.dumps(res, indent=1)); print(name, flush=True)
cpu = next((l.split(':', 1)[1].strip() for l in open('/proc/cpuinfo') if l.startswith('model name')), '?') if os.path.exists('/proc/cpuinfo') else subprocess.run(['sysctl', '-n', 'machdep.cpu.brand_string'], capture_output=True, text=True).stdout.strip()
lines = [f'CPU: {cpu} ({"cpu time" if HAVE_CPU else "wall time"}; median of {RUNS}; {CONFIG})', f'{"item":22} {"base ms":>9} {"u8 ms":>9} {"u8/base":>9}']
ratios = []
for name, d in res.items():
    b, n = statistics.median(d['base']), statistics.median(d['u8']); ratios.append(n / b)
    lines.append(f'{name:22} {b:9.1f} {n:9.1f} {n/b:9.3f}')
lines.append(f'{"geomean":22} {"":9} {"":9} {math.exp(sum(map(math.log, ratios)) / len(ratios)):9.3f}')
(here / f'table-{CONFIG}.txt').write_text('\n'.join(lines) + '\n'); print('\n'.join(lines))
