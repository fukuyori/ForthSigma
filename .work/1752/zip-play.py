"""1757: the programs of the released ZIP, started from a folder of games. Usage: zip-play.py UNPACKED PLAY FAKE (FAKE/pacat keeps the sound)"""
import array, os, sys, time; from pathlib import Path
R = Path(__file__).resolve().parents[2]; sys.path.insert(0, str(R/'.work/1721')); from xplay import Screen, Program
S = str(next(Path(sys.argv[1]).glob('sigma-*-x86_64'))/'sigma'); os.chdir(sys.argv[2])
s = Screen()
for name, args, keys in (('arduboy', ['emu/arduboy/arduboy.fs', 'omega.arduboy'], ('z', 'x', 'z', 'Right')), ('chip8', ['emu/chip8/chip8.fs', 'own.ch8'], ()), ('logo', ['emu/logo/logo.fs', str(Path(S).parent/'include/emu/logo/examples/spiral.lg')], ())):
    pcm = Path(sys.argv[2])/f'{name}.pcm'; p = Program(s, [S, *args], pcm, cwd=sys.argv[2], env={'PATH': sys.argv[3]+':/usr/bin:/bin'}); w = s.wait(30); time.sleep(12 if keys else 3); a = s.shot(w)
    for k in keys: s.tap(k, .5); time.sleep(1.5)
    b = s.shot(w); s.tap('Escape'); r = p.end(20); v = array.array('h')
    if pcm.exists(): v.frombytes(pcm.read_bytes()[:pcm.stat().st_size//2*2])
    print(name, 'colours', [len(set(x[i:i+4] for i in range(0, len(x), 4))) for x in b if isinstance(x, bytes)], 'changes', a != b, 'end', r, 'loud', sum(abs(x) > 500 for x in v), p.read()[-150:])
s.close()
