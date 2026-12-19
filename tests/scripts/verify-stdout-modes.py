"""Real-process binary stdout and diagnostic routing acceptance."""
import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
p = argparse.ArgumentParser()
p.add_argument("sigma", type=Path)
a = p.parse_args()
work = ROOT / ".work/issue10/process"
work.mkdir(parents=True, exist_ok=True)
data = bytes(range(256))
passed = 0

def run(name, body, payload=b""):
    source = work / (name + ".fs")
    source.write_bytes(("REQUIRE-EXTENSION ALSO EXTENSION DECIMAL\n" + body + "\nBYE\n").encode("utf-8"))
    return subprocess.run([str(a.sigma.resolve()), str(source)], input=payload, capture_output=True, timeout=30)

for mode in (False, True):
    prefix = "TRUE STDOUT-BINARY THROW " if mode else ""
    for route, send in [
        ("write", "BUF 256 STDOUT WRITE-FILE THROW"),
        ("available", "BUF 256 STDOUT WRITE-AVAILABLE THROW 256 <> ABORT\" short write\" STDOUT FLUSH-FILE THROW"),
        ("emit", "256 0 DO BUF I + C@ EMIT LOOP"),
        ("type", "BUF 256 TYPE"),
    ]:
        body = ("CREATE BUF 256 ALLOT\n: RUN " + prefix + "BUF 256 STDIN READ-FILE THROW 256 <> ABORT\" short read\" " + send + " ;\nRUN")
        result = run(f"{mode}-{route}", body, data)
        expected = data if mode or sys.platform != "win32" else data.replace(b"\n", b"\r\n")
        assert result.returncode == 0 and result.stdout == expected and not result.stderr, (mode, route, result)
        passed += 1
for enabled in (False, True):
    for name, code in [("unknown", "NONEXISTENT-ISSUE10-WORD"), ("abort", ': FAIL TRUE ABORT" issue10 abort" ; FAIL')]:
        result = run(f"diagnostic-{enabled}-{name}", ("TRUE DIAGNOSTICS-TO-STDERR " if enabled else "") + code)
        diagnostic = result.stderr if enabled else result.stdout
        assert diagnostic and (not result.stdout if enabled else not result.stderr), result
        passed += 1
print(f"{passed} passed, 0 failed")
