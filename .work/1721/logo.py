"""1723: LOGO with a real window, from source and from a saved executable. Usage: logo.py SIGMA"""
import os, subprocess, sys, time; from pathlib import Path
from PIL import Image
sys.path.insert(0, str(Path(__file__).parent)); from xplay import Screen, Program, ROOT
SIGMA = str(Path(sys.argv[1]).resolve()); W = ROOT/'.work/1721/logo'; W.mkdir(exist_ok=True); bad = 0
def ok(n, c, more=''):
    global bad; bad += not c; print('PASS' if c else 'FAIL', n, more, flush=True)
def save(name, options=()):
    f = W/name; f.unlink(missing_ok=True)
    r = subprocess.run([SIGMA, *options, 'emu/logo/logo.fs', '-e', f"ALSO LOGO ' LOGO-MAIN APP-ENTRY! PREVIOUS SAVESYS {f} BYE"], cwd=ROOT, capture_output=True, text=True); assert f.exists(), r.stdout+r.stderr; return [str(f)]
SRC = [SIGMA, 'emu/logo/logo.fs']; EXE = save('logo-app'); SMALL = save('logo-small', ('-m', '8M', '-l', '16k')); s = Screen()
def png(lg, name):
    f = W/f'{name}.png'; r = subprocess.run([*SRC, '-e', f'ALSO LOGO S" {lg}" LOGO-HEADLESS PREVIOUS ALSO TURTLE S" {f}" TURTLE-SAVE-PNG TURTLE-DISPOSE BYE'], cwd=ROOT, capture_output=True, text=True)
    assert r.returncode == 0, r.stdout+r.stderr; return Image.open(f).convert('RGB')
def shot(w): a, b, d = s.shot(w); return Image.frombuffer('RGB', (a, b), d, 'raw', 'BGRX', 0, 1)
def same(win, img):  # every canvas pixel at the middle of its cell; bars around it allowed
    slack = (0,) if (win.width, win.height) == (640, 480) else (0, -1, 1); k = min(win.width/img.width, win.height/img.height)
    for scale in (k, int(k)):
        ox, oy = (win.width-img.width*scale)/2, (win.height-img.height*scale)/2
        if scale and all(any(win.getpixel((min(win.width-1, int(ox+(x+.5)*scale)+i), min(win.height-1, int(oy+(y+.5)*scale)+j))) == img.getpixel((x, y)) for i in slack for j in slack) for y in range(img.height) for x in range(img.width)): return True
    return False
def start(cmd, lg): p = Program(s, [*cmd, str(lg)], W/'x.pcm'); return p, s.wait()
def lg(name, text): f = W/f'{name}.lg'; f.write_text(text, encoding='utf-8'); return f
for e in 'square edges colours branches spiral values'.split():
    f = lg(e, (ROOT/f'emu/logo/examples/{e}.lg').read_text(encoding='utf-8')+'\nHT\n'); img = png(f, e)
    for label, cmd in (('source', SRC), ('saved', EXE)):
        p, w = start(cmd, f); end = time.time()+20
        while not (good := same(shot(w), img)) and time.time() < end: time.sleep(.3)
        size = s.size(w); s.tap('Escape'); r = p.end(); ok(f'{e}, {label}: the window shows the canvas, Esc ends with 0', good and r[0] == 0 and r[2], (size, r, p.read()[-200:] if r[0] else ''))
f = W/'square.lg'; p, w = start(SRC, f); s.ask_close(w); r = p.end(); ok('close button ends with 0', r[0] == 0 and r[2], r)
f = W/'colours.lg'; img = Image.open(W/'colours.png').convert('RGB'); p, w = start(SRC, f); time.sleep(1)
from xplay import X
X.XResizeWindow(s.d, w, 1000, 700); X.XSync(s.d, 0); time.sleep(.8); shot(w).save(W/'resized.png'); ok('the drawing stays after resizing', same(shot(w), img), s.size(w)); s.tap('Escape'); p.end()
long = lg('long', 'REPEAT 1000000 [FD 1 RT 1]\n'); busy = lg('busy', 'SETSPEED 0\nMAKE "X 0\nREPEAT 1000000000 [MAKE "X :X + 1]\n')
for n, f in (('drawing', long), ):
    for label, act in (('Esc', lambda: s.tap('Escape')), ('close', lambda: s.ask_close(w)), ('Ctrl+C', lambda: p.type(b'\x03'))):
        p, w = start(SRC, f); time.sleep(.5); act(); r = p.end(); ok(f'{label} while {n}', r[0] == (1 if label == 'Ctrl+C' else 0) and r[2] and not s.windows(), (r, p.read()[-100:] if r[0] else ''))
p = Program(s, [*SRC, str(busy)], W/'x.pcm'); time.sleep(2); had = bool(s.windows())
if had: s.wait(); s.tap('Escape')
else: p.type(b'\x1b')
r = p.end(); ok('Esc while only calculating', r[0] == 0 and r[2], ('window' if had else 'no window', r))
f = lg('speed', 'SETSPEED 50 REPEAT 60 [FD 1]\nSETPC 4 SETPENSIZE 60 SETSPEED 0 FD 1\n'); p, w = start(SRC, f); t = p.start
def red(): return sum(c[0] > 150 and c[1] < 90 and c[2] < 90 for c in shot(w).get_flattened_data()) if hasattr(Image.Image, 'get_flattened_data') else sum(c[0] > 150 and c[1] < 90 and c[2] < 90 for c in shot(w).getdata())
while red() < 1000 and time.time() < t+15: time.sleep(.05)
ok('SETSPEED 50: 60 steps take 3 seconds', 3 <= time.time()-t < 4.5, f'{time.time()-t:.2f} s with the start'); s.tap('Escape'); p.end()
f = lg('label', 'HT PU SETXY -250 100 LABEL "日本語のかめ LABEL "ABC\nSETXY -250 0 SETPC 6 LABEL "漢字とカナ、ｶﾅ。\nSETXY -250 -100 SETPC 2 LABEL "Ünï😀\n'.replace('LABEL "ABC\n', '\n')); img = png(f, 'label'); p, w = start(SRC, f); time.sleep(.5); ok('Japanese LABEL: window as canvas', same(shot(w), img)); s.tap('Escape'); p.end()
FONT = ['-e', 'REQUIRE-GRAPHICS ALSO GRAPHICS S" Noto Sans CJK JP" 32 SYSTEM-FONT PREVIOUS']
p = Program(s, [SIGMA, *FONT, 'emu/logo/logo.fs', str(W/'label.lg')], W/'x.pcm'); w = s.wait(); time.sleep(1); shot(w).save(W/'font.png'); s.tap('Escape'); r = p.end(); ok('LABEL with a Japanese system font (look at font.png)', r[0] == 0, (r, p.read()[-200:]))
for label, cmd in (('source', SRC), ('saved', EXE)):
    out = W/f'emit-{label}.fs'; out.unlink(missing_ok=True); f = W/'branches.lg'; p = Program(s, [*cmd, '--emit-forth', str(out), str(f)], W/'x.pcm'); w = s.wait(); time.sleep(.7); good = same(shot(w), Image.open(W/'branches.png').convert('RGB')); s.tap('Escape'); r = p.end()
    ok(f'--emit-forth, {label}: file written and program shown', good and r[0] == 0 and out.stat().st_size > 100, (r, out.stat().st_size))
ok('both emitted files are the same', (W/'emit-source.fs').read_bytes() == (W/'emit-saved.fs').read_bytes())
for label, out in (('full disk', '/dev/full'), ('no folder', str(W/'none/x.fs')), ('no permission', '/proc/version')):
    p = Program(s, [*SRC, '--emit-forth', out, str(W/'square.lg')], W/'x.pcm'); r = p.end(); ok(f'--emit-forth, {label}: error and 1', r[0] == 1 and r[2] and not s.windows(), (r, p.read()[-160:]))
rec = 'TO SUM :N\n IFELSE :N = 0 [OUTPUT 0] [OUTPUT :N + SUM :N - 1]\nEND\nHT SETSPEED 0\nIF (SUM %d) = %d [SETPC 4 SETPENSIZE 60 FD 1]\n'
for label, cmd in (('source', SRC), ('saved', EXE), ('saved with -m 8M -l 16k', SMALL)):
    best = None
    for n in (10, 100, 500, 1000, 2000, 5000, 20000, 1000000):
        p = Program(s, [*cmd, str(lg('rec', rec % (n, n*(n+1)//2)))], W/'x.pcm'); t = time.time(); r = None
        good = False
        while time.time() < t+20 and not good:
            if os.waitid(os.P_PID, p.pid, os.WEXITED | os.WNOHANG | os.WNOWAIT): break
            if s.windows():
                w = s.windows()[0][0]
                try: good = red() > 1000
                except TypeError: pass
            time.sleep(.02)
        if good: s.wait(); s.tap('Escape'); r = p.end(); best = n; last = (n, good, r)
        else: r = p.end(1); last = (n, r, ' '.join(p.read().split())[-170:])
        if r[0] != 0: break
    ok(f'deep recursion, {label}: right up to {best}, then an error', best is not None and best >= 100 and r[0] == 1 and r[2], last)
s.close(); print('failed', bad); sys.exit(bool(bad))
