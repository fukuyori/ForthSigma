"""1718: one .arduboy game and one FX game (HEX and data files) in a window on Linux: picture, keys, sound, save, end. Usage: window.py SIGMA"""
import struct, sys, time, zlib; from pathlib import Path
ROOT = Path(__file__).resolve().parents[3]; sys.path.insert(0, str(ROOT/'.work/1721')); from xplay import Screen, Program
SIGMA = str(Path(sys.argv[1]).resolve()); D = ROOT/'.work/arduboy/1718/win'; bad = 0
def ok(n, c, more=''):
    global bad; bad += not c; print('PASS' if c else 'FAIL', n, more, flush=True)
def png(path, shot):
    a, b, d = shot; rows = b''.join(b'\0'+bytes(v for x in range(a) for v in (d[(y*a+x)*4+2], d[(y*a+x)*4+1], d[(y*a+x)*4])) for y in range(b))
    c = lambda t, v: struct.pack('>I', len(v))+t+v+struct.pack('>I', zlib.crc32(t+v)); path.write_bytes(b'\x89PNG\r\n\x1a\n'+c(b'IHDR', struct.pack('>IIBBBBB', a, b, 8, 2, 0, 0, 0))+c(b'IDAT', zlib.compress(rows))+c(b'IEND', b''))
s = Screen()
for name, f in (('omega', D/'omega.arduboy'), ('golf', next((D/'golf').glob('*.hex')))):
    src = {p: zlib.crc32(p.read_bytes()) for p in f.parent.iterdir() if p.is_file() and p.suffix not in ('.eep', '.fxs', '.bak', '.png', '.pcm')}
    p = Program(s, [SIGMA, 'emu/arduboy/arduboy.fs', str(f)], D/f'{name}.pcm'); w = s.wait(30); time.sleep(25); png(D/f'{name}-0.png', s.shot(w)); seen = {zlib.crc32(s.shot(w)[2])}
    for i, k in enumerate(('z', 'x', 'z', 'Right', 'x', 'Down', 'z', 'Left', 'Up', 'x', 'z', 'Right')): s.tap(k, .8); time.sleep(2.5); seen.add(zlib.crc32(s.shot(w)[2])); png(D/f'{name}-{i+1}.png', s.shot(w))
    ok(f'{name}: the picture changes', len(seen) > 3, f'{len(seen)} pictures of 13, window {s.size(w)}')
    s.tap('Escape'); r = p.end(20); ok(f'{name}: Esc ends with 0', r[0] == 0 and r[2], (r, p.read()[-200:]))
    d = (D/f'{name}.pcm').read_bytes(); v = struct.unpack(f'<{len(d)//2}h', d[:len(d)//2*2]); name == 'golf' or ok(f'{name}: sound', sum(abs(x) > 500 for x in v) > 4800, f'{len(v)} samples, {sum(abs(x) > 500 for x in v)} loud')
    ok(f'{name}: the game files are unchanged', all(zlib.crc32(q.read_bytes()) == c for q, c in src.items())); print('saves', [(q.name, q.stat().st_size) for q in f.parent.iterdir() if q.suffix in ('.eep', '.fxs', '.bak')])
s.close(); print('failed', bad); sys.exit(bool(bad))
