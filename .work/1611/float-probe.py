#!/usr/bin/env python3
"""tque 1611: split the 'float' runtime case into variants to find the slow op.

Usage (same options as scripts/benchmark-runtime.py):
  python3 .work/1611/float-probe.py --sigma 1492=PATH\\sigma.exe|--no-native-code \
      --sigma 1493=PATH\\sigma.exe|--no-native-code --iterations 30000000 --rounds 5 \
      --output .work/1611/probe-<machine>.json
"""
import importlib.util
from pathlib import Path

root = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("bench", root / "scripts" / "benchmark-runtime.py")
bench = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bench)

bench.CASES = {
    "float": ": BENCH-RUN 0e BENCH-ITERATIONS 0 DO 1e F+ 1e F* LOOP F>S ;",
    "f-empty": ": BENCH-RUN 0e BENCH-ITERATIONS 0 DO LOOP F>S ;",
    "f-lit-drop": ": BENCH-RUN 0e BENCH-ITERATIONS 0 DO 1e FDROP LOOP F>S ;",
    "f-dup-drop": ": BENCH-RUN 0e BENCH-ITERATIONS 0 DO FDUP FDROP LOOP F>S ;",
    "f-add": ": BENCH-RUN 0e BENCH-ITERATIONS 0 DO 1e F+ LOOP F>S ;",
    "f-mul": ": BENCH-RUN 1e BENCH-ITERATIONS 0 DO 1e F* LOOP F>S ;",
    "f-swap": ": BENCH-RUN 0e 1e BENCH-ITERATIONS 0 DO FSWAP LOOP FDROP F>S ;",
    "int-same-shape": ": BENCH-RUN 0 BENCH-ITERATIONS 0 DO 1 + 1 * LOOP ;",
    "empty-loop": ": BENCH-RUN BENCH-ITERATIONS 0 DO LOOP 0 ;",
}

if __name__ == "__main__":
    bench.main()
