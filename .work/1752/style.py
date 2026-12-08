"""1755: ways to write the same thing, 10 million times, median of 5, CPU 2 (kernels of 1505)."""
import os, re, statistics, subprocess, sys
os.sched_setaffinity(0, {2}); S = sys.argv[1]; src = open('.work/1505/measure.py', encoding='utf-8').read()
K = [(m[1], m[2]) for m in re.finditer(r"^  '([^']+)':'([^']+)'", src, re.M) if 'P1505' not in m[2]]
for name, code in K:
    r = []
    for _ in range(5):
        o = subprocess.run([S, '-e', f'10000000 CONSTANT BENCH-ITERATIONS {code} : T UTIME BENCH-RUN >R UTIME 2SWAP D- D>S ." us " . ." sum " R> . ; T BYE'], capture_output=True, text=True).stdout
        m = re.search(r'us (\d+) +sum (-?\d+)', o); r.append(int(m[1])); s = m[2]
    print(f'{statistics.median(r)/1000:8.1f} ms  {name}  sum {s}  | {code[:70]}')
