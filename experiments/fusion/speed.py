"""Speed of the emulator loads with several builds of Sigma (1770). From the repository root:
python3 experiments/fusion/speed.py ROUNDS NAME=SIGMA [NAME=SIGMA...]
The builds take turns; medians, and ratios to the first build (below 1 is faster). The end states must be equal.
Games that are not in emu/roms are left out. On Linux the runs stay on CPU 2."""
import subprocess,re,sys,shutil,statistics as st,math
from pathlib import Path
n=int(sys.argv[1]); P=dict(x.split('=',1) for x in sys.argv[2:]); B=list(P); rom='emu/roms/ArduboyCollection/'
play=lambda p:['-e',f'INCLUDE emu/arduboy/bench/play-bench.fs S" {rom}{p}" BENCH-HEADLESS : SUM-UP 0 -ROT OVER + SWAP ?DO 31 * I C@ + $FFFFFFFF AND LOOP ; AB-FRAMEBUFFER SUM-UP ." sum " . AB-CYCLES@ ." cycles " . BYE']
L={'1943':play('Arcade/1943/1943.hex'),'Bangi':play('Action/Bangi/Bangi.hex'),'6502':['emu/6502/bench/loads.fs','-e','20 ALL-LOADS BYE'],'nes':['emu/nes/bench/games.fs','-e','600 ALL-GAMES BYE'],
 'z80':['experiments/cpu/z80.fs','-e','20 Z80-TIME BYE'],'arm7':['experiments/cpu/arm7-load.fs','-e','2 ARM7-TIMES BYE']}
for k,p in (('1943','Arcade/1943/1943.hex'),('Bangi','Action/Bangi/Bangi.hex')):
    if not Path(rom+p).exists(): del L[k]; print(k,'is not here')
PIN=['taskset','-c','2'] if shutil.which('taskset') else []
def run(b,k):
    o=subprocess.run([*PIN,P[b],*L[k]],capture_output=True,text=True); t=o.stdout
    us=[int(x) for x in re.findall(r'\bus(?:/picture)?[= ]+(\d+)',t)]
    chk=re.findall(r'(?:sum|hash|cycles|T-states|NMI|rounds|instructions)[= ]+(-?\d+)',t); assert us and o.returncode==0,(b,k,t[-400:],o.stderr[-300:])
    return us,chk
T={}; K={}
for r in range(n):
    for k in L:
        for b in (B if r%2==0 else B[::-1]):
            us,c=run(b,k); T.setdefault((b,k),[]).append(us); K.setdefault(k,c); assert K[k]==c,(b,k,c,K[k])
print('checks',{k:len(v) for k,v in K.items()})
rows={}
for k in L:
    for i in range(len(T[B[0],k][0])):
        m={b:st.median(x[i] for x in T[b,k]) for b in B}; rows[f'{k} {i}']=m
        print(f'{k+" "+str(i):10} {m[B[0]]/1000:9.1f} ms',*[f'{b} {m[b]/m[B[0]]:.3f}' for b in B[1:]],flush=True)
def geo(b):
    g=[math.exp(st.mean(math.log(m[b]/m[B[0]]) for x,m in rows.items() if x.startswith(k+' '))) for k in L]; return math.exp(st.mean(map(math.log,g)))
print('geometric mean (each load once)',*[f'{b} {geo(b):.3f}' for b in B[1:]])
