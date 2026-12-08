"""1756: executable sizes of the README's table, built as the release (fast, baseline, stripped)."""
import json, os, subprocess
from concurrent.futures import ThreadPoolExecutor
F = ['float','files','help','tools','image','graphics','audio','extension','debug']; off = lambda *n: [f'-D{x}=false' for x in n]
W = 'x86_64-windows-gnu'; L = 'x86_64-linux-musl'
J = {'none': (W, []), **{x: (W, off(x)) for x in F}, 'seven': (W, off(*F[:7])), 'seven+debug': (W, off(*F[:7], 'debug')), 'nine': (W, off(*F)), 'forth2012': (W, off('graphics','audio','extension')),
     'linux': (L, []), 'linux-x11': (L, off('x11')), 'linux-forth2012': (L, off('graphics','audio','extension'))}
def run(i):
    k, (t, o) = i; d = f'.work/1752/size/{k}'
    r = subprocess.run(['zig','build','-Doptimize=fast','-Dcpu=baseline','-Dstrip=true',f'-Dtarget={t}',*o,'--prefix',d], capture_output=True, text=True)
    return k, os.path.getsize(f'{d}/bin/sigma'+('.exe' if t == W else '')) if r.returncode == 0 else r.stderr[-300:]
with ThreadPoolExecutor(5) as e: R = dict(e.map(run, J.items()))
json.dump(R, open('.work/1752/sizes.json','w'), indent=1); print(json.dumps(R, indent=1))
