"""Prepare environment tests and output-path-only copies of LOGO regressions.

Run from the repository root. All generated files stay in .work/arduboy/1484.
The original CHIP-8/LOGO files are read only; preserve their first hash manifest.
No Git command, compiler, native emulator, network, or speed measurement is used.
"""
from pathlib import Path
import hashlib
import json

out = Path('.work/arduboy/1484')
out.mkdir(parents=True, exist_ok=True)
files = list(Path('emu/logo').rglob('*')) + list(Path('emu/chip8').rglob('*'))
baseline = out / 'regression-hashes-before.json'
if not baseline.exists():
    baseline.write_text(json.dumps({str(p): hashlib.sha256(p.read_bytes()).hexdigest()
                                    for p in files if p.is_file()}, indent=2) + '\n',
                        encoding='utf-8', newline='\n')
for name in ['test-logo', 'test-savesys']:
    text = Path('emu/logo/' + name + '.fs').read_text(encoding='utf-8-sig')
    text = text.replace('.work/1479', '.work/arduboy/1484/logo')
    text = text.replace('.work\\1479', '.work\\arduboy\\1484\\logo')
    text = text.replace('emu/logo/test-savesys.fs', '.work/arduboy/1484/test-savesys.fs')
    (out / (name + '.fs')).write_text(text, encoding='utf-8', newline='\n')
text = Path('emu/arduboy/arduboy.fs').read_text(encoding='utf-8')
text = text.replace('INCLUDE emu/arduboy/cpu.fs', '$14D NEGATE THROW')
(out / 'load-failure.fs').write_text(text, encoding='utf-8', newline='\n')
common = '''DECIMAL
VOCABULARY ABTEST
ALSO ABTEST DEFINITIONS
VARIABLE ABTEST-CURRENT GET-CURRENT ABTEST-CURRENT !
CREATE ABTEST-ORDER 32 CELLS ALLOT VARIABLE ABTEST-N
GET-ORDER DUP ABTEST-N !
: ABTEST-SAVE 0 ?DO ABTEST-ORDER I CELLS + ! LOOP ; ABTEST-SAVE
: ABTEST-CHECK ( flag -- ) 0= IF -4399 THROW THEN ;
: ABTEST-ENV
 BASE @ 16 = ABTEST-CHECK GET-CURRENT ABTEST-CURRENT @ = ABTEST-CHECK
 GET-ORDER DUP ABTEST-N @ = ABTEST-CHECK
 0 ?DO ABTEST-ORDER I CELLS + @ = ABTEST-CHECK LOOP ;
HEX
'''
cases = {
    'env-success': '''INCLUDE emu/arduboy/arduboy.fs
ABTEST-ENV DEPTH 0= ABTEST-CHECK
.( passed environment success restoration ) CR BYE
''',
    'env-collision': ''': AB-RESET ;
: ABTEST-LOAD S" emu/arduboy/arduboy.fs" INCLUDED ;
' ABTEST-LOAD CATCH $10CC NEGATE = ABTEST-CHECK
ABTEST-ENV S" ARDUBOY" FIND-NAME 0= ABTEST-CHECK
DEPTH 0= ABTEST-CHECK
.( passed environment collision restoration ) CR BYE
''',
    'env-failure': ''': ABTEST-LOAD S" .work/arduboy/1484/load-failure.fs" INCLUDED ;
' ABTEST-LOAD CATCH $14D NEGATE = ABTEST-CHECK
ABTEST-ENV DEPTH 0= ABTEST-CHECK
.( passed environment exception restoration ) CR BYE
''',
}
for name, text in cases.items():
    (out / (name + '.fs')).write_text(common + text, encoding='utf-8', newline='\n')
print('prepared environment checks=3; LOGO copies=2; originals unchanged')
