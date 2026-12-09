#!/usr/bin/env python3
"""Compare every official 6502 opcode with the model in this file: registers, flags, cycles and all of memory;
then every access to I/O with its cycle, and programs with IRQ and NMI at random cycles.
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
# Unofficial opcodes, without the 12 that stop the CPU. The unstable ones as in the public data SingleStepTests/65x02 (nes6502).
UNOFFICIAL = '''SLO 03(x 07z 0Fa 13(y 17zx 1Bay 1Fax|RLA 23(x 27z 2Fa 33(y 37zx 3Bay 3Fax|SRE 43(x 47z 4Fa 53(y 57zx 5Bay 5Fax
RRA 63(x 67z 6Fa 73(y 77zx 7Bay 7Fax|DCP C3(x C7z CFa D3(y D7zx DBay DFax|ISC E3(x E7z EFa F3(y F7zx FBay FFax
LAX A3(x A7z AFa B3(y B7zy BFay|SAX 83(x 87z 8Fa 97zy|SBC EBi|ANC 0Bi 2Bi|ALR 4Bi|ARR 6Bi|AXS CBi|XAA 8Bi|LXA ABi|LAS BBay
SHY 9Cax|SHX 9Eay|AHX 9Fay 93(y|TAS 9Bay|NOP 1A- 3A- 5A- 7A- DA- FA- 80i 82i 89i C2i E2i 04z 44z 64z 0Ca 14zx 34zx 54zx 74zx D4zx F4zx 1Cax 3Cax 5Cax 7Cax DCax FCax'''
table = lambda text: {int(e[:2], 16): (g.split()[0], e[2:]) for g in text.replace('\n', '|').split('|') for e in g.split()[1:]}
OFFICIAL = table(TABLE); OPS = {**OFFICIAL, **table(UNOFFICIAL)}
assert len(OFFICIAL) == 151 and len(OPS) == 244
COMBOS = {'SLO': ('ASL', 'ORA'), 'RLA': ('ROL', 'AND'), 'SRE': ('LSR', 'EOR'), 'RRA': ('ROR', 'ADC'), 'DCP': ('DEC', 'CMP'), 'ISC': ('INC', 'SBC')}
SH = ('SHY', 'SHX', 'AHX', 'TAS')
READ = {'i': 2, 'z': 3, 'zx': 4, 'zy': 4, 'a': 4, 'ax': 4, 'ay': 4, '(x': 6, '(y': 5}
STORE = {'z': 3, 'zx': 4, 'zy': 4, 'a': 4, 'ax': 5, 'ay': 5, '(x': 6, '(y': 6}
MODIFY = {'A': 2, 'z': 5, 'zx': 6, 'a': 6, 'ax': 7, 'ay': 7, '(x': 8, '(y': 8}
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

    def adc(v):
        nonlocal a
        r = a + v + (p & C); o = not -128 <= signed(a) + signed(v) + (p & C) <= 127; a = r % 256; flags(a, C | V, (r > 255) * C | o * V)

    def sbc(v):
        nonlocal a
        borrow = 1 - (p & C); r = a - v - borrow; o = not -128 <= signed(a) - signed(v) - borrow <= 127; a = r % 256; flags(a, C | V, (r >= 0) * C | o * V)

    then = None
    if name in COMBOS: name, then = COMBOS[name]
    if name in ('STA', 'STX', 'STY'): m[at] = {'A': a, 'X': x, 'Y': y}[name[2]]; cycles = STORE[mode]
    elif name == 'SAX': m[at] = a & x; cycles = STORE[mode]
    elif name in SH:
        if name == 'TAS': s = a & x
        base = (at - (x if name == 'SHY' else y)) % 65536; v = {'SHY': y, 'SHX': x, 'AHX': a & x, 'TAS': a & x}[name] & (base // 256 + 1) % 256
        m[v * 256 + at % 256 if crossed else at] = v; cycles = STORE[mode]
    elif name in ('ASL', 'ROL', 'LSR', 'ROR', 'INC', 'DEC'):
        v = a if mode == 'A' else m[at]; carry = p & C; cycles = MODIFY[mode]
        if name in ('ASL', 'ROL'): r = v * 2 % 256 + (carry if name == 'ROL' else 0); flags(r, C, v // 128)
        elif name in ('LSR', 'ROR'): r = v // 2 + (128 * carry if name == 'ROR' else 0); flags(r, C, v % 2)
        else: r = (v + (1 if name == 'INC' else -1)) % 256; flags(r)
        if mode == 'A': a = r
        else: m[at] = r
        if then == 'ORA': a |= r; flags(a)
        elif then == 'AND': a &= r; flags(a)
        elif then == 'EOR': a ^= r; flags(a)
        elif then == 'ADC': adc(r)
        elif then == 'SBC': sbc(r)
        elif then == 'CMP': flags((a - r) % 256, C, (a >= r) * C)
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
        elif name == 'ADC': adc(v)
        elif name == 'SBC': sbc(v)
        elif name == 'LAX': a = x = v; flags(a)
        elif name == 'LAS': a = x = s = v & s; flags(a)
        elif name == 'ANC': a &= v; flags(a, C, a >> 7)
        elif name == 'ALR': r = a & v; a = r >> 1; flags(a, C, r & 1)
        elif name == 'ARR': a = (a & v) >> 1 | (p & C) << 7; flags(a, C | V, (a >> 6 & 1) * C | ((a >> 6 ^ a >> 5) & 1) * V)
        elif name == 'AXS': r = a & x; x = (r - v) % 256; flags(x, C, (r >= v) * C)
        elif name == 'XAA': a = (a | 0xEE) & x & v; flags(a)
        elif name == 'LXA': a = x = (a | 0xEE) & v; flags(a)
        elif name == 'NOP': pass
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


def accesses(m, pc, a, x, y, s, p, cycles):
    """Bus accesses above page 1 as (cycle, kind, address, value), without the instruction bytes that the CPU discards."""
    name, mode = OPS[m[pc]]; at1, at2 = (pc + 1) & 65535, (pc + 2) & 65535; lo, hi = m[at1], m[at2]; out = [(0, 'r', pc, m[pc])]
    rd = lambda c, at: out.append((c, 'r', at, m[at]))
    if mode not in ('-', 'A'): rd(1, at1)
    if mode[0] == 'a' or mode == '(': rd(5 if name == 'JSR' else 2, at2)
    if name == 'BRK': rd(5, 0xFFFE); rd(6, 0xFFFF)
    if mode == '(': q = lo + 256 * hi; rd(3, q); rd(4, q & 0xFF00 | (q + 1) & 255)
    if mode in ('a', 'ax', 'ay', '(x', '(y') and name not in ('JMP', 'JSR'):
        if mode[0] == 'a': low, high, index, c = lo, hi, {'a': 0, 'ax': x, 'ay': y}[mode], 3
        elif mode == '(x': low, high, index, c = m[(lo + x) % 256], m[(lo + x + 1) % 256], 0, 5
        else: low, high, index, c = m[lo], m[(lo + 1) % 256], y, 4
        final = (256 * high + low + index) % 65536; first = 256 * high + (low + index) % 256
        writes = name in ('STA', 'ASL', 'ROL', 'LSR', 'ROR', 'INC', 'DEC', 'STX', 'STY', 'SAX') + SH + tuple(COMBOS)
        if mode in ('ax', 'ay', '(y') and (writes or first != final): rd(c, first); c += 1
        if name in ('STA', 'STX', 'STY', 'SAX'): out.append((c, 'w', final, {'A': a, 'X': x, 'Y': y, 'S': a & x}[name[2] if name != 'SAX' else 'S']))
        elif name in SH:
            v = {'SHY': y, 'SHX': x, 'AHX': a & x, 'TAS': a & x}[name] & (high + 1) % 256; out.append((c, 'w', v * 256 + final % 256 if first != final else final, v))
        else:
            rd(c, final)
            if writes:
                after = m.copy(); step(after, pc, a, x, y, s, p); out += [(c + 1, 'w', final, m[final]), (c + 2, 'w', final, after[final])]; c += 2
        assert c == cycles - 1, (name, mode, c, cycles)
    return [e for e in out if e[2] >= 512]


def program(m, irq, nmi, limit, part, pc, a, x, y, s, p):
    """Runs instructions; samples the lines in the cycles where the CPU looks, with the I flag that counts there."""
    now = 0; take = False; count = served = 0
    while now < limit:
        start = now
        if take:
            for v in (pc >> 8, pc & 255, p): m[256 + s] = v; s = (s - 1) % 256
            p |= I; now += 7; take = False; vector = 0xFFFE; served += 1
        else:
            if m[pc] not in OPS: return [pc, a, x, y, s, p, now], True, count, served
            name, mode = OPS[m[pc]]; old = p; count += 1; vector = 0xFFFE if name == 'BRK' else None
            length = step(bytearray(m), pc, a, x, y, s, p)[6]
            writes = [(start + c, at) for c, kind, at, _ in accesses(m, pc, a, x, y, s, p, length) if kind == 'w' and 0x4000 <= at < 0x8000]
            pc, a, x, y, s, p, _ = step(m, pc, a, x, y, s, p); now += length
            nmi = min([nmi] + [c for c, at in writes if at >= 0x6000]); off = min([NEVER] + [c for c, at in writes if at < 0x5000])
            if name != 'BRK':
                looks = {3: [start], 4: [start, start + 2]}.get(length, [now - 2]) if mode == 'r' else [now - 2]
                masked = (p if name == 'RTI' else old) & I
                take = any(nmi <= t or (not masked and irq <= t < off) for t in looks)
            if off < NEVER: irq = NEVER
            if any(0x5000 <= at < 0x6000 for _, at in writes): now += 20
        if vector:
            if nmi <= start + 3: vector = 0xFFFA; nmi = NEVER
            pc = m[vector] + 256 * m[vector + 1]
    return [pc, a, x, y, s, p, now], False, count, served


NEVER = 1 << 60


def compare(sigma, title, setup, lines, want, m):
    """Forth runs the lines; its output lines and its memory must be the expected ones."""
    with tempfile.TemporaryDirectory() as d:
        cases = Path(d, 'cases.fs'); cases.write_text('\n'.join(lines) + '\n'); ram = Path(d, 'ram.bin')
        r = subprocess.run([sigma, 'emu/6502/tests/steps.fs', '-e', setup, '-e', f'INCLUDE {cases}', '-e', f'S" {ram}" SAVE-RAM BYE'], capture_output=True, text=True)
        got = [l.split() for l in r.stdout.splitlines() if l.strip()]; bad = 0
        for line, w, l in zip(lines, want, got):
            if w.split() != l:
                bad += 1
                if bad <= 5: print('DIFFERENT', line, '\n expected', w, '\n got     ', ' '.join(l))
        same = ram.exists() and ram.read_bytes() == bytes(m)
        print(f'{title}: {len(want)} cases, {len(got)} results, {bad} different, memory {"equal" if same else "DIFFERENT"}')
        if r.returncode or len(got) != len(want) or bad or not same: print(r.stdout[-300:], r.stderr[-300:]); return False
    return True


def main():
    sigma = str(Path(sys.argv[1]).resolve()); each = int(sys.argv[2]) if len(sys.argv) > 2 else 300; seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    rnd = random.Random(seed); first = bytearray(65536); g = 1; ok = True; text = lambda v: ' '.join(map(str, v))
    for i in range(65536): g = (g * 1103515245 + 12345) & 0x7FFFFFFF; first[i] = g >> 16 & 255
    byte = lambda: rnd.choice((0, 1, 127, 128, 254, 255)) if rnd.random() < .4 else rnd.randrange(256)
    regs = lambda: [byte(), byte(), byte(), byte(), rnd.randrange(256) & ~B | 32]
    for title, setup in (('instructions', ''), ('I/O accesses', 'IO-MODE')):
        m = bytearray(first); lines, want = [], []; order = [op for op in OPS for _ in range(each)]; rnd.shuffle(order)
        for op in order:
            pc = rnd.choice((0, 1, 0x1FE, 0xFFFD, 0xFFFE, 0xFFFF, rnd.randrange(256) * 256 + rnd.choice((0, 1, 2, 125, 253, 254, 255)))) if rnd.random() < .3 else rnd.randrange(65536)
            r = regs(); code = [op, byte(), byte()]
            for i in (2, 1, 0): m[(pc + i) & 65535] = code[i]
            log = [f'{k} {at} {v} {c}' for c, k, at, v in accesses(m, pc, *r, step(bytearray(m), pc, *r)[6])] if setup else []
            lines.append(text(code + [pc] + r) + ' T'); want.append(text(log + [*step(m, pc, *r), 0]))
        ok &= compare(sigma, title, setup, lines, want, m)
    official = sorted(OFFICIAL); m = bytearray(official[b % 151] for b in first); lines, want = [], []; stops = count = served = 0
    for _ in range(each * 20):
        case = [rnd.choice((NEVER, rnd.randrange(60))), rnd.choice((NEVER, rnd.randrange(60))), (limit := rnd.randrange(30, 90)), rnd.randrange(limit), rnd.randrange(65536)] + regs()
        state, stop, n, k = program(m, *case); stops += stop; count += n; served += k
        lines.append(text(case) + ' P'); want.append(('error -4500 ' if stop else '') + text(state + [0]))
    ok &= compare(sigma, 'programs', text(official) + ' 151 FILL-OFFICIAL LINE-MODE', lines, want, m)
    print(f'programs: {count} instructions, {served} interrupts, {stops} stopped at an opcode that stops the CPU; seed {seed}')
    sys.exit(not ok)


if __name__ == '__main__': main()
