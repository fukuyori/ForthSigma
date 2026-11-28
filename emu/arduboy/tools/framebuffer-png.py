"""Convert 8192-byte Forth framebuffers only; no emulation or ROM parsing."""
from pathlib import Path
import sys
from PIL import Image, ImageDraw
folder=Path(sys.argv[1])
files=sorted(folder.glob('*.raw'))
for p in files:
 data=p.read_bytes()
 if len(data)!=8192: raise ValueError(f'{p}: expected 8192 bytes')
 im=Image.frombytes('L',(128,64),bytes(255 if v else 0 for v in data))
 im.resize((512,256),Image.Resampling.NEAREST).save(p.with_suffix('.png'))
if files:
 sheet=Image.new('RGB',(1024,290*((len(files)+1)//2)), '#303030')
 d=ImageDraw.Draw(sheet)
 for i,p in enumerate(files):
  x=(i%2)*512;y=(i//2)*290
  sheet.paste(Image.open(p.with_suffix('.png')),(x,y+30));d.text((x+4,y+5),p.stem,fill='white')
 sheet.save(folder/'contact.png')
