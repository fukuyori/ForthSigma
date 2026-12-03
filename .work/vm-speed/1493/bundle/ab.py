# Arduboy fixed workload (1943, 160,000 cycles, --no-native-code): base/full alternating, 6 runs each, first dropped.
import importlib.util,os,json,statistics
from pathlib import Path
here=Path(__file__).resolve().parent; root=here.parents[3]
spec=importlib.util.spec_from_file_location('rb',here/'realbench.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
m.ROOT=root; m.OUT=here; m.WORKLOAD=here/'arduboy.fs'; m.ROM=root/'emu/roms/ArduboyCollection/Arcade/1943/1943.hex'
os.sched_setaffinity(0,{2})
res={}
for name in os.environ.get('VARIANTS','base new new base').split():
  for i in range(6):
    r=m.sample(here/'bin'/name,['--no-native-code'])
    assert r['state']==[160001, 13349, 521235909, 189034, 896960056], r['state']
    if i: res.setdefault(name,[]).append(r['cpu_us'])
(here/'out'/'arduboy-ab.json').write_text(json.dumps(res))
for k,v in res.items(): print('arduboy',k, round(statistics.median(v)/1000,1),'ms', round(min(v)/1000,1), round(max(v)/1000,1))
for a,b in (('new','base'),('new-all','base-all')):
  if a in res and b in res: print('arduboy',a+'/'+b, round(statistics.median(res[a])/statistics.median(res[b]),3))
