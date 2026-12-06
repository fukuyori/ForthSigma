# Save the screen at several times while pressing buttons.
# Usage: python3 timeline.py OUTDIR ROM "t:mask,t:mask,..." "t1,t2,..."   (times in virtual seconds; run from repo root)
# mask bits: 1 Up 2 Down 4 Left 8 Right 16 A 32 B
import sys, subprocess
from pathlib import Path
from PIL import Image, ImageDraw
out = Path(sys.argv[1]).resolve(); rom = sys.argv[2]
events = [(float(t), int(m)) for t, m in (e.split(':') for e in sys.argv[3].split(',') if e)]
shots = [float(t) for t in sys.argv[4].split(',')]
out.mkdir(parents=True, exist_ok=True)
sigma = Path('.work/arduboy/1487/sigma-u8-native/bin/sigma').resolve()
C = 16000000
steps = sorted([(t, 0, m) for t, m in events] + [(t, 1, None) for t in shots])
lines = ['INCLUDE emu/arduboy/tools/game-runner.fs', f'S" {rom}" AB-LOAD']
for t, kind, m in steps:
    lines.append(f'{int(t * C)} AB@GAME-TO')
    if kind == 0: lines.append(f'{m} AB-BUTTONS!')
    else: lines.append(f'S" {out}/{t:06.2f}.raw" AB@GAME-SAVE')
lines.append('AB@GAME-RESULT BYE')
(out / 'run.fs').write_text('\n'.join(lines) + '\n')
p = subprocess.run([str(sigma), str(out / 'run.fs')], capture_output=True)
(out / 'log.txt').write_bytes(p.stdout + p.stderr)
print(p.stdout.decode(errors='replace')[-400:])
fs = sorted(out.glob('*.raw'))
sheet = Image.new('RGB', (4 * 260, 150 * ((len(fs) + 3) // 4)), '#303030'); d = ImageDraw.Draw(sheet)
for i, f in enumerate(fs):
    im = Image.frombytes('L', (128, 64), bytes(255 if v else 0 for v in f.read_bytes())).resize((256, 128))
    x, y = (i % 4) * 260, (i // 4) * 150
    sheet.paste(im, (x, y + 18)); d.text((x + 2, y + 3), f.stem + 's', fill='white')
sheet.save(out / 'sheet.png')
