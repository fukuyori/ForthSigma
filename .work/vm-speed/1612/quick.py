# usage: quick.py config v1 v2 ... -- items   (one run each, instructions, CPU 4)
import json,subprocess,sys
from pathlib import Path
r=Path(__file__).resolve().parent;repo=r.parents[2]
items=json.load(open(r/'items.json'))
src=lambda b:f'10000000 CONSTANT BENCH-ITERATIONS '+b+' ." BENCH-READY" CR KEY DROP BENCH-RUN ." BENCH-DONE " . CR KEY DROP BYE'
items.update({k:src(v) for k,v in json.load(open(r.parent/'1513/loop-probes.json')).items()})
a=sys.argv[1:];i=a.index('--');cfg=a[0];vs=a[1:i];names=a[i+1:]
for n in names:
  res=[];outs=set()
  for v in vs:
    p=subprocess.run(['taskset','-c','4','perf','stat','-x,','-e','instructions:u',str(r/f'{v}-{cfg}/bin/sigma'),'--no-native-code','-e',items[n]],input=b'xxx',capture_output=True,cwd=repo)
    res.append(int([l for l in p.stderr.decode().splitlines() if 'instructions' in l][0].split(',')[0]));outs.add(p.stdout.decode().split('BENCH-DONE')[-1].strip()[:50])
  print(f'{n:22}',' '.join(f'{x/res[0]:.4f}' for x in res),'' if len(outs)==1 else 'RESULT-MISMATCH',flush=True)
