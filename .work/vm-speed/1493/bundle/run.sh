#!/bin/bash
# 1493 vs base (61afaf7). Run inside the ForthSigma checkout: bash .work/vm-speed/1493/bundle/run.sh
set -e
cd "$(dirname "$0")"
chmod +x bin/*
grep -m1 "model name" /proc/cpuinfo | tee cpu.txt
mkdir -p out
for v in ${VARIANTS:-base new new base}; do
  n=$(ls out | grep -c "^$v-[0-9]" || true)
  echo "== $v ($(date +%H:%M:%S))"
  python3 benchmark-runtime.py --cpu 2 --iterations 10000000 --rounds 5 --sigma "vm=$PWD/bin/$v|--no-native-code" --output out/$v-$n.json > out/$v-$n.log
done
python3 - <<'PY' | tee table.txt
import json,glob,re
L={}
for f in sorted(glob.glob('out/*.json')):
    v=re.sub(r'-\d+\.json$','',f.split('/')[-1]); L.setdefault(v,[]).append(json.load(open(f))['cases'])
med=lambda v,k:[c[k]['engines']['vm']['median_us']/1000 for c in L[v]]
avg=lambda v,k:sum(med(v,k))/len(med(v,k))
print(open('cpu.txt').read().strip())
print(f"{'kernel':22s} {'base ms':>8s} {'AA%':>5s} {'new/base':>9s} {'new/base(all)':>14s}")
for k in L['base'][0]:
    b=med('base',k); ba=avg('base',k)
    al=avg('base-all',k) if 'base-all' in L else 0
    print(f"{k:22s} {ba:8.1f} {abs(b[0]-b[1])/ba*100:5.1f} {avg('new',k)/ba:9.3f} {(avg('new-all',k)/al if al else 0):14.3f}")
PY
ROOT=$(cd ../../../.. && pwd)
if [ -f "$ROOT/emu/roms/ArduboyCollection/Arcade/1943/1943.hex" ]; then
  echo "== Arduboy fixed workload ($(date +%H:%M:%S))"
  python3 ab.py | tee -a table.txt
else
  echo "Arduboy ROM not found; skipped the Arduboy workload"
fi
