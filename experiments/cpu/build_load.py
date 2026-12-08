#!/usr/bin/env python3
"""Compile load.c with zig for ARM and Thumb into load-code.fs, and run it here for the expected sums.
From the repository root: python3 experiments/cpu/build_load.py"""
import subprocess, tempfile
from pathlib import Path

FOLDER = Path(__file__).resolve().parent
SCRIPT = 'SECTIONS { . = 0x03000000; .text : { *(.start) *(.text*) *(.rodata*) } /DISCARD/ : { *(.ARM*) *(.comment) *(.note*) } }'
# FNV over the state after n rounds; the same start as ARM-INIT in arm7-load.fs
HOST = '''
#include <stdio.h>
#include <stdlib.h>
#define noreturn unused
#include "load.c"
static struct state S; int main(int c, char **v) { for (int i = 0; i < 2048; i++) S.map[i] = (i * 7919 >> 4) % 5 == 0; S.random = 12345;
 for (int i = 0; i < 32; i++) S.things[i] = (struct thing){ i * 3000, i * 1500, i * 17 - 200, 0, i & 3, i * 5, i };
 limit = atoi(v[1]); start(&S); unsigned h = 2166136261u; for (unsigned i = 0; i < sizeof S; i++) h = (h ^ ((unsigned char *)&S)[i]) * 16777619u; printf("%u", h); }
'''


def main():
    out = ['\\ Made by build_load.py from load.c: do not edit. Both start at $03000000.', 'BASE @ HEX']
    with tempfile.TemporaryDirectory() as d:
        Path(d, 'l.ld').write_text(SCRIPT)
        for kind in 'arm', 'thumb':
            flags = ['-target', f'{kind}-freestanding-eabi', '-mcpu=arm7tdmi', '-O2', '-fno-unroll-loops', '-ffreestanding', '-fno-builtin', '-fomit-frame-pointer', '-fno-sanitize=all', '-fno-unwind-tables', '-fno-asynchronous-unwind-tables', '-nostdlib']
            subprocess.run(['zig', 'cc', *flags, str(FOLDER / 'load.c'), '-Wl,-T,' + d + '/l.ld', '-Wl,-e,start', '-o', f'{d}/{kind}.elf'], check=True)
            subprocess.run(['zig', 'objcopy', '-O', 'binary', f'{d}/{kind}.elf', f'{d}/{kind}.bin'], check=True); b = Path(d, kind + '.bin').read_bytes(); b += bytes(-len(b) % 4)
            out.append(f'CREATE {kind.upper()}-CODE')
            words = [f'{int.from_bytes(b[i:i + 4], "little"):08X} L,' for i in range(0, len(b), 4)]
            out += [' ' + ' '.join(words[i:i + 10]) for i in range(0, len(words), 10)] + [f'HERE {kind.upper()}-CODE - CONSTANT {kind.upper()}-CODE#']
        text = Path(FOLDER, 'load.c').read_text().replace('__attribute__((section(".start"), used, noreturn)) void start(struct state *s) {\n    for (;;) {', 'static int limit; static void start(struct state *s) {\n    while (limit--) {')
        assert 'limit--' in text; Path(d, 'load.c').write_text(text); Path(d, 'host.c').write_text(HOST)
        subprocess.run(['zig', 'cc', '-O1', '-w', f'{d}/host.c', '-o', f'{d}/host'], check=True)
        sums = {n: subprocess.run([f'{d}/host', str(n)], capture_output=True, text=True, check=True).stdout for n in (1, 50, 500)}
    (FOLDER / 'load-code.fs').write_text('\n'.join(out + ['ALIGN BASE !']) + '\n'); print('sums after n rounds', sums)


if __name__ == '__main__': main()
