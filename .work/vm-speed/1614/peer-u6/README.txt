
U6: OF/ENDCASE compile to primitive operations, and small integer/float built-in words skip executeBuiltin in the fast loop. Instructions fall on 4 items (emulator-like 0.68, LOGO 0.94, Arduboy 0.95, leave 0.86), none rise.
Linux / WSL x86_64 (Ryzen): git pull, then from any directory (about 8 minutes each):
  CONFIG=baseline python3 .work/vm-speed/1614/peer-u6/run.py
  CONFIG=native python3 .work/vm-speed/1614/peer-u6/run.py
"native" binaries were built on the i7 (-Dcpu=native, Skylake features); they run on Zen 4 too.
Prints and writes table-<config>.txt and out-<config>.json here. Keep the machine idle.
logo-big reads .work/vm-speed/1610/drawing-big.lg (now in git).

macOS arm64 (M5): build both from source at the repo root (zsh):
  zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 --prefix /tmp/p1614-base
  git worktree add /tmp/p1614-u6-tree HEAD && (cd /tmp/p1614-u6-tree && git apply $OLDPWD/.work/vm-speed/1614/peer-u6/u6.patch && zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 --prefix /tmp/p1614-u6)
  SIGMA_BASE=/tmp/p1614-base/bin/sigma SIGMA_U6=/tmp/p1614-u6/bin/sigma CONFIG=native python3 .work/vm-speed/1614/peer-u6/run.py
  git worktree remove --force /tmp/p1614-u6-tree
