#!/usr/bin/env python3
"""Run public NES test ROMs in emu/nes/nes.fs (the ROMs are not in this repository).
From the repository root: python3 emu/nes/tests/test_roms.py SIGMA FOLDER OUT [name-part ...]
FOLDER is searched for .nes files; OUT receives one PNG of the last picture of each ROM and results.txt.
A ROM that writes the result at $6000 (status, then $DE $B0 $61, then text at $6004) ends when the status is below $80;
status $81 asks for the reset button, which is pressed after 10 pictures. Other ROMs run for a fixed number of pictures
(runframes of test_roms.xml in FOLDER if it is there, at least 600, else 1800; at least FRAMES of the environment), and their result is read from the picture.
"""
import os, re, subprocess, sys, xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from os import cpu_count
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from compare_rom import png  # noqa: E402

FORTH = r'''
: ST ( -- addr ) RAM $6000 + ;
: SIG? ( -- f ) ST 1+ C@ $DE = ST 2 + C@ $B0 = AND ST 3 + C@ $61 = AND ;
: SHOW-TEXT ( -- ) ST 4 + 1000 0 DO DUP I + C@ ?DUP 0= IF LEAVE THEN DUP 10 = IF DROP [CHAR] | THEN EMIT LOOP DROP ;
CREATE DOTS 61440 ALLOT
: SAVE-PICTURE ( c-addr u -- ) 61440 0 DO PICTURE I + C@ COLORS + C@ DOTS I + C! LOOP
 W/O CREATE-FILE THROW >R DOTS 61440 R@ WRITE-FILE THROW R> CLOSE-FILE THROW ;
: GO ( pictures -- ) 0 { asked } 0 DO RUN-PICTURE
  SIG? IF ST C@ DUP $81 = IF DROP asked 1+ TO asked asked 10 = IF NES-RESET 0 TO asked THEN
   ELSE $80 < IF ." status " ST C@ . ." text " SHOW-TEXT CR UNLOOP EXIT THEN THEN THEN LOOP
  SIG? IF ." running " ST C@ . ." text " SHOW-TEXT CR ELSE ." picture" CR THEN ;
'''


def main():
    sigma, folder, out = str(Path(sys.argv[1]).resolve()), Path(sys.argv[2]).resolve(), Path(sys.argv[3]).resolve()
    parts = sys.argv[4:]; out.mkdir(parents=True, exist_ok=True)
    frames = {}
    if (folder / 'test_roms.xml').exists():
        for t in ET.parse(folder / 'test_roms.xml').getroot():
            frames[t.get('filename')] = int(t.get('runframes') or 0)
    roms = sorted(p for p in folder.rglob('*') if p.is_file() and p.suffix.lower() == '.nes' and (not parts or any(x in str(p) for x in parts)))

    def run(rom):
        rel = rom.relative_to(folder).as_posix(); name = re.sub(r'[^\w.-]', '_', rel); raw = out / (name + '.raw')
        n = max(frames[rel], 600) if rel in frames else 1800; n = max(n, int(os.environ.get('FRAMES', 0)))
        try:
            r = subprocess.run([sigma, 'emu/nes/nes.fs', '-e', 'ALSO NES-PPU ALSO M6502 ALSO NES DEFINITIONS DECIMAL', *sum((['-e', l] for l in FORTH.strip().splitlines()), []),
                                '-e', f'S" {rom}" LOAD-NES', '-e', f": TRY {n} ['] GO CATCH ?DUP IF .\" stopped \" . THEN S\" {raw}\" SAVE-PICTURE ;", '-e', 'TRY BYE'],
                               capture_output=True, text=True, timeout=600, stdin=subprocess.DEVNULL)
            text = (r.stdout.strip().splitlines() or [r.stderr.strip()[-200:] or 'no output'])[-1]
        except subprocess.TimeoutExpired: text = 'timeout'
        if raw.exists(): png(out / (name + '.png'), raw.read_bytes()); raw.unlink()
        return rel, text
    with ThreadPoolExecutor(cpu_count()) as pool: results = list(pool.map(run, roms))
    lines = [f'{rel}\t{text}' for rel, text in results]
    (out / 'results.txt').write_text('\n'.join(lines) + '\n')
    print('\n'.join(lines))


if __name__ == '__main__': main()
