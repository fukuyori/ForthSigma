"""1719: real host failures while loading FX data (strace), and long paths. Usage: inject.py SIGMA"""
import os, re, shutil, subprocess, sys
from pathlib import Path
ROOT = Path.cwd(); SIGMA = str(Path(sys.argv[1]).resolve()); W = ROOT/'.work/arduboy/1719/w'
shutil.rmtree(W, ignore_errors=True); W.mkdir(parents=True)
HEX = (ROOT/'.work/arduboy/tests/sum.hex').read_bytes()
FS = '''INCLUDE emu/arduboy/arduboy.fs ALSO ARDUBOY DECIMAL
CREATE P 9000 ALLOT VARIABLE N
: GETPATH S" %s" R/O OPEN-FILE THROW >R P 9000 R@ READ-FILE THROW N ! R> CLOSE-FILE THROW ;
: LOAD P N @ AB@PLAY-LOAD ;
: GO GETPATH DEPTH >R ['] LOAD CATCH ." CODE=" . ." CHIP=" AB@FX-MEM @ 0<> . ." FID=" AB@FXLOAD-FID @ . ." LEAK=" DEPTH R> - . CR ;
GO S" .work/arduboy/tests/sum.hex" P SWAP DUP N ! MOVE ." THEN " ' LOAD CATCH . CR BYE
'''
def run(path, trace=()):
    (W/'path').write_bytes(os.fsencode(str(path))); (W/'go.fs').write_text(FS % (W/'path'))
    r = subprocess.run([*trace, SIGMA, str(W/'go.fs')], capture_output=True, timeout=120)
    return r.returncode, r.stdout.decode(errors='replace') + r.stderr.decode(errors='replace')
def short(o): return ' | '.join(re.sub(r'file="[^"]*/', 'file=".../', l)[:230] for l in o.splitlines() if 'WARNING' not in l)
def game(d, names):
    d.mkdir(parents=True); (d/'g.hex').write_bytes(HEX)
    for n in names: (d/n).write_bytes(b'\x05'*300)
    return d/'g.hex'
for names, victim in ((['g.bin'], 'g.bin'), (['g-fx.bin'], 'g-fx.bin'), (['fxdata.bin', 'fxsave.bin'], 'fxdata.bin'), (['fxdata.bin', 'fxsave.bin'], 'fxsave.bin')):
    d = W/victim.replace('.', '_'); g = game(d, names)
    print('==', victim, 'no failure:', short(run(g)[1]))
    for calls, err in (('openat,open', 'EACCES'), ('openat,open', 'EMFILE'), ('read,pread64,readv,preadv', 'EIO'), ('close', 'EIO')):
        log = W/'strace'
        rc, o = run(g, ['strace', '-f', '-o', str(log), '-P', str(d/victim), '-e', f'trace={calls}', '-e', f'inject={calls}:error={err}'])
        print(f'{victim} {calls.split(",")[0]} {err}: rc {rc} injected {log.read_text().count("INJECTED")} |', short(o))
print('== long paths')
for total in (1000, 4000, 4080, 4085, 4086, 4087, 4088, 4090, 4091, 4092, 4094, 4095, 4096, 4097, 4200, 8000):
    # directories of at most 200 bytes, made one by one so that no call gets a long path
    top = W/f'L{total}'; top.mkdir(); left = total - len(os.fsencode(str(top))) - len('/g.hex'); parts = []
    while left > 0:
        k = min(left, 201)
        if 0 < left - k < 2: k -= 2
        parts.append('d'*(k-1)); left -= k
    here = os.getcwd(); os.chdir(top)
    for p in parts: os.mkdir(p); os.chdir(p)
    Path('g.hex').write_bytes(HEX); Path('fxdata.bin').write_bytes(b'\5'*300); os.chdir(here)
    path = '/'.join([str(top), *parts, 'g.hex']); assert len(path) == total
    rc, o = run(path); print(total, 'rc', rc, re.sub('d{20,}', 'd..', short(o))[:330])
