# Minimal AVR disassembler for reading code around a word address.
# Usage: python3 avrdis.py ROM.hex WORDPC [BEFORE] [AFTER]
import sys
def load(path):
    mem = bytearray(b'\xff' * 32768); base = 0
    for l in open(path):
        l = l.strip()
        if not l.startswith(':'): continue
        b = bytes.fromhex(l[1:]); n, a, t = b[0], b[1] << 8 | b[2], b[3]
        if t == 0: mem[base + a:base + a + n] = b[4:4 + n]
        elif t == 2: base = (b[4] << 8 | b[5]) << 4
        elif t == 4: base = (b[4] << 8 | b[5]) << 16
    return mem
IO = {0x3f: 'SREG', 0x3d: 'SPL', 0x3e: 'SPH', 0x2c: 'SPCR', 0x2d: 'SPSR', 0x2e: 'SPDR', 0x03: 'PINB', 0x04: 'DDRB', 0x05: 'PORTB',
      0x06: 'PINC', 0x07: 'DDRC', 0x08: 'PORTC', 0x09: 'PIND', 0x0a: 'DDRD', 0x0b: 'PORTD', 0x0c: 'PINE', 0x0d: 'DDRE', 0x0e: 'PORTE',
      0x0f: 'PINF', 0x10: 'DDRF', 0x11: 'PORTF', 0x1f: 'EECR', 0x20: 'EEDR', 0x21: 'EEARL', 0x22: 'EEARH', 0x35: 'MCUCR', 0x15: 'TIFR0', 0x16: 'TIFR1'}
DATA = {0x80: 'TCCR1A', 0x81: 'TCCR1B', 0x82: 'TCCR1C', 0x84: 'TCNT1L', 0x85: 'TCNT1H', 0x86: 'ICR1L', 0x87: 'ICR1H', 0x88: 'OCR1AL', 0x89: 'OCR1AH',
        0x8a: 'OCR1BL', 0x8b: 'OCR1BH', 0x6f: 'TIMSK1', 0x90: 'TCCR3A', 0x91: 'TCCR3B', 0xc0: 'TCCR4A', 0xc1: 'TCCR4B', 0x44: 'TCCR0A', 0x45: 'TCCR0B'}
BR = ['brcs', 'breq', 'brmi', 'brvs', 'brlt', 'brhs', 'brts', 'brie']; BRC = ['brcc', 'brne', 'brpl', 'brvc', 'brge', 'brhc', 'brtc', 'brid']
def dis(mem, pc):
    w = lambda p: mem[2 * p] | mem[2 * p + 1] << 8
    o = w(pc); d = o >> 4 & 31; r = (o >> 5 & 16) | (o & 15); K = (o >> 4 & 0xf0) | (o & 15); dh = 16 + (o >> 4 & 15)
    io = lambda a: IO.get(a, hex(a)); da = lambda a: DATA.get(a, IO.get(a - 0x20, hex(a)) if 0x20 <= a < 0x60 else hex(a))
    if o == 0: return 1, 'nop'
    if o == 0x9508: return 1, 'ret'
    if o == 0x9518: return 1, 'reti'
    if o == 0x9478: return 1, 'sei'
    if o == 0x94f8: return 1, 'cli'
    if o == 0x95c8: return 1, 'lpm'
    if o == 0x9409: return 1, 'ijmp'
    if o == 0x9509: return 1, 'icall'
    if o & 0xfe0e == 0x940c: return 2, f'jmp {w(pc + 1):#x}'
    if o & 0xfe0e == 0x940e: return 2, f'call {w(pc + 1):#x}'
    if o & 0xfe0f == 0x9200: return 2, f'sts {da(w(pc + 1))},r{d}'
    if o & 0xfe0f == 0x9000: return 2, f'lds r{d},{da(w(pc + 1))}'
    if o & 0xf000 == 0xe000: return 1, f'ldi r{dh},{K:#x}'
    if o & 0xf800 == 0xb800: return 1, f'out {io((o >> 5 & 0x30) | (o & 15))},r{d}'
    if o & 0xf800 == 0xb000: return 1, f'in r{d},{io((o >> 5 & 0x30) | (o & 15))}'
    for m, v, n in ((0xff00, 0x9a00, 'sbi'), (0xff00, 0x9800, 'cbi'), (0xff00, 0x9b00, 'sbis'), (0xff00, 0x9900, 'sbic')):
        if o & m == v: return 1, f'{n} {io(o >> 3 & 31)},{o & 7}'
    if o & 0xfe08 == 0xfe00: return 1, f'sbrs r{d},{o & 7}'
    if o & 0xfe08 == 0xfc00: return 1, f'sbrc r{d},{o & 7}'
    if o & 0xfe08 == 0xfa00: return 1, f'bst r{d},{o & 7}'
    if o & 0xfe08 == 0xf800: return 1, f'bld r{d},{o & 7}'
    if o & 0xf000 == 0xc000: k = o & 0xfff; k -= 0x1000 if k & 0x800 else 0; return 1, f'rjmp {pc + 1 + k:#x}'
    if o & 0xf000 == 0xd000: k = o & 0xfff; k -= 0x1000 if k & 0x800 else 0; return 1, f'rcall {pc + 1 + k:#x}'
    if o & 0xf800 == 0xf000 or o & 0xf800 == 0xf400:
        k = o >> 3 & 0x7f; k -= 0x80 if k & 0x40 else 0
        return 1, f'{(BR if o & 0x400 == 0 else BRC)[o & 7]} {pc + 1 + k:#x}'
    two = {0x0c00: 'add', 0x1c00: 'adc', 0x1800: 'sub', 0x0800: 'sbc', 0x2000: 'and', 0x2800: 'or', 0x2400: 'eor', 0x2c00: 'mov', 0x1400: 'cp', 0x0400: 'cpc', 0x1000: 'cpse', 0x9c00: 'mul'}
    if o & 0xfc00 in two: return 1, f'{two[o & 0xfc00]} r{d},r{r}'
    imm = {0x3000: 'cpi', 0x5000: 'subi', 0x4000: 'sbci', 0x6000: 'ori', 0x7000: 'andi'}
    if o & 0xf000 in imm: return 1, f'{imm[o & 0xf000]} r{dh},{K:#x}'
    if o & 0xff00 == 0x0100: return 1, f'movw r{(o >> 4 & 15) * 2},r{(o & 15) * 2}'
    if o & 0xff00 == 0x9600: return 1, f'adiw r{24 + (o >> 3 & 6)},{(o >> 2 & 0x30) | (o & 15)}'
    if o & 0xff00 == 0x9700: return 1, f'sbiw r{24 + (o >> 3 & 6)},{(o >> 2 & 0x30) | (o & 15)}'
    one = {0x0: 'com', 0x1: 'neg', 0x2: 'swap', 0x3: 'inc', 0x5: 'asr', 0x6: 'lsr', 0x7: 'ror', 0xa: 'dec'}
    if o & 0xfe00 == 0x9400 and o & 15 in one: return 1, f'{one[o & 15]} r{d}'
    if o & 0xfe0f == 0x920f: return 1, f'push r{d}'
    if o & 0xfe0f == 0x900f: return 1, f'pop r{d}'
    ldst = {0xc: 'X', 0xd: 'X+', 0xe: '-X', 0x9: 'Y+', 0xa: '-Y', 0x1: 'Z+', 0x2: '-Z', 0x4: 'lpm Z', 0x5: 'lpm Z+'}
    if o & 0xfc00 == 0x9000 and o & 15 in ldst:
        m = ldst[o & 15]
        if m.startswith('lpm'): return 1, f'lpm r{d},{m[4:]}'
        return 1, (f'ld r{d},{m}' if o & 0x200 == 0 else f'st {m},r{d}')
    if o & 0xd000 == 0x8000:
        q = (o >> 8 & 0x20) | (o >> 7 & 0x18) | (o & 7); p = 'Y' if o & 8 else 'Z'
        return 1, (f'ldd r{d},{p}+{q}' if o & 0x200 == 0 else f'std {p}+{q},r{d}')
    return 1, f'.word {o:#06x}'
if __name__ == '__main__':
    mem = load(sys.argv[1]); pc = int(sys.argv[2], 0)
    before = int(sys.argv[3]) if len(sys.argv) > 3 else 20; after = int(sys.argv[4]) if len(sys.argv) > 4 else 8
    p = max(0, pc - before)
    while p <= pc + after:
        n, t = dis(mem, p); print(('=> ' if p == pc else '   ') + f'{p:#06x}: {t}'); p += n
