Arduboy 1606-1609 cumulative check (Ryzen). Run from any directory:  python3 .work/arduboy/ryzen-1606-1609/ab.py
Needs: git repo with commits 50a78c2 and 8043096 (git pull), emu/roms/ArduboyCollection present, Linux (WSL ok). About 2 minutes.
Prints and writes table.txt (base = before 1606, new = after 1609; same bin/sigma). Expected on i7-8700K: long ~2550 -> ~1460 ms, short ~150 -> ~90 ms.
macOS (arm64): the bundled bin/sigma is x86_64 Linux. Build: zig build -Doptimize=fast -Dfast-loop=on --prefix .work/arduboy/ryzen-1606-1609/mac
then: SIGMA=.work/arduboy/ryzen-1606-1609/mac/bin/sigma python3 .work/arduboy/ryzen-1606-1609/ab.py   (timing is wall time READY->DONE; keep the machine idle)
