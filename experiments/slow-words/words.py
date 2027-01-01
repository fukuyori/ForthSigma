"""Instructions retired (macOS) in one turn of a loop, by word (4736): python3 experiments/slow-words/words.py SIGMA"""
import subprocess,re
from concurrent.futures import ThreadPoolExecutor
import sys
B=sys.argv[1]
def n(pre,body,c):
    p=subprocess.run(['/usr/bin/time','-l',B,'-e',f'{pre} : T {c} 0 DO {body} LOOP ; T BYE'],capture_output=True,text=True,stdin=subprocess.DEVNULL)
    assert p.returncode==0,(body,p.stdout); return int(re.search(r'(\d+)\s+instructions ret',p.stderr)[1])
T=[('空','',''),('I DROP','','I DROP'),('1+','','I 1+ DROP'),('I 5','','I 5 2DROP')]
T+=[(w,'',f'I 5 {w} DROP') for w in ('+','<','=','>','U<','<=','>=','<>','MIN','MAX')]+[(w,'',f'I {w} DROP') for w in ('0=','0<','0<>','0>','ABS','NOT','INVERT')]
T+=[('?DUP IF','','I ?DUP IF DROP THEN'),('DUP IF','','I DUP IF DROP ELSE DROP THEN'),('WITHIN','','I 5 9 WITHIN DROP'),('-ROT','','I 5 9 -ROT 2DROP DROP'),('ROT','','I 5 9 ROT 2DROP DROP'),
 ('MIN を IF で','','I 5 2DUP > IF SWAP THEN DROP DROP'),('W@','CREATE D 64 ALLOT','D W@ DROP'),('L@','CREATE D 64 ALLOT','D L@ DROP'),('C@','CREATE D 64 ALLOT','D C@ DROP'),('@','CREATE D 64 ALLOT','D @ DROP'),
 ('MOVE 8','CREATE D 64 ALLOT','D D 32 + 8 MOVE'),('MOVE 64','CREATE D 128 ALLOT','D D 64 + 64 MOVE'),('セル8個の写し','CREATE D 128 ALLOT','D 64 0 DO D I + @ D 64 + I + ! 8 +LOOP DROP'),('FILL 64','CREATE D 64 ALLOT','D 64 7 FILL'),
 ('語の呼出し(CREATEを含む)','CREATE D 64 ALLOT : A 7 AND D + ;','I A DROP'),('その場に書く','CREATE D 64 ALLOT','I 7 AND D + DROP'),('演算だけの小さな語',': A 7 AND 9 + ;','I A DROP')]
def one(t): a,b=n(t[1],t[2],100000),n(t[1],t[2],1100000); return t[0],(b-a)/1e6
with ThreadPoolExecutor(6) as e: r=list(e.map(one,T))
for k,v in r: print(f'{k:22}{v:8.1f}')
