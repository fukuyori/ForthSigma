import subprocess,sys,collections,bisect
# handler start addresses from the jump table; samples inside runHot go to the nearest preceding handler start.
jt=[(int(l.split()[0],16),' '.join(l.split()[1:])) for l in open('jumptable.txt')]
jt.sort();starts=[a for a,_ in jt]
lo,hi=0x1161500,0x1161500+0x32c1
for n in sys.argv[1:]:
 out=subprocess.run(['perf','script','-i',f'perf/{n}.data','-F','ip,sym'],capture_output=True,text=True).stdout
 c=collections.Counter();total=0;fn=collections.Counter()
 for line in out.splitlines():
  p=line.split(None,1)
  if not p:continue
  ip=int(p[0],16);total+=1
  if lo<=ip<hi:
   i=bisect.bisect_right(starts,ip)-1
   c['runHot:'+(jt[i][1] if i>=0 else 'prologue')]+=1
  else: fn[p[1] if len(p)>1 else '?']+=1
 print(f'\n## {n} (samples {total})')
 for k,v in (c+fn).most_common(14):print(f'{100*v/total:5.1f}% {k[:90]}')
