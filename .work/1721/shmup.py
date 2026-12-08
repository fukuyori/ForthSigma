"""1727: one shooting game to its end with real keys. Usage: shmup.py SIGMA NAME"""
import re, struct, sys, time; from pathlib import Path
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent)); from xplay import Screen, Program, ROOT, X
SIGMA = str(Path(sys.argv[1]).resolve()); N = sys.argv[2]; W = ROOT/'.work/1721/shmup'; W.mkdir(exist_ok=True); bad = 0
def ok(n, c, more=''):
    global bad; bad += not c; print('PASS' if c else 'FAIL', N, n, more, flush=True)
t = (ROOT/f'examples/{N}.fs').read_text(encoding='utf-8')
log = ''': LOG-STATE ( -- )   FPS-N @ 15 MOD 0= IF CR ." SHIP " PL-X @ . ." clock " CLOCK @ . CR THEN MODE @ 100 * STG @ 10 * + PHASE @ + DUP LOG-LAST @ <> IF DUP LOG-LAST ! CR ." STATE " . ." fps " FPS @ . ." score " SCORE @ . ." lives " LIVES @ . CR ELSE DROP THEN ;\n'''
assert t.count(': ONE-FRAME ( -- )') == 1 and t.count('-1 LIVES +!') == 1
logged = t.replace(': ONE-FRAME ( -- )', 'VARIABLE LOG-LAST  -1 LOG-LAST !\n'+log+': ONE-FRAME ( -- )   LOG-STATE'); (W/f'{N}-log.fs').write_text(logged, encoding='utf-8')
(W/f'{N}-safe.fs').write_text(logged.replace('-1 LIVES +!', '0 LIVES +!'), encoding='utf-8')
s = Screen()
def start(f):
    p = Program(s, [SIGMA, str(f)], W/f'{N}.pcm'); w = s.wait(30); a, b = s.size(w); k = min(1, 700/b); X.XResizeWindow(s.d, w, int(a*k), int(b*k)); X.XSync(s.d, 0); time.sleep(1); return p, w
shots = []
def grab(w): r = s.shot(w); shots.append(Image.frombuffer('RGB', r[:2], r[2], 'raw', 'BGRX', 0, 1)) if r else None; return r
def state(p): return [tuple(map(int, m)) for m in re.findall(r'STATE (\d+) +fps (\d+) +score (\d+) +lives (-?\d+)', p.read())]
# 1. the game as it is, with the log only: pause, game over, title, out
p, w = start(W/f'{N}-log.fs'); ok('title', state(p)[-1][0]//100 == 0, state(p)[-1:]); s.tap('Return'); time.sleep(3.5); ok('Enter starts stage 1', state(p)[-1][0]//100 == 2, state(p)[-1:])
def ship(): time.sleep(.5); return re.findall(r'SHIP (-?\d+) +clock (\d+)', p.read())[-1]
s.tap('p'); a = ship(); s.key('Right', 1); time.sleep(.7); b = ship(); s.key('Right', 0); s.tap('p'); s.tap('Right', .4); c = ship(); ok('P stops the game, and P goes on', a == b and int(c[0]) > int(a[0]) and int(c[1]) > int(a[1]), (a, b, c))
if 'pause' in sys.argv: s.tap('Escape'); time.sleep(2); s.tap('Escape'); print(p.end()); s.close(); sys.exit(bool(bad))
def title():
    e = time.time()+6
    while time.time() < e and state(p)[-1][0]//100: time.sleep(.1)
    return state(p)[-1][0]//100 == 0
end = time.time()+420; keys = ['Up']
s.key('Up', 1)
while state(p)[-1][0]//100 != 4 and time.time() < end: time.sleep(.5)
s.key('Up', 0); ok('game over after the last ship', state(p)[-1][0]//100 == 4, state(p)[-3:]); time.sleep(1.5); s.tap('z'); ok('fire goes back to the title', title()); s.tap('Escape'); r = p.end(); ok('Esc ends with 0', r[0] == 0 and r[2], r)
# 2. ships without end, to the ending
p, w = start(W/f'{N}-safe.fs'); s.tap('Return'); s.key('z', 1); end = time.time()+1500; side = 0; at = {}; n = 0
while time.time() < end:
    st = state(p)[-1][0]
    if st not in at: at[st] = time.time(); time.sleep(2.2); grab(w)
    if st//100 == 5: break
    k = ('Left', 'Right')[side]; s.key(k, 1); time.sleep(.45 if n else .22); s.key(k, 0); side ^= 1; n += 1
    if n % 25 == 0: s.tap('x')
    import os
    if os.waitid(os.P_PID, p.pid, os.WEXITED | os.WNOHANG | os.WNOWAIT): break
s.key('z', 0); L = state(p); seen = [x[0] for x in L]; ok('three stages with their bosses, and the ending', [x for x in seen if x >= 200][-1:] and seen[-1]//100 == 5 and all(200+g*10+ph in seen for g in range(3) for ph in range(4)), seen)
ok('frame rate', min(x[1] for x in L if x[0] in range(201, 400)) >= 55, [x[1] for x in L]); time.sleep(1.5); s.tap('z'); ok('back to the title', title()); s.tap('Escape'); r = p.end(); ok('Esc ends with 0', r[0] == 0 and r[2], (r, p.read()[-150:] if r[0] else ''))
d = (W/f'{N}.pcm').read_bytes(); v = struct.unpack(f'<{len(d)//2}h', d[:len(d)//2*2])[::2]; sec = [max(map(abs, v[i:i+48000])) for i in range(0, len(v)-48000, 48000)]
clip = sum(abs(x) >= 32767 for x in v); ok('sound in every second of play, not clipped', sum(x < 100 for x in sec) < len(sec)*.05 and clip < len(v)/1e4, f'{len(sec)} s, quiet {sum(x < 100 for x in sec)} s, clipped samples {clip}'); (W/f'{N}.pcm').unlink()
if shots:
    a, b = shots[0].size; c = min(6, len(shots)); im = Image.new('RGB', (c*(a//2+4), -(-len(shots)//c)*(b//2+4)), 'grey')
    for i, x in enumerate(shots): im.paste(x.resize((a//2, b//2)), (i%c*(a//2+4), i//c*(b//2+4)))
    im.save(W/f'{N}.png')
s.close(); print('failed', bad); sys.exit(bool(bad))
