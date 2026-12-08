"""1718: ArduGolf (FX) in a window: start a hole, hit the ball, sound. Usage: golf.py SIGMA"""
import array, sys, time; from pathlib import Path
src = (Path(__file__).parent/'window.py').read_text(); exec(src[:src.index('s = Screen()')]); s = Screen(); f = next((D/'golf').glob('*.hex'))
eep = f.with_suffix('.eep'); before = eep.read_bytes() if eep.exists() else None
p = Program(s, [SIGMA, 'emu/arduboy/arduboy.fs', str(f)], D/'golf.pcm'); w = s.wait(30); time.sleep(20)
for i, k in enumerate('z z x z z z x z z z z z'.split()): s.tap(k, 1 if i < 3 else 2.5); time.sleep(4); png(D/f'hit-{i}.png', s.shot(w))
s.tap('Escape'); r = p.end(20); ok('Esc ends with 0', r[0] == 0 and r[2], r); v = array.array('h'); v.frombytes((D/'golf.pcm').read_bytes())
ok('sound', sum(abs(x) > 500 for x in v) > 480, (min(v), max(v), sum(x != 0 for x in v))); print('eep kept', eep.read_bytes() == before); s.close(); sys.exit(bool(bad))
