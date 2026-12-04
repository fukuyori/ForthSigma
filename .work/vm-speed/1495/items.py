import sys,importlib.util,json
from pathlib import Path
sys.dont_write_bytecode=True
r=Path(__file__).resolve().parent; repo=r.parents[2]
def load(n,p):
 s=importlib.util.spec_from_file_location(n,p);m=importlib.util.module_from_spec(s);s.loader.exec_module(m);return m
b=load('bench',repo/'scripts/benchmark-runtime.py');p=load('probe',repo/'.work/1611/float-probe.py')
def src(body,n=10000000):return f'{n} CONSTANT BENCH-ITERATIONS '+body+' ." BENCH-READY" CR KEY DROP BENCH-RUN ." BENCH-DONE " . CR KEY DROP BYE'
items={**b.CASES,**p.bench.CASES}
items={k:src(v,30000000 if k=='float' else 10000000) for k,v in items.items()}
for name in ['float-local','float-address','char-local','logo-big']:
 items[name]=(repo/'.work/vm-speed/1610'/f'{name}.fs').read_text()
items['arduboy-long']='\n'.join(l for l in (repo/'.work/arduboy/1609/long.fs').read_text().splitlines() if not l.lstrip().startswith('\\'))
if __name__=='__main__':
 json.dump(items,sys.stdout)
