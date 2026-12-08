#!/usr/bin/env python3
"""Compare every official 6502 opcode with the model in this file: registers, flags, cycles and all of memory.
From the repository root: python3 emu/6502/tests/compare.py SIGMA [cases for each opcode] [seed]"""
import random, subprocess, sys, tempfile
from pathlib import Path

N, V, B, D, I, Z, C = 128, 64, 16, 8, 4, 2, 1
# mnemonic: {opcode: mode}; modes: i immediate, z zero page, zx zy, a absolute, ax ay, (x (y, A accumulator, - none
TABLE = '''ORA 01(x 05z 09i 0Da 11(y 15zx 19ay 1Dax|AND 21(x 25z 29i 2Da 31(y 35zx 39ay 3Dax|EOR 41(x 45z 49i 4Da 51(y 55zx 59ay 5Dax
ADC 61(x 65z 69i 6Da 71(y 75zx 79ay 7Dax|STA 81(x 85z 8Da 91(y 95zx 99ay 9Dax|LDA A1(x A5z A9i ADa B1(y B5zx B9ay BDax
CMP C1(x C5z C9i CDa D1(y D5zx D9ay DDax|SBC E1(x E5z E9i EDa F1(y F5zx F9ay FDax|ASL 06z 0AA 0Ea 16zx 1Eax|ROL 26z 2AA 2Ea 36zx 3Eax
LSR 46z 4AA 4Ea 56zx 5Eax|ROR 66z 6AA 6Ea 76zx 7Eax|DEC C6z CEa D6zx DEax|INC E6z EEa F6zx FEax|LDX A2i A6z AEa B6zy BEay
LDY A0i A4z ACa B4zx BCax|STX 86z 8Ea 96zy|STY 84z 8Ca 94zx|CPX E0i E4z ECa|CPY C0i C4z CCa|BIT 24z 2Ca
BPL 10r|BMI 30r|BVC 50r|BVS 70r|BCC 90r|BCS B0r|BNE D0r|BEQ F0r|JMP 4Ca 6C(|JSR 20a|RTS 60-|RTI 40-|BRK 00-|PHA 48-|PLA 68-|PHP 08-|PLP 28-
TAX AA-|TAY A8-|TXA 8A-|TYA 98-|TSX BA-|TXS 9A-|INX E8-|INY C8-|DEX CA-|DEY 88-|CLC 18-|SEC 38-|CLI 58-|SEI 78-|CLV B8-|CLD D8-|SED F8-|NOP EA-'''
OPS = {int(e[:2], 16): (g.split()[0], e[2:]) for g in TABLE.replace('\n', '|').split('|') for e in g.split()[1:]}
assert len(OPS) == 151
READ = {'i': 2, 'z': 3, 'zx': 4, 'zy': 4, 'a': 4, 'ax': 4, 'ay': 4, '(x': 6, '(y': 5}
STORE = {'z': 3, 'zx': 4, 'zy': 4, 'a': 4, 'ax': 5, 'ay': 5, '(x': 6, '(y': 6}
MODIFY = {'A': 2, 'z': 5, 'zx': 6, 'a': 6, 'ax': 7}
signed = lambda b: b - 256 if b > 127 else b


def step(m, pc, a, x, y, s, p):
    name, mode = OPS[m[pc]]
    word = lambda at: m[at] | m[(at + 1) & 65535] << 8
    b1 = m[(pc + 1) & 65535]; operand = word((pc + 1) & 65535); crossed = 0; at = None
    size = {'-': 1, 'A': 1}.get(mode, 3 if mode[0] == 'a' or mode == '(' else 2)
    nxt = (pc + size) & 65535
    if mode == 'i': at = (pc + 1) & 65535
    elif mode[0] == 'z': at = (b1 + {'z': 0, 'zx': x, 'zy': y}[mode]) % 256
    elif mode[0] == 'a':
        at = (operand + {'a': 0, 'ax': x, 'ay': y}[mode]) % 65536; crossed = at // 256 != operand // 256
    elif mode == '(x': q = (b1 + x) % 256; at = m[q] + 256 * m[(q + 1) % 256]
    elif mode == '(y': q = m[b1] + 256 * m[(b1 + 1) % 256]; at = (q + y) % 65536; crossed = at // 256 != q // 256

    def flags(value, mask=0, bits=0):
        nonlocal p
        p = p & ~(N | Z | mask) | (N if value & 128 else 0) | (Z if value % 256 == 0 else 0) | bits

    def push(v):
        nonlocal s
        m[256 + s] = v; s = (s - 1) % 256

    def pull():
        nonlocal s
        s = (s + 1) % 256; return m[256 + s]

    if name in ('STA', 'STX', 'STY'): m[at] = {'A': a, 'X': x, 'Y': y}[name[2]]; cycles = STORE[mode]
    elif name in ('ASL', 'ROL', 'LSR', 'ROR', 'INC', 'DEC'):
        v = a if mode == 'A' else m[at]; carry = p & C; cycles = MODIFY[mode]
        if name in ('ASL', 'ROL'): r = v * 2 % 256 + (carry if name == 'ROL' else 0); flags(r, C, v // 128)
        elif name in ('LSR', 'ROR'): r = v // 2 + (128 * carry if name == 'ROR' else 0); flags(r, C, v % 2)
        else: r = (v + (1 if name == 'INC' else -1)) % 256; flags(r)
        if mode == 'A': a = r
        else: m[at] = r
    elif mode == 'r':
        bit, want = {'BPL': (N, 0), 'BMI': (N, 1), 'BVC': (V, 0), 'BVS': (V, 1), 'BCC': (C, 0), 'BCS': (C, 1), 'BNE': (Z, 0), 'BEQ': (Z, 1)}[name]
        cycles = 2
        if bool(p & bit) == bool(want):
            target = (nxt + signed(b1)) % 65536; cycles = 3 + (target // 256 != nxt // 256); nxt = target
    elif mode in READ and name not in ('JMP', 'JSR'):
        v = m[at]; cycles = READ[mode] + crossed
        if name == 'LDA': a = v; flags(a)
        elif name == 'LDX': x = v; flags(x)
        elif name == 'LDY': y = v; flags(y)
        elif name == 'ORA': a |= v; flags(a)
        elif name == 'AND': a &= v; flags(a)
        elif name == 'EOR': a ^= v; flags(a)
        elif name == 'ADC':
            r = a + v + (p & C); o = not -128 <= signed(a) + signed(v) + (p & C) <= 127; a = r % 256; flags(a, C | V, (r > 255) * C | o * V)
        elif name == 'SBC':
            borrow = 1 - (p & C); r = a - v - borrow; o = not -128 <= signed(a) - signed(v) - borrow <= 127; a = r % 256; flags(a, C | V, (r >= 0) * C | o * V)
        elif name in ('CMP', 'CPX', 'CPY'): r = {'CMP': a, 'CPX': x, 'CPY': y}[name]; flags((r - v) % 256, C, (r >= v) * C)
        elif name == 'BIT': p = p & ~(N | V | Z) | v & (N | V) | (Z if a & v == 0 else 0)
    elif name == 'JMP' and mode == 'a': nxt = operand; cycles = 3
    elif name == 'JMP': nxt = m[operand] + 256 * m[operand & 0xFF00 | (operand + 1) % 256]; cycles = 5
    elif name == 'JSR':
        r = (pc + 2) % 65536; push(r >> 8); push(r & 255); nxt = b1 + 256 * m[(pc + 2) % 65536]; cycles = 6
    elif name == 'RTS': lo = pull(); nxt = (lo + 256 * pull() + 1) % 65536; cycles = 6
    elif name == 'RTI': p = pull() & ~B | 32; lo = pull(); nxt = lo + 256 * pull(); cycles = 6
    elif name == 'BRK':
        r = (pc + 2) % 65536; push(r >> 8); push(r & 255); push(p | B | 32); p |= I; nxt = word(0xFFFE); cycles = 7
    elif name in ('PHA', 'PHP'): push(a if name == 'PHA' else p | B | 32); cycles = 3
    elif name == 'PLA': a = pull(); flags(a); cycles = 4
    elif name == 'PLP': p = pull() & ~B | 32; cycles = 4
    else:
        cycles = 2
        if name == 'TAX': x = a; flags(x)
        elif name == 'TAY': y = a; flags(y)
        elif name == 'TXA': a = x; flags(a)
        elif name == 'TYA': a = y; flags(a)
        elif name == 'TSX': x = s; flags(x)
        elif name == 'TXS': s = x
        elif name in ('INX', 'DEX'): x = (x + (1 if name == 'INX' else -1)) % 256; flags(x)
        elif name in ('INY', 'DEY'): y = (y + (1 if name == 'INY' else -1)) % 256; flags(y)
        elif name[:2] in ('CL', 'SE'):
            bit = {'C': C, 'I': I, 'V': V, 'D': D}[name[2]]; p = p | bit if name[0] == 'S' else p & ~bit
        else: assert name == 'NOP', name
    return nxt, a, x, y, s, p, cycles


def main():
    sigma = str(Path(sys.argv[1]).resolve()); each = int(sys.argv[2]) if len(sys.argv) > 2 else 300; seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    rnd = random.Random(seed); m = bytearray(65536); g = 1
    for i in range(65536): g = (g * 1103515245 + 12345) & 0x7FFFFFFF; m[i] = g >> 16 & 255
    byte = lambda: rnd.choice((0, 1, 127, 128, 254, 255)) if rnd.random() < .4 else rnd.randrange(256)
    lines, want, names = [], [], []
    order = [op for op in OPS for _ in range(each)]; rnd.shuffle(order)
    for op in order:
        pc = rnd.choice((0, 1, 0x1FE, 0xFFFD, 0xFFFE, 0xFFFF, rnd.randrange(256) * 256 + rnd.choice((0, 1, 2, 125, 253, 254, 255)))) if rnd.random() < .3 else rnd.randrange(65536)
        regs = [byte(), byte(), byte(), byte(), rnd.randrange(256) & ~B | 32]; code = [op, byte(), byte()]
        for i in (2, 1, 0): m[(pc + i) & 65535] = code[i]
        lines.append(' '.join(map(str, code + [pc] + regs)) + ' T'); names.append((OPS[op], lines[-1])); want.append([*step(m, pc, *regs), 0])
    with tempfile.TemporaryDirectory() as d:
        cases = Path(d, 'cases.fs'); cases.write_text('\n'.join(lines) + '\n'); ram = Path(d, 'ram.bin')
        r = subprocess.run([sigma, 'emu/6502/tests/steps.fs', '-e', f'INCLUDE {cases}', '-e', f'S" {ram}" SAVE-RAM BYE'], capture_output=True, text=True)
        got = [l.split() for l in r.stdout.splitlines() if l.strip()]; bad = 0
        for n, w, l in zip(names, want, got):
            if list(map(str, w)) != l:
                bad += 1
                if bad <= 10: print('DIFFERENT', n, 'expected', w, 'got', l)
        same = ram.exists() and ram.read_bytes() == bytes(m)
        print(f'{len(want)} instructions, {len(got)} results, {bad} different, memory {"equal" if same else "DIFFERENT"}, seed {seed}')
        if r.returncode or len(got) != len(want) or bad or not same: print(r.stdout[-300:], r.stderr[-300:]); sys.exit(1)


if __name__ == '__main__': main()
