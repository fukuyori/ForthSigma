#!/usr/bin/env python3
"""Compare experiments/cpu/arm7.fs with https://github.com/SingleStepTests/ARM7TDMI (MIT License, e3097d8; not in this repository).
From the repository root: python3 experiments/cpu/arm7_public.py SIGMA FOLDER; the first 4 MB of each file are downloaded when missing.
Registers, flags, the next address and all data accesses are compared, not the cycles. The prototype has one set of registers, so only
cases in the modes user and system count. Left out, too: what the prototype does not have, and what only an assembler by hand would write."""
import re, subprocess, sys, tempfile, urllib.request
from pathlib import Path
from struct import unpack_from

SOURCE = 'https://raw.githubusercontent.com/SingleStepTests/ARM7TDMI/e3097d88d428752736b949d94c094d5da50f0db6/v1/'
FILES = '''arm_b_bl arm_bx arm_data_proc_immediate arm_data_proc_immediate_shift arm_ldm_stm arm_ldr_str_immediate_offset arm_ldr_str_register_offset arm_ldrh_strh arm_ldrsb_ldrsh arm_mul_mla
thumb_add_cmp_mov_hi thumb_add_sp_or_pc thumb_add_sub thumb_add_sub_sp thumb_b thumb_bcc thumb_bl_blx_prefix thumb_bl_suffix thumb_bx thumb_data_proc thumb_ldm_stm thumb_ldr_pc_rel thumb_ldr_str_imm_offset
thumb_ldr_str_reg_offset thumb_ldr_str_sp_rel thumb_ldrb_strb_imm_offset thumb_ldrh_strh_imm_offset thumb_ldrh_strh_reg_offset thumb_ldrsb_strb_reg_offset thumb_ldrsh_ldrsb_reg_offset
thumb_lsl_lsr_asr thumb_mov_cmp_add_sub thumb_push_pop'''.split()
FORTH = '''CREATE CODE-CELL 8 ALLOT CREATE GIVEN 64 CELLS ALLOT VARIABLE GIVEN#
: G ( value -- ) GIVEN GIVEN# @ CELLS + ! 1 GIVEN# +! ; VARIABLE TAKEN
: IO-R ( address size -- value ) ." r " . . GIVEN TAKEN @ CELLS + @ 1 TAKEN +! ; : IO-W ( value address size -- ) ." w " . . . ;
' IO-R IO-READ-XT ! ' IO-W IO-WRITE-XT !
: R! ( r15 ... r0 -- ) 16 0 DO REGS I CELLS + ! LOOP ;
: ONE ( opcode pc thumb nzcv -- ) FLAGS! THUMB ! DUP NEXT-PC ! CODE-CELL SWAP - CODE-OFFSET ! CODE-CELL L! 1 CODE-COST ! 0 CYCLES ! 0 TAKEN !
 ['] RUN CATCH-RUN 0 GIVEN# ! ;
'''.replace("['] RUN CATCH-RUN", "CR 1 ['] RUN CATCH ?DUP IF NIP .\" stop \" . ELSE .\" : \" 15 0 DO REGS I CELLS + @ . LOOP NEXT-PC @ . THUMB @ . FLAGS@ . THEN")


def cases(data):
    count = unpack_from('<I', data, 4)[0]; at = 8
    for _ in range(count):
        if at + 4 > len(data): return
        size = unpack_from('<i', data, at)[0]
        if at + size > len(data): return
        p = at + 4; s = []
        for _ in range(2): n = unpack_from('<i', data, p)[0]; v = unpack_from('<40I', data, p + 8); s.append((v[:16], v[31])); p += n
        n, _, k = unpack_from('<3i', data, p); tr = [unpack_from('<6I', data, p + 12 + 24 * i) for i in range(k)]; p += n
        op, base = unpack_from('<2I', data, p + 8); at += size; yield s[0], s[1], tr, op, base


def leave_out(name, op):
    rn, rd = op >> 16 & 15, op >> 12 & 15; load = op >> 20 & 1
    if name.startswith('arm_data'): return rd == 15 and op >> 20 & 1 and 'S with R15'
    if name == 'arm_ldm_stm': return (op >> 22 & 1 and 'user registers') or (not op & 0xFFFF and 'empty list') or (op >> rn & 1 and 'base in the list') or (rn == 15 and 'base R15') or (not load and op >> 15 & 1 and 'stores R15')
    if name.startswith('arm_ld'): return (not op >> 24 & 1 and op >> 21 & 1 and 'user mode') or (rd == 15 and 'R15') or (rn == 15 and (op >> 21 & 1 or not op >> 24 & 1) and 'base R15')
    if name == 'arm_mul_mla': return (15 in (rn, rd, op & 15, op >> 8 & 15) and 'R15') or (op >> 20 & 1 and op >> 21 & 1 and 'MLAS')
    if name == 'thumb_ldm_stm': return (not op & 255 and 'empty list') or (op >> (op >> 8 & 7) & 1 and 'base in the list')
    if name == 'thumb_push_pop': return not op & 0x1FF and 'empty list'


def main():
    sigma, folder = sys.argv[1], Path(sys.argv[2]); folder.mkdir(parents=True, exist_ok=True); total = bad = 0; reasons = {}
    for name in FILES:
        f = folder / (name + '.bin')
        if not f.exists(): f.write_bytes(urllib.request.urlopen(urllib.request.Request(SOURCE + name + '.json.bin', headers={'Range': 'bytes=0-3999999', 'Accept-Encoding': 'identity'})).read())
        out, want = [FORTH], []
        for (r, cpsr), (r2, cpsr2), tr, op, base in cases(f.read_bytes()):
            t = cpsr >> 5 & 1
            if cpsr & 31 not in (16, 31): continue
            why = leave_out(name, op) or (r[15] > 0xFFFFFF00 and 'end of memory')
            if why: reasons[why] = reasons.get(why, 0) + 1; continue
            if cpsr >> 30 == 3: continue                       # N with Z cannot come from a result
            io = [x for x in tr if x[0] & 3 in (1, 2)]; t2 = cpsr2 >> 5 & 1
            out += [f'{x[3]} G' for x in io if x[0] == 1] + [' '.join(map(str, reversed(r))) + f' R! {op} {r[15] - (4 if t else 8)} {t} {cpsr >> 28} ONE']
            flags = cpsr2 >> 28
            want.append(([('r', x[1], x[2] & -x[1]) if x[0] == 1 else ('w', x[1], x[2] & -x[1], x[3] & (1 << 8 * x[1]) - 1) for x in io], list(r2[:15]) + [r2[15] - (4 if t2 else 8) & (0xFFFFFFFF if t2 else 0xFFFFFFFC),   # the data keep bit 1 of an ARM address
                          t2, flags], op, tr))
        with tempfile.NamedTemporaryFile('w', suffix='.fs') as d:
            d.write('\n'.join(out) + '\n'); d.flush(); r = subprocess.run([sigma, 'experiments/cpu/arm7.fs', '-e', f'INCLUDE {d.name}', '-e', 'CR BYE'], capture_output=True, text=True)
        lines = [l for l in r.stdout.splitlines() if re.match(r'(r |w |: |stop )', l)]; wrong = stopped = 0
        for l, (io, state, op, tr) in zip(lines, want):
            if 'stop -4500' in l: stopped += 1; continue
            if 'stop' in l: wrong += 1; print(name, f'{op:08x}', l); continue
            words = l.split(':')[0].split(); i = 0; log = []
            while i < len(words): k = 3 if words[i] == 'r' else 4; x = list(map(int, words[i + 1:i + k])); log.append((words[i], x[0], x[1]) + ((x[2] & (1 << 8 * x[0]) - 1,) if k == 4 else ())); i += k
            got = list(map(int, l.split(':')[1].split())); mask = 13 if name == 'arm_mul_mla' or name == 'thumb_data_proc' and op >> 6 & 15 == 13 else 15   # MUL leaves C open
            if log != io or got[:-1] != state[:-1] or (got[-1] ^ state[-1]) & mask:
                wrong += 1
                if wrong == 1: print(f'{name} {op:08x}\n  got  {log} {got}\n  want {io} {state}')
        if len(lines) != len(want): wrong += 1; print(name, len(lines), 'of', len(want), 'results', r.stdout[-300:], r.stderr[-300:])
        print(f'{name:32} {len(want):5} cases, {stopped:4} not in the prototype, {wrong} different'); total += len(want) - stopped; bad += wrong
    print('left out:', reasons); print(f'{total} cases, {bad} different'); sys.exit(bool(bad))


if __name__ == '__main__': main()
