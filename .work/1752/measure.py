"""Size of 32 configurations and speed against v0.13.0 and gforth (2026-12-08). From the repository root."""
import hashlib, json, os, platform, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
O = Path('.work/measure-20261208').resolve(); O.mkdir(exist_ok=True); C = subprocess.check_output(['git','rev-parse','HEAD'], text=True).strip()
def tree(rev, name):
    d = O/name
    if not d.exists(): d.mkdir(); a = subprocess.run(['git','archive',rev], capture_output=True, check=True).stdout; subprocess.run(['tar','-x','-C',str(d)], input=a, check=True)
    return d
new, old = tree(C, 'new-src'), tree('v0.13.0', 'old-src')
F = ['float','files','help','tools','image','graphics','audio','extension','debug']; W, L = 'x86_64-windows-gnu', 'x86_64-linux-musl'
V = {'full': [], **{'no-'+x: [x] for x in F}, 'no-graphics-float': ['graphics','float'], 'seven': F[:7], 'seven-debug': F[:7]+['debug'], 'minimal': F, 'forth2012': ['graphics','audio','extension']}
J = [(t, v, d, new) for t in (W, L) for v, d in V.items()]+[(L, 'no-x11', ['x11'], new), (W, 'v0.13.0', [], old), (L, 'v0.13.0', [], old)]
def build(j):
    t, v, d, src = j; p = O/f'{t}-{v}'; c = ['zig','build',f'-Dtarget={t}','-Doptimize=fast','-Dcpu=baseline','-Dstrip=true',*[f'-D{x}=false' for x in d],'--prefix',str(p)]
    r = subprocess.run(c, cwd=src, capture_output=True, text=True); e = p/'bin'/('sigma.exe' if t == W else 'sigma'); b = e.read_bytes() if r.returncode == 0 else b''
    run = subprocess.run([str(e),'-e','40 2 + . BYE'], capture_output=True, text=True).stdout.strip() if t == L and b else None
    return dict(target=t, variant=v, disabled=d, source=C if src == new else 'v0.13.0', exit=r.returncode, bytes=len(b), sha256=hashlib.sha256(b).hexdigest(), output=run, error=r.stderr[-200:] if r.returncode else '')
with ThreadPoolExecutor(6) as e: B = list(e.map(build, J))
json.dump(dict(measured='2026-12-08', version='0.14.0', source_commit=C, zig='0.17.1', host=platform.platform(), build_flags='-Doptimize=fast -Dcpu=baseline -Dstrip=true', builds=B), open(O/'builds.json','w'), indent=1)
print(len(B), 'builds, failed', [b for b in B if b['exit'] or (b['output'] not in (None, '42'))]); sys.stdout.flush()
subprocess.run([sys.executable,'scripts/benchmark-runtime.py','--cpu','2','--sigma',f'new={O}/{L}-full/bin/sigma','--sigma',f'old={O}/{L}-v0.13.0/bin/sigma','--gforth','gforth=/usr/local/bin/gforth-1.0.2-amd64','--gforth','gforth-fast=/usr/local/bin/gforth-fast-1.0.2-amd64','--iterations','100000000','--rounds','7','--output',str(O/'linux.json')], check=True)
