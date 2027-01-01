"""Instructions retired (macOS) and end states with several builds of Sigma (4734). Not a time measurement.
From the repository root: python3 experiments/constant-literal/instr.py NAME=SIGMA [NAME=SIGMA...]
Ratios are to the first build. The output must be the same except for the times."""
import subprocess,re,sys,os
from concurrent.futures import ThreadPoolExecutor
R=os.getcwd()
B={k:os.path.abspath(v) for k,v in (x.split('=',1) for x in sys.argv[1:])}
k=lambda c:['-e',c+' T BYE']
L={'literal add':(R,k(': T 0 5000000 0 DO 7 + LOOP . ;')),'constant add':(R,k('7 CONSTANT K : T 0 5000000 0 DO K + LOOP . ;')),
 'constant in word':(R,k('7 CONSTANT K : W K + ; : T 0 5000000 0 DO W LOOP . ;')),'no constant':(R,k('VARIABLE V : T 5000000 0 DO I V +! LOOP V @ . ;')),
 '6502':(R,['emu/6502/bench/loads.fs','-e','4 ALL-LOADS BYE']),'nes':(R,['emu/nes/bench/games.fs','-e','30 ALL-GAMES BYE']),
 'z80':(R,['emu/z80/bench/mix.fs','-e','ALSO Z80 4 MIX-TIME BYE']),'arm7':(R,['experiments/cpu/arm7-load.fs','-e','1 ARM7-TIMES BYE']),
 'zx 48K':(R,['emu/zx/bench/games.fs','-e','30 ALL-GAMES BYE']),'zx 128K':(R,['emu/zx/bench/games.fs','-e','20 ALL-128 BYE']),
 }
for n,c in {'calls':': A 1+ ; : X A A A A A ; : T 0 2000000 0 DO X LOOP . ;','locals':': X { a b -- c } a b + ; : T 0 2000000 0 DO I X LOOP . ;','+LOOP':': T 0 9000000 0 DO 1+ 3 +LOOP . ;','execute':": X 1+ ; : T 0 2000000 0 DO ['] X EXECUTE LOOP . ;",'value':'3 VALUE N : T 0 2000000 0 DO N + LOOP . ;','stack':': T 1 2 3 2000000 0 DO ROT SWAP OVER DROP TUCK NIP LOOP . . . ;','float':': T 0E 2000000 0 DO 1E F+ LOOP F. ;','MIN MAX':': T 0 300000 0 DO I MAX 5 MIN LOOP . ;'}.items(): L[n]=(R,k(c))
def run(j):
    (n,(cwd,a)),b=j
    p=subprocess.run(['/usr/bin/time','-l',B[b],*a],cwd=cwd,capture_output=True,text=True,stdin=subprocess.DEVNULL,timeout=240)
    m=re.search(r'(\d+)\s+instructions retired',p.stderr); return n,b,int(m[1]) if m else None,p.returncode,p.stdout,p.stderr
res={}
with ThreadPoolExecutor(4) as ex:
    for n,b,i,rc,o,e in ex.map(run,[(x,b) for x in L.items() for b in B]): res[n,b]=(i,rc,o,e)
V=list(B); print('load'.ljust(17),V[0].rjust(11),*[f'{v}/{V[0]}'.rjust(10) for v in V[1:]],' checks')
st=lambda t:re.sub(r'(us(?:/picture)?|real time|instructions/s)([= ]+)[\d.]+',r'\1\2#',t)
for n in L:
    a=res[n,V[0]]; same=all(st(res[n,v][2])==st(a[2]) and res[n,v][1]==0 for v in V)
    print(f'{n:17}{a[0]/1e6:10.1f}M',*[f'{res[n,v][0]/a[0]:10.4f}' for v in V[1:]],' ','same' if same else 'DIFFERENT '+repr([res[n,v][2][-120:] for v in V]))
