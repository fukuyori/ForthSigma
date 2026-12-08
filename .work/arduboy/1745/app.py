"""1749: the stand-alone player in a window: starts, plays with sound, ends."""
import array, sys, time; from pathlib import Path
R = Path(__file__).resolve().parents[3]; sys.path.insert(0, str(R/'.work/1721')); from xplay import Screen, Program
s = Screen(); p = Program(s, [str(R/'.work/arduboy/app/arduboy'), str(R/'.work/arduboy/1718/win/omega.arduboy')], R/'.work/arduboy/1745/app.pcm'); w = s.wait(30); time.sleep(15); a = s.shot(w)
for k in ('z', 'x', 'z', 'Right'): s.tap(k, .5); time.sleep(1.5)
b = s.shot(w); s.tap('Escape'); r = p.end(20); v = array.array('h'); v.frombytes((R/'.work/arduboy/1745/app.pcm').read_bytes()); print('picture changes', a != b, 'end', r, 'loud samples', sum(abs(x) > 500 for x in v), p.read()[-200:]); s.close()
