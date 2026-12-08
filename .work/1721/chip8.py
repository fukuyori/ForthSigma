"""1721: CHIP-8 with a real window, keys, sound and ends. Usage: chip8.py SIGMA [noaudio]"""
import os, re, struct, sys, time; from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent)); from xplay import Screen, Program, ROOT
SIGMA = str(Path(sys.argv[1]).resolve()); NOAUDIO = 'noaudio' in sys.argv; W = ROOT/'.work/1721/w'; W.mkdir(exist_ok=True); bad = 0; APP = 'emu/chip8/chip8.fs'
def ok(n, c, more=''):
    global bad; bad += not c; print('PASS' if c else 'FAIL', n, more, flush=True)
def rom(name, *words): p = W/name; p.write_bytes(b''.join(struct.pack('>H', w) for w in words)); return str(p)
KEYS = rom('keys', 0xF30A, 0x00E0, 0xF329, 0x6000, 0xD005, 0x1200)
TIMER = rom('timer', 0x613C, 0x6000, 0xA212, 0xD001, 0xF115, 0xF207, 0x3200, 0x120A, 0x1206, 0x8000)
BEEP = rom('beep', 0x611E, 0xF118, 0x6000, 0xF029, 0xD005, 0x120A)
RAND = rom('rand', *(0xC0FF | i << 8 for i in range(8)), 0xA300, 0xF755, 0xA300, 0x6000, 0xD008, 0x121A)
FONT = 'F0909090F0 2060202070 F010F080F0 F010F010F0 9090F01010 F080F010F0 F080F090F0 F010204040 F090F090F0 F090F010F0 F090F09090 E090E090E0 F0808080F0 E0909090E0 F080F080F0 F080F08080'.split()
s = Screen()
def bits(w):  # 64 x 32 cells, by brightness
    a, b, d = s.shot(w); return [[max(d[((y*b+b//2)//32*a+(x*a+a//2)//64)*4:][:3]) for x in range(64)] for y in range(32)]
def on(w):
    g = bits(w); lo = min(map(min, g)); hi = max(map(max, g)); return [[v > (lo+hi)/2 and hi-lo > 40 for v in r] for r in g]
def digit(w): g = on(w); return ''.join(f"{sum(g[y][x] << 7-x for x in range(8)):02X}" for y in range(5))
def play(r, *more, name='x'): p = Program(s, [SIGMA, APP, r, *more], W/f'{name}.pcm'); return p, s.wait()
p, w = play(KEYS); ok('window 640 x 320', s.size(w) == (640, 320), s.size(w))
got = []
for k in 'x123qweasdzc4rfv': s.tap(k); time.sleep(.15); got.append(digit(w))
ok('16 keys give the 16 digits', got == FONT, '' if got == FONT else str(got))
s.key('Shift_L', 1); s.tap('q'); s.key('Shift_L', 0); time.sleep(.15); ok('Shift and Q', digit(w) == FONT[4])
s.tap('F5'); time.sleep(.2); ok('F5 clears the screen', not any(map(any, on(w))))
s.tap('1'); time.sleep(.15); ok('keys after F5', digit(w) == FONT[1]); s.tap('Escape'); r = p.end(); ok('Esc ends with 0', r[0] == 0 and r[2], r)
p, w = play(KEYS); s.ask_close(w); r = p.end(); ok('close button ends with 0', r[0] == 0 and r[2], r)
for label, r_ in (('waiting for a key', KEYS), ('with sound', BEEP)):
    p, w = play(r_); p.type(b'\x03'); r = p.end(); ok(f'Ctrl+C, {label}: ends, terminal restored, no window', r[0] != 'still running' and r[2] and not s.windows(), (r, p.read()[-120:]))
for prof in ((), ('vip',), ('chip48',)):
    p, w = play(TIMER, *prof); last = on(w)[0][0]; t = []; end = time.time()+8.5
    while time.time() < end:
        v = on(w)[0][0]
        if v != last: t.append(time.time()); last = v
        time.sleep(.004)
    n = (t[-1]-t[0])/(len(t)-1) if len(t) > 2 else 0; ok(f'timer 60 Hz {prof}', .98 < n < 1.05, f'{n:.4f} s for 60 ticks and the loop'); s.tap('Escape'); p.end()
p, w = play(BEEP, name='beep'); time.sleep(1.5); s.tap('Escape'); r = p.end(); d = (W/'beep.pcm').read_bytes() if (W/'beep.pcm').exists() else b''
v = struct.unpack(f'<{len(d)//4*2}h', d[:len(d)//4*4])[::2]; loud = [i for i, x in enumerate(v) if abs(x) > 500]
if NOAUDIO: ok('build without audio: runs, no sound', r[0] == 0 and not loud, (r, len(d)))
else:
    tone = [x for x in v if abs(x) > 500]; secs = len(tone)/48000; up = sum(a <= 0 < b for a, b in zip(tone, tone[1:]))
    ok('ST=30 gives half a second of 440 Hz', .45 < secs < .6 and 430 < up/max(secs, .01) < 450, f'{secs:.3f} s {up/max(secs,.01):.1f} Hz samples {len(v)}')
seen = []
for _ in range(3): p, w = play(RAND); time.sleep(.2); seen.append(str(on(w)[:8])); s.tap('Escape'); p.end()
ok('another random seed at each start', len(set(seen)) == 3)
for r_, up, down in (('PONG', '1', 'q'),):
    p, w = play(str(ROOT/'emu/roms/c8games'/r_)); time.sleep(1.5)
    def paddle(): g = on(w); c = max(range(6), key=lambda x: sum(g[y][x] for y in range(32))); return min((y for y in range(32) if g[y][c]), default=None)
    a = paddle(); s.key(up, 1); tr = []
    for _ in range(3): time.sleep(.04); tr.append(paddle())
    s.key(up, 0); b = paddle(); s.tap(down, .6); c = paddle(); print(tr); ok(f'{r_}: the paddle goes up and down', b < a and c > b, (a, b, c)); s.tap('Escape'); p.end()
for label, act in (('a key', b'k'), ('30 seconds', None)):
    p = Program(s, [SIGMA, APP, 'padtest'], W/'pad.pcm'); time.sleep(1.2)
    if act: p.type(act)
    t = time.time(); r = p.end(35); o = p.read(); n = o.count('\n'); ok(f'padtest ends by {label}', r[0] == 0 and r[2] and ('no pad' in o or 'mapped=' in o) and (r[1] < 1 if act else 27 < r[1] < 31), (r, n, o[:40]))
s.close(); print('failed', bad); sys.exit(bool(bad))
