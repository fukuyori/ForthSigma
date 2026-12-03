#!/usr/bin/env python3
"""Fixed E2 Arduboy workload, same-executable native/VM comparison on CPU 2."""
import argparse, ctypes, hashlib, json, os, platform, queue, statistics, subprocess, threading, time
from pathlib import Path
ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / '.work/1564/real'
WORKLOAD = OUT / 'arduboy.fs'
ROM = ROOT / 'emu/roms/ArduboyCollection/Arcade/1943/1943.hex'
EXPECTED = [160001, 13349, 521235909, 189034, 896960056]
FLAGS = ['-Doptimize=fast', '-Dcpu=baseline', '-Dfast-loop=on', '-Dnative-code=l1', '-Dnative-code-limit-mib=64']

def sha(path): return hashlib.sha256(Path(path).read_bytes()).hexdigest()
def metadata(exe):
    paths = [WORKLOAD, ROM, *sorted((ROOT / 'emu/arduboy').rglob('*.fs'))]
    return dict(exe=str(exe), exe_sha256=sha(exe), workload_hashes={str(p.relative_to(ROOT)): sha(p) for p in paths},
                source_manifest_sha256=sha(OUT / 'source-hashes.json'), driver_sha256=sha(__file__),
                platform=platform.platform(), machine=platform.machine(), python=platform.python_version(),
                cpu_affinity=sorted(os.sched_getaffinity(0)), cpuinfo=Path('/proc/cpuinfo').read_text(),
                build_flags=FLAGS, debug=True, proof=False, requested_cycles=160000, expected_state=EXPECTED,
                started=time.strftime('%Y-%m-%dT%H:%M:%S%z'))

def sample(exe, extra=(), stderr_path=None):
    """Three gates: READY, DONE, STATE. Checksumming is after the second gate."""
    env = os.environ.copy()
    for key in ('DISPLAY', 'WAYLAND_DISPLAY', 'PULSE_SERVER', 'JACK_DEFAULT_SERVER'): env.pop(key, None)
    command = [str(exe), *extra, str(WORKLOAD.relative_to(ROOT))]
    fixed = json.loads((OUT / 'workload.json').read_text())
    if sha(ROM) != fixed['rom_sha256'] or fixed['expected_state'] != EXPECTED:
        raise RuntimeError('fixed workload manifest mismatch')
    start_wall = time.monotonic_ns()
    with (open(stderr_path, 'wb') if stderr_path else open(os.devnull, 'wb')) as err:
        with subprocess.Popen(command, cwd=ROOT, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=err) as child:
            lines = queue.Queue()
            def reader():
                for line in iter(child.stdout.readline, b''): lines.put(line.strip())
                lines.put(None)
            thread = threading.Thread(target=reader, daemon=True)
            thread.start()
            def receive():
                line = lines.get(timeout=600)
                if line is None: raise RuntimeError('child exited before protocol completed; inspect stderr')
                return line
            def release():
                child.stdin.write(b'x'); child.stdin.flush()
            try:
                line = receive()
                if line != b'BENCH-READY': raise RuntimeError(f'unexpected startup: {line!r}')
                clock_id = ctypes.c_int()
                libc = ctypes.CDLL(None)
                error = libc.clock_getcpuclockid(child.pid, ctypes.byref(clock_id))
                if error: raise OSError(error, os.strerror(error))
                cpu = lambda: time.clock_gettime_ns(clock_id.value)
                ready_cpu, ready_wall = cpu(), time.monotonic_ns()
                release()
                line = receive()
                done_cpu, done_wall = cpu(), time.monotonic_ns()
                fields = line.split()
                if len(fields) != 2 or fields[0] != b'BENCH-DONE': raise RuntimeError(f'unexpected done: {line!r}')
                cycles = int(fields[1])
                release()
                fields = receive().split()
                if len(fields) != 5 or fields[0] != b'BENCH-STATE': raise RuntimeError(f'unexpected state: {fields!r}')
                state = [cycles, *map(int, fields[1:])]
                if state != EXPECTED: raise RuntimeError(f'checksum mismatch: {state}, expected {EXPECTED}')
                release(); child.stdin.close(); child.wait(timeout=600); thread.join(timeout=5)
                if child.returncode or receive_extra(lines): raise RuntimeError(f'exit/protocol failure {child.returncode}')
                return dict(cpu_us=(done_cpu-ready_cpu)/1000, wall_us=(done_wall-ready_wall)/1000,
                            load_generation_cpu_us=ready_cpu/1000, load_generation_wall_us=(ready_wall-start_wall)/1000,
                            state=state, checksum_verified=True, command=command)
            finally:
                if child.poll() is None: child.kill(); child.wait()
                thread.join(timeout=5)

def receive_extra(lines):
    return [v for v in list(lines.queue) if v is not None]

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('exe', type=Path)
    p.add_argument('--series', required=True, type=int, choices=(1,2))
    p.add_argument('--rounds', type=int, default=7)
    p.add_argument('--output', required=True, type=Path)
    a = p.parse_args()
    if a.rounds < 1: p.error('rounds must be positive')
    os.sched_setaffinity(0, {2})
    exe = a.exe.resolve()
    report = metadata(exe)
    report.update(schema_version=1, series=a.series, rounds=a.rounds, runs=[], orders=[],
                  timing='Child CPU READY→DONE; excludes load/generation and final state hash; includes boundary KEY/output.',
                  denominator='OFF1: --no-native-code, same executable; fast loop on in both')
    engines = [('ON1', []), ('OFF1', ['--no-native-code']), ('ON2', []), ('OFF2', ['--no-native-code'])]
    for i in range(a.rounds+1):
        order = engines if (a.series-1+i)%2 == 0 else list(reversed(engines))
        report['orders'].append([key for key,_ in order])
        for key, extra in order:
            result = sample(exe, extra, OUT / 'last-timing.stderr')
            result.update(round=i, warmup=i==0, engine=key)
            report['runs'].append(result)
            a.output.write_text(json.dumps(report, indent=2)+'\n')
        print(f'series {a.series} round {i}/{a.rounds} complete', flush=True)
    runs = [r for r in report['runs'] if not r['warmup']]
    med = {key: statistics.median(r['cpu_us'] for r in runs if r['engine']==key) for key,_ in engines}
    delta = lambda x,y: 100*abs(med[x]-med[y])/min(med[x],med[y])
    report.update(median_us=med, ratio_native_vm=med['ON1']/med['OFF1'],
                  delta_native_percent=delta('ON1','ON2'), delta_vm_percent=delta('OFF1','OFF2'),
                  delta_percent=max(delta('ON1','ON2'),delta('OFF1','OFF2')),
                  load_generation_median_cpu_us={key: statistics.median(r['load_generation_cpu_us'] for r in runs if r['engine']==key) for key,_ in engines},
                  finished=time.strftime('%Y-%m-%dT%H:%M:%S%z'))
    report['aa_ok'] = report['delta_percent'] <= 2
    if sha(exe) != report['exe_sha256']: raise RuntimeError('executable changed during measurement')
    a.output.write_text(json.dumps(report, indent=2)+'\n')
    print(f"ratio={report['ratio_native_vm']:.6f} delta={report['delta_percent']:.3f}%", flush=True)
if __name__ == '__main__': main()
