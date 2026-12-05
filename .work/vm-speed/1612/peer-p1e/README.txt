tque 1612 P1e timing check (is the i7 baseline slowdown specific to the i7?). About 7 minutes.
On i7-8700K, P1e has the same or fewer instructions on every item, but baseline time is ~4% slower (geomean), up to 18% on some items: see table-i7-8700k-runs1.txt.

Linux / WSL x86_64 (Ryzen): git pull, then from any directory:
  python3 .work/vm-speed/1612/peer-p1e/run.py
Uses the bundled binaries (built on the i7 with -Dcpu=baseline). Needs emu/roms/ArduboyCollection for arduboy-long.
Prints and writes table.txt and out.json in this folder. Keep the machine idle.

macOS arm64 (M5): the bundled binaries are x86_64 Linux. Build both from source (repo at 2694f7d or later, src unchanged since f75a879):
  F="-Doptimize=fast -Dfast-loop=on -Dnative-code=l1 -Dnative-code-limit-mib=64"
  zig build ${=F} --prefix /tmp/p1612-base
  git worktree add /tmp/p1612-p1e-tree HEAD && (cd /tmp/p1612-p1e-tree && patch -p1 < $PWD/.work/vm-speed/1612/peer-p1e/p1e.patch && zig build ${=F} --prefix /tmp/p1612-p1e)
  SIGMA_BASE=/tmp/p1612-base/bin/sigma SIGMA_P1E=/tmp/p1612-p1e/bin/sigma python3 .work/vm-speed/1612/peer-p1e/run.py
  git worktree remove --force /tmp/p1612-p1e-tree
(zsh syntax: ${=F} splits the flags; in bash write $F. Run from the repo root; timing is wall time on macOS)
logo-big needs .work/vm-speed/1610/drawing-big.lg, which is not in git: the peers measured the other 39 items.
