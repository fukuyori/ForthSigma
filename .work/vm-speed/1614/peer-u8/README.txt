1614 U8 timing check. base = main at 2aaf324 (U6); u8 = base + u8.patch (GFX-WIDTH, GFX-HEIGHT, GFX-PSET, GFX-TARGET skip executeBuiltin when called through wordInLoop).
Instructions: only logo-big changes (0.989 baseline / 0.987 native); every other item is identical.
Linux / WSL x86_64 (Ryzen): git pull, then from any directory (about 4 minutes each):
  CONFIG=baseline python3 .work/vm-speed/1614/peer-u8/run.py
  CONFIG=native python3 .work/vm-speed/1614/peer-u8/run.py
Prints and writes table-<config>.txt and out-<config>.json here. Keep the machine idle.

macOS arm64 (M5): build both from source at the repo root (zsh):
  git worktree add /tmp/p1614-base-tree 2aaf324 && (cd /tmp/p1614-base-tree && zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 --prefix /tmp/p1614-base)
  git worktree add /tmp/p1614-u8-tree 2aaf324 && (cd /tmp/p1614-u8-tree && git apply $OLDPWD/.work/vm-speed/1614/peer-u8/u8.patch && zig build -Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64 --prefix /tmp/p1614-u8)
  SIGMA_BASE=/tmp/p1614-base/bin/sigma SIGMA_U8=/tmp/p1614-u8/bin/sigma CONFIG=native python3 .work/vm-speed/1614/peer-u8/run.py
  git worktree remove --force /tmp/p1614-base-tree; git worktree remove --force /tmp/p1614-u8-tree
