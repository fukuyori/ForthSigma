tque 1613 T6 timing check: tail-call dispatch (each operation kind in its own function, preserve_none) vs main.
T6 has 3-21% more instructions on the i7 but keeps each handler's register allocation independent; the question is time on each machine.

Linux / WSL x86_64 (Ryzen): git pull, then from any directory (about 8 minutes each):
  CONFIG=baseline python3 .work/vm-speed/1613/peer-t6/run.py
  CONFIG=native python3 .work/vm-speed/1613/peer-t6/run.py
"native" binaries were built on the i7 (-Dcpu=native, Skylake features); they run on Zen 4 too.
Prints and writes table-<config>.txt and out-<config>.json here. Keep the machine idle.
logo-big reads .work/vm-speed/1610/drawing-big.lg (now in git).

macOS arm64 (M5): build both from source at the repo root (zsh):
  zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 --prefix /tmp/p1613-base
  git worktree add /tmp/p1613-t6-tree HEAD && (cd /tmp/p1613-t6-tree && git apply $OLDPWD/.work/vm-speed/1613/peer-t6/t6.patch && zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 -Dproto-omit-fp=true --prefix /tmp/p1613-t6)
  SIGMA_BASE=/tmp/p1613-base/bin/sigma SIGMA_T6=/tmp/p1613-t6/bin/sigma CONFIG=native python3 .work/vm-speed/1613/peer-t6/run.py
  git worktree remove --force /tmp/p1613-t6-tree
(timing is wall time on macOS; the aarch64 build uses aarch64_preserve_none)
