"""python evolve.py SIGMA OUTDIR STEPS SEED [SEED ...], from the repository root."""
import shutil, subprocess, sys, zlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
sigma, out, steps = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), sys.argv[3]
here = Path(__file__).resolve().parent.as_posix()
rom = Path('emu/roms/Arduboy/Omega Monsters - Pocket Pet.arduboy')
save = b'ARDUBOY FX SAVE1' + bytes.fromhex('90ff0000f0ff0000dff991a801000000ff0f0000' '0008500000003b000000') + b'\xff' * 4086
def go(seed):
    f = out / f'seed{seed}'; shutil.rmtree(f, ignore_errors=True); f.mkdir(parents=True)
    shutil.copy(rom, f / 'game.arduboy'); (f / 'game.fxs').write_bytes(save); text = []
    for word in (f'{steps} {seed} EVOLVE', 'AGAIN'):
        p = subprocess.run([str(sigma), '-e', f'INCLUDE {here}/evolve.fs S" {(f / "game.arduboy").as_posix()}" {word} BYE'], capture_output=True, text=True, encoding='utf-8', errors='replace')
        (f / f'{word.split()[-1]}.txt').write_text(p.stdout + p.stderr, encoding='utf-8')
        for l in p.stdout.splitlines():
            text.append(f'{l.split()[1]} picture {zlib.crc32(bytes.fromhex(l.split()[2])):08x}' if l.startswith('SHOT') else l)
        text.append(f'exit {p.returncode} {p.stderr[-200:]} save {zlib.crc32((f / "game.fxs").read_bytes()):08x}')
    return seed, text
with ThreadPoolExecutor(6) as e:
    for seed, text in e.map(go, [int(s) for s in sys.argv[4:]]): print('seed', seed, *text, sep='\n  ', flush=True)
