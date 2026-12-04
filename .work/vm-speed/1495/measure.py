# usage: measure.py OUT.json RUNS label1 label2 ... [-- item ...]
# Each config (baseline/native) compares <variant>-<config> products; warm-up 1 + RUNS, order rotated.
import os,sys,subprocess,json,time,statistics
from pathlib import Path
sys.dont_write_bytecode=True
r=Path(__file__).resolve().parent
items=json.loads((r/'items.json').read_text())
def src(body,n=10000000):return f'{n} CONSTANT BENCH-ITERATIONS '+body+' ." BENCH-READY" CR KEY DROP BENCH-RUN ." BENCH-DONE " . CR KEY DROP BYE'
items.update({k:src(v) for k,v in json.loads((r.parent/'1513/loop-probes.json').read_text()).items()})
os.sched_setaffinity(0,{2})
(r/'measure-logs').mkdir(exist_ok=True)
def sample(label,name,source,index):
 cr,cw=os.pipe();ar,aw=os.pipe();dest=r/'measure-logs'/f'{label}-{name}-{index}.csv'
 cmd=[str(r/label/'bin/sigma'),'--no-native-code','-e',source]
 with subprocess.Popen(['perf','stat','--delay=-1','--control',f'fd:{cr},{aw}','-x',',','-e','instructions:u,cycles:u','-o',str(dest),*cmd],pass_fds=(cr,aw),stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE) as child:
  os.close(cr);os.close(aw);output=b''
  def marker(mark):
   nonlocal output
   while True:
    line=child.stdout.readline();output+=line
    if mark in line:return line
    if not line:raise RuntimeError((label,name,child.poll(),output,child.stderr.read()))
  marker(b'BENCH-READY');os.write(cw,b'enable\n');os.read(ar,128)
  t=time.monotonic();child.stdin.write(b'x');child.stdin.flush()
  done=marker(b'BENCH-DONE');elapsed=time.monotonic()-t
  os.write(cw,b'disable\n');os.read(ar,128)
  child.stdin.write(b'xx');child.stdin.flush()
  tail,err=child.communicate(timeout=300);output+=tail
  if child.returncode:raise RuntimeError((cmd,output,err))
 os.close(cw);os.close(ar)
 v={}
 for line in dest.read_text().splitlines():
  c=line.split(',')
  if len(c)>2 and c[2] in ['instructions:u','cycles:u']:v[c[2]]=int(c[0])
 return dict(v,seconds=elapsed,result=done.decode(errors='replace').strip())
args=sys.argv[1:];out=r/args[0];runs=int(args[1]);rest=args[2:]
if '--' in rest:i=rest.index('--');variants,names=rest[:i],rest[i+1:]
else:variants,names=rest,list(items)
result=json.loads(out.read_text()) if out.exists() else {}
for config in ['baseline','native']:
 for name in names:
  key=config+'/'+name
  if key in result:continue
  labels=[f'{v}-{config}' for v in variants];rows={l:[] for l in labels}
  for i in range(runs+1):
   k=i%len(labels);order=labels[k:]+labels[:k]
   if i%2:order=order[::-1]
   for l in order:rows[l].append(sample(l,name,items[name],i))
  result[key]=rows;out.write_text(json.dumps(result,indent=1));print(key,flush=True)
print('MEASURE-DONE')
