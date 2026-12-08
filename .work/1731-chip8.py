"""1731: CHIP-8 file load and 300 ticks with an own program (no game ROM). Usage: 1731-chip8.py SIGMA"""
import hashlib, struct, subprocess, sys; from pathlib import Path
# V0, V1 = position; draws the digit V2, moves, waits for the delay timer, calls a subroutine, BCD and register store
P = [0x6000, 0x6100, 0x6200, 0xF229, 0xD015, 0x7005, 0x7103, 0x7201, 0x630F, 0x8232, 0x6402, 0xF415, 0xF407, 0x3400, 0x1218, 0x2222, 0x1206, 0xA300, 0xF233, 0xA310, 0xF255, 0xA310, 0xF265, 0x00EE]
rom = Path('.work/1731.ch8'); rom.write_bytes(b''.join(struct.pack('>H', w) for w in P))
t = Path('emu/chip8/test-chip8.fs').read_text(encoding='utf-8'); cut = t.index("CH8-TEST-EXTRA\nCH8-TEST-CPU")
f = Path('.work/1731-chip8.fs'); f.write_text(t[:cut]+': T S" .work/1731.ch8" CH8-LOAD 300 CH8-TICKS CH8-DUMP ; T DEPTH . BYE\n', encoding='utf-8')
r = subprocess.run([sys.argv[1], str(f)], capture_output=True, text=True, encoding='utf-8'); o = '\n'.join(l.rstrip() for l in r.stdout.splitlines()[-33:]); print(o, r.stderr[-300:]); print('rc', r.returncode, 'sha256', hashlib.sha256(o.encode()).hexdigest())
