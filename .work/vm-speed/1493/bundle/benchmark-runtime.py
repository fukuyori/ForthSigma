#!/usr/bin/env python3
"""Compare compiled Forth kernels using child process CPU time on Linux/Windows."""

import argparse
import ctypes
import hashlib
import json
import os
import platform
import queue
import shutil
import statistics
import subprocess
import sys
import threading
import time
from pathlib import Path

if os.name != "nt":
    import resource


class WindowsProcessClock:
    """Own a query handle so CPU time remains readable after the child exits."""

    def __init__(self, pid):
        from ctypes import wintypes
        self.api = ctypes.WinDLL("kernel32", use_last_error=True)
        self.api.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
        self.api.OpenProcess.restype = wintypes.HANDLE
        self.api.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
        self.api.GetProcessTimes.restype = wintypes.BOOL
        self.api.CloseHandle.argtypes = [wintypes.HANDLE]
        self.api.CloseHandle.restype = wintypes.BOOL
        self.handle = self.api.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not self.handle:
            raise ctypes.WinError(ctypes.get_last_error())

    def read_ns(self):
        from ctypes import wintypes
        times = [wintypes.FILETIME() for _ in range(4)]
        if not self.api.GetProcessTimes(self.handle, *(ctypes.byref(t) for t in times)):
            raise ctypes.WinError(ctypes.get_last_error())
        # Creation/exit are timestamps; kernel/user are durations in 100 ns units.
        return sum((t.dwHighDateTime << 32) | t.dwLowDateTime for t in times[2:]) * 100

    def close(self):
        if self.handle:
            self.api.CloseHandle(self.handle)
            self.handle = None


def cpu_affinity(cpu=None):
    """Optionally pin this runner; children inherit its processor affinity."""
    if os.name != "nt":
        if not hasattr(os, "sched_getaffinity"):
            # macOS has no way to pin a process to one CPU.
            if cpu is not None:
                raise ValueError("--cpu is not supported on this platform")
            return None
        if cpu is not None:
            os.sched_setaffinity(0, {cpu})
        return sorted(os.sched_getaffinity(0))
    from ctypes import wintypes
    api = ctypes.WinDLL("kernel32", use_last_error=True)
    api.GetCurrentProcess.restype = wintypes.HANDLE
    api.GetProcessAffinityMask.argtypes = [wintypes.HANDLE, ctypes.POINTER(ctypes.c_size_t), ctypes.POINTER(ctypes.c_size_t)]
    api.GetProcessAffinityMask.restype = wintypes.BOOL
    api.SetProcessAffinityMask.argtypes = [wintypes.HANDLE, ctypes.c_size_t]
    api.SetProcessAffinityMask.restype = wintypes.BOOL
    process_mask, system_mask = ctypes.c_size_t(), ctypes.c_size_t()
    handle = api.GetCurrentProcess()
    if not api.GetProcessAffinityMask(handle, ctypes.byref(process_mask), ctypes.byref(system_mask)):
        raise ctypes.WinError(ctypes.get_last_error())
    if cpu is not None:
        if cpu < 0 or not process_mask.value & (1 << cpu):
            raise ValueError("CPU is outside the runner's current affinity mask")
        if not api.SetProcessAffinityMask(handle, 1 << cpu):
            raise ctypes.WinError(ctypes.get_last_error())
        process_mask.value = 1 << cpu
    return [i for i in range(ctypes.sizeof(ctypes.c_size_t) * 8) if process_mask.value & (1 << i)]


# Original, deliberately small kernels. These are diagnostics, not a general
# Forth benchmark suite. Every BENCH-RUN leaves one integer checksum.
CASES = {
    "arithmetic": ": BENCH-RUN 1 BENCH-ITERATIONS 0 DO 3 * 7 + 65535 AND LOOP ;",
    "stacks": ": BENCH-RUN 1 2 3 BENCH-ITERATIONS 0 DO ROT SWAP OVER + 65535 AND DUP NIP LOOP + + ;",
    "calls": ": BENCH-A 1+ ; : BENCH-B BENCH-A BENCH-A ; : BENCH-C BENCH-B BENCH-B ; : BENCH-RUN 0 BENCH-ITERATIONS 0 DO BENCH-C LOOP ;",
    "variables": "VARIABLE BENCH-V 7 CONSTANT BENCH-K : BENCH-RUN 0 BENCH-V ! BENCH-ITERATIONS 0 DO BENCH-K BENCH-V +! LOOP BENCH-V @ ;",
    "loops": ": BENCH-RUN 0 BENCH-ITERATIONS 0 DO I 7 AND + LOOP ;",
    "plus-loop": ": BENCH-RUN 0 BENCH-ITERATIONS 0 DO I 7 AND + 2 +LOOP ;",
    "extended": ": BENCH-RUN 1 BENCH-ITERATIONS 0 DO 2* 1+ DUP 3 RSHIFT XOR 65535 AND LOOP ;",
    "float": ": BENCH-RUN 0e BENCH-ITERATIONS 0 DO 1e F+ 1e F* LOOP F>S ;",
    # Additional VM diagnostics (tque 1497). Keep the original cases above intact.
    "empty-loop": ": BENCH-RUN BENCH-ITERATIONS 0 DO LOOP 0 ;",
    "execute": ": BENCH-A 1+ ; : BENCH-RUN 0 ['] BENCH-A SWAP BENCH-ITERATIONS 0 DO OVER EXECUTE LOOP NIP ;",
    "value-fetch": "7 VALUE BENCH-V : BENCH-RUN 0 BENCH-ITERATIONS 0 DO BENCH-V + LOOP ;",
    "value-to": "0 VALUE BENCH-V : BENCH-RUN BENCH-ITERATIONS 0 DO I TO BENCH-V LOOP BENCH-V ;",
    "value-plus-to": "0 VALUE BENCH-V : BENCH-RUN 0 TO BENCH-V BENCH-ITERATIONS 0 DO 1 +TO BENCH-V LOOP BENCH-V ;",
    "locals-read": ": BENCH-A {: a b :} a b + ; : BENCH-RUN 0 BENCH-ITERATIONS 0 DO 3 7 BENCH-A + LOOP ;",
    "locals-uninitialized": ": BENCH-A {: a b | c :} a b + TO c c ; : BENCH-RUN 0 BENCH-ITERATIONS 0 DO 3 7 BENCH-A + LOOP ;",
    "variable-traffic": "VARIABLE BENCH-V : BENCH-RUN 0 BENCH-V ! BENCH-ITERATIONS 0 DO BENCH-V @ 1+ BENCH-V ! 2 BENCH-V +! LOOP BENCH-V @ ;",
    "constant-literal": "12345 CONSTANT BENCH-K : BENCH-RUN 0 BENCH-ITERATIONS 0 DO BENCH-K 15 AND + LOOP ;",
    "emulator-like": "VARIABLE BENCH-PORT VARIABLE BENCH-DDR VARIABLE BENCH-PIN VARIABLE BENCH-TMP : BENCH-A BENCH-PORT @ BENCH-DDR @ AND BENCH-TMP ! 4 0 DO BENCH-PIN @ I XOR 255 AND BENCH-PIN ! LOOP BENCH-TMP @ 3 AND CASE 0 OF 1 ENDOF 1 OF 2 ENDOF 2 OF 4 ENDOF 8 SWAP ENDCASE BENCH-PORT @ XOR 255 AND BENCH-PORT ! BENCH-PORT @ BENCH-PIN @ XOR BENCH-DDR ! ; : BENCH-RUN 0 BENCH-PORT ! 15 BENCH-DDR ! 85 BENCH-PIN ! BENCH-ITERATIONS 0 DO BENCH-A LOOP BENCH-PORT @ BENCH-DDR @ + BENCH-PIN @ + ;",
}


def engine(value):
    label, separator, path = value.partition("=")
    if not separator or not label or not path:
        raise argparse.ArgumentTypeError("expected LABEL=EXECUTABLE")
    path, _, arguments = path.partition("|")
    if not path:
        raise argparse.ArgumentTypeError("expected LABEL=EXECUTABLE[|ARGUMENTS]")
    return label, [path, *arguments.split()]


def process_clock(pid):
    # Linux pid_t and clockid_t are ints. Use the documented libc API rather
    # than encoding a PID into a Linux clock number ourselves.
    # https://github.com/mkerrisk/man-pages/blob/master/man3/clock_getcpuclockid.3
    function = ctypes.CDLL(None).clock_getcpuclockid
    function.argtypes = [ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
    function.restype = ctypes.c_int
    clock_id = ctypes.c_int()
    error = function(pid, ctypes.byref(clock_id))
    if error:
        raise OSError(error, os.strerror(error))
    return clock_id.value


def darwin_process_cpu(pid):
    """macOS has no clock_getcpuclockid; read the child's CPU time with proc_pid_rusage.

    rusage_info_v0 starts with a 16-byte UUID, then ri_user_time and ri_system_time
    (uint64). On Apple Silicon these count Mach absolute time units, so convert them
    with mach_timebase_info (numer/denom is 1/1 on Intel).
    """
    libc = ctypes.CDLL(None, use_errno=True)
    function = libc.proc_pid_rusage
    function.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_void_p]
    function.restype = ctypes.c_int

    class Timebase(ctypes.Structure):
        _fields_ = [("numer", ctypes.c_uint32), ("denom", ctypes.c_uint32)]

    timebase = Timebase()
    libc.mach_timebase_info(ctypes.byref(timebase))
    buffer = (ctypes.c_uint64 * 64)()

    def read_ns():
        if function(pid, 0, buffer) != 0:
            error = ctypes.get_errno()
            raise OSError(error, os.strerror(error))
        return (buffer[2] + buffer[3]) * timebase.numer // timebase.denom

    return read_ns


def sample(path, gforth, source):
    command = [*(path if isinstance(path, list) else [path]), "-e", source]
    start = resource.getrusage(resource.RUSAGE_CHILDREN) if os.name != "nt" else None
    windows_clock = None
    # The first KEY parks the child after compilation; the second keeps its
    # process clock available until we have sampled it. Send one byte, not a
    # newline that could accidentally satisfy both KEYs.
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT) as child:
        lines = queue.Queue()

        def read_lines():
            try:
                for line in iter(child.stdout.readline, b""):
                    lines.put(line)
            finally:
                lines.put(None)

        reader = threading.Thread(target=read_lines, daemon=True)
        reader.start()

        def receive():
            try:
                line = lines.get(timeout=120)
            except queue.Empty as error:
                raise RuntimeError("timed out waiting for benchmark child") from error
            if line is None:
                raise RuntimeError("benchmark child exited before completing the protocol")
            return line.strip()

        def release():
            child.stdin.write(b"x")
            child.stdin.flush()

        try:
            if (line := receive()) != b"BENCH-READY":
                raise RuntimeError(f"unexpected startup output: {line!r}")
            if os.name == "nt":
                windows_clock = WindowsProcessClock(child.pid)
                read_cpu = windows_clock.read_ns
            elif sys.platform == "darwin":
                read_cpu = darwin_process_cpu(child.pid)
            else:
                clock_id = process_clock(child.pid)
                read_cpu = lambda: time.clock_gettime_ns(clock_id)
            cpu_start = read_cpu()
            wall_start = time.monotonic_ns()
            release()
            line = receive()
            cpu_end = read_cpu()
            wall_end = time.monotonic_ns()
            fields = line.split()
            if len(fields) != 2 or fields[0] != b"BENCH-DONE":
                raise RuntimeError(f"unexpected benchmark output: {line!r}")
            checksum = int(fields[1])
            release()
            child.stdin.close()
            child.wait(timeout=120)
            reader.join(timeout=5)
            if reader.is_alive():
                raise RuntimeError("benchmark output reader did not finish")
            remaining = []
            while not lines.empty():
                if (line := lines.get_nowait()) is not None:
                    remaining.append(line)
            if child.returncode or remaining:
                raise RuntimeError(f"benchmark exit={child.returncode}, extra output={remaining!r}")
            if windows_clock is not None:
                total_cpu_us = windows_clock.read_ns() / 1000
        finally:
            if child.poll() is None:
                child.kill()
                child.wait()
            reader.join(timeout=5)
            if windows_clock is not None:
                windows_clock.close()
    micros = (cpu_end - cpu_start) / 1000
    if micros <= 0:
        raise RuntimeError("measurement too short; increase --iterations")
    if os.name != "nt":
        end = resource.getrusage(resource.RUSAGE_CHILDREN)
        total_cpu_us = (end.ru_utime + end.ru_stime - start.ru_utime - start.ru_stime) * 1_000_000
    return micros, checksum, (wall_end - wall_start) / 1000, total_cpu_us


def metadata(label, executable, gforth):
    executable, *arguments = executable
    found = shutil.which(executable)
    if found is None:
        raise FileNotFoundError(executable)
    path = Path(found).resolve()
    result = {"label": label, "path": str(path), "kind": "gforth" if gforth else "sigma", "arguments": arguments}
    if gforth:
        version = subprocess.run([str(path), "--version"], capture_output=True, text=True, check=True)
        result["version"] = (version.stdout + version.stderr).strip()
    else:
        result["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sigma", action="append", type=engine, default=[])
    parser.add_argument("--gforth", action="append", type=engine, default=[])
    parser.add_argument("--iterations", type=int, default=100_000_000)
    parser.add_argument("--rounds", type=int, default=7)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--cpu", type=int, help="pin this runner and its children to one CPU")
    args = parser.parse_args()
    engines = [(label, path, False) for label, path in args.sigma]
    engines += [(label, path, True) for label, path in args.gforth]
    if len(engines) < 1 or args.iterations < 2 or args.rounds < 1:
        parser.error("need at least one engine, iterations >= 2 and rounds >= 1")
    if len({label for label, _, _ in engines}) != len(engines):
        parser.error("engine labels must be unique")
    report = {"schema_version": 2,
              "timing": "child process CPU clock between READY and DONE; startup/compilation excluded; boundary I/O included",
              "platform": platform.platform(), "cpu_affinity": cpu_affinity(args.cpu),
              "iterations": args.iterations, "rounds": args.rounds,
              "engines": [metadata(*item) for item in engines], "cases": {}}
    for name, definition in CASES.items():
        source = (f"{args.iterations} CONSTANT BENCH-ITERATIONS {definition} "
                  '." BENCH-READY" CR KEY DROP BENCH-RUN ." BENCH-DONE " . CR KEY DROP BYE')
        values = {label: [] for label, _, _ in engines}
        wall_values = {label: [] for label, _, _ in engines}
        total_values = {label: [] for label, _, _ in engines}
        expected = None
        # One unreported run, then alternate the engine order to reduce drift bias.
        for round_index in range(args.rounds + 1):
            order = engines if round_index % 2 == 0 else list(reversed(engines))
            for label, path, gforth in order:
                micros, checksum, wall_us, total_cpu_us = sample(path, gforth, source)
                if expected is None:
                    expected = checksum
                if checksum != expected:
                    raise RuntimeError(f"{name}/{label}: checksum {checksum}, expected {expected}")
                if round_index:
                    values[label].append(micros)
                    wall_values[label].append(wall_us)
                    total_values[label].append(total_cpu_us)
        rows = {label: {"median_us": statistics.median(times), "min_us": min(times),
                        "max_us": max(times), "samples_us": times,
                        "monotonic_wall_samples_us": wall_values[label],
                        "total_process_cpu_samples_us": total_values[label]} for label, times in values.items()}
        report["cases"][name] = {"checksum": expected, "engines": rows}
        print(name + ": " + ", ".join(f"{label}={row['median_us'] / 1000:.3f}ms"
                                     for label, row in rows.items()), flush=True)
    if args.output:
        args.output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
