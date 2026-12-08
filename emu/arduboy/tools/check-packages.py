"""Play real FX games and .arduboy packages without a window, to compare operating systems.

From the repository root, with a fast build of Sigma:
  python emu/arduboy/tools/check-packages.py SIGMA [FILE ...]
Without files: the FX games and packages under emu/roms (not in Git). Each is copied to a new folder with a
Japanese name, played for 30 virtual seconds with the same buttons, saved as at a normal end, and loaded again.
PASS: the game did not stop, and EEPROM and FX memory are the same after loading again. Compare the lines yourself:
the line of a game is the same on every system, except for the speed at its end. Four games run at a time.
"""
import hashlib, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.stdout.reconfigure(encoding='utf-8')
sigma = os.path.abspath(sys.argv[1])
roms = Path('emu/roms')
files = [Path(f) for f in sys.argv[2:]] or sorted(roms.glob('NoIntroArduboy/*(FX Only).zip')) + sorted(roms.glob('Arduboy/*.arduboy'))
PLAY = r'''INCLUDE emu/arduboy/arduboy.fs DECIMAL REQUIRE-EXTENSION ALSO ARDUBOY ALSO EXTENSION
: CK-STEPS 60 0 DO I 3 MOD 0= IF I 3 / 3 MOD CASE 0 OF 16 ENDOF 1 OF 32 ENDOF 8 SWAP ENDCASE ELSE 0 THEN
 AB-BUTTONS! 8000000 AB-RUN-CYCLES DROP LOOP ;
: CK-SAVED ( -- crc ) 0 AB@STATE-EEPROM 1024 CRC32 AB@FX-MEM @ IF AB@FX-MEM @ AB@FX-SIZE CRC32 THEN ;
: CK-PLAY 2DUP AB@PLAY-LOAD UTIME DROP CK-STEPS UTIME DROP SWAP -
 ." CHECK cycles=" AB-CYCLES@ . ." screen=" 0 AB-FRAMEBUFFER CRC32 . ." memory=" 0 AB@STATE-DATA 2816 CRC32 .
 ." fx=" AB@FX-MEM @ IF 0 AB@FX-MEM @ AB@FX-SIZE CRC32 . ELSE ." none " THEN ." us=" . CR
 AB@PLAY-SAVE CK-SAVED >R AB@PLAY-LOAD CK-SAVED R> = IF ." CHECK again" ELSE ." CHECK the save differs" THEN CR ;
'''


def check(temp, number, source):
    folder = Path(temp) / f'ゲーム {number}'
    folder.mkdir()
    game = folder / source.name
    game.write_bytes(source.read_bytes())
    script = Path(temp) / f'play{number}.fs'
    script.write_text(PLAY + f'S" {game.as_posix()}" CK-PLAY BYE\n', encoding='utf-8', newline='\n')
    p = subprocess.run([sigma, str(script)], capture_output=True, text=True, encoding='utf-8', errors='replace')
    line = next((l for l in p.stdout.splitlines() if l.startswith('CHECK cycles')), '')
    good = p.returncode == 0 and bool(line) and 'CHECK again' in p.stdout and game.read_bytes() == source.read_bytes()
    us = re.search(r'us=(\d+)', line)
    saves = [f'{f.suffix}:{f.stat().st_size}:{hashlib.sha256(f.read_bytes()).hexdigest()[:8]}' for f in sorted(folder.iterdir()) if f != game]
    text = f"{'PASS' if good else 'FAIL'} {source.name} {line[6:].split(' us=')[0]} saves={saves} | {3e9 / int(us[1]) if us else 0:.1f}%"
    return good, text if good else f'{text}\n{p.returncode} {p.stdout[-600:]} {p.stderr[-600:]}'


failures = 0
with tempfile.TemporaryDirectory(prefix='arduboy-') as temp, ThreadPoolExecutor(4) as pool:
    for good, text in pool.map(lambda job: check(temp, *job), enumerate(files)):
        failures += not good
        print(text, flush=True)
print('games', len(files), 'failed', failures)
sys.exit(1 if failures or not files else 0)
