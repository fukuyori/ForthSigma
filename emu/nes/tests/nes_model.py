"""CPU (emu/6502/tests/compare.py) and picture (ppu_model.py) together, with nothing planned ahead: the reference for nes.fs."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '6502' / 'tests'))
from compare import OPS, accesses, step
from ppu_model import PPU


class Memory:
    """What step() and accesses() see. Registers show the byte that the bus gave last; writes to them and to ROM do nothing here."""
    def __init__(self, rom): self.ram = bytearray(2048); self.more = bytearray(8192); self.rom = rom; self.io = {}

    def __getitem__(self, a):
        if a < 0x2000: return self.ram[a & 2047]
        if a >= 0x8000: return self.rom[a & len(self.rom) - 1]
        return self.more[a - 0x6000] if a >= 0x6000 else self.io.get(a, a >> 8)   # nothing answers: the high byte of the address

    def __setitem__(self, a, b):
        if a < 0x2000: self.ram[a & 2047] = b
        elif 0x6000 <= a < 0x8000: self.more[a - 0x6000] = b

    def copy(self): return Trial(self)


class Trial(dict):
    """A copy that keeps its writes to itself."""
    def __init__(self, m): self.m = m

    def __missing__(self, a): return self.m[a]


class NES:
    def __init__(self, data):
        assert data[:4] == b'NES\x1a' and data[6] >> 4 | data[7] & 0xF0 == 0, 'mapper 0 only'
        at = 16 + 128 * (data[6] & 4); prg = data[at:at + data[4] * 16384]; at += len(prg); chr_ = data[at:at + 8192] if data[5] else None
        self.m = Memory(prg); self.p = PPU(chr_ or bytes(8192), [0, 1, 0, 1] if data[6] & 1 else [0, 0, 1, 1], not chr_)
        self.regs = [self.m[0xFFFC] + 256 * self.m[0xFFFD], 0, 0, 0, 253, 0x24]; self.now = 7
        self.take = False; self.served = -1; self.held = self.strobe = 0; self.pads = [0, 0]

    def read(self, a, c):
        if a < 0x4000: self.p.run(3 * c); return self.p.cpu_read(a & 7)
        if a in (0x4016, 0x4017):
            n = a - 0x4016
            if self.strobe: self.pads = [self.held, 0]
            b = self.pads[n] & 1; self.pads[n] = self.pads[n] >> 1 | 128; return b | 0x40
        return 0 if a == 0x4015 else a >> 8

    def write(self, a, b, c, last):
        """Returns the cycles that the CPU has to wait."""
        if a < 0x4000: self.p.run(3 * c); self.p.cpu_write(a & 7, b)
        elif a == 0x4014 and last:
            first = c + 2 + c % 2
            for i in range(256):
                at = b << 8 | i; v = self.read(at, first + 2 * i) if 0x2000 <= at < 0x6000 else self.m[at]
                self.p.run(3 * (first + 2 * i + 1)); self.p.cpu_write(4, v)
            return 513 + c % 2
        elif a == 0x4016:
            if self.strobe or b & 1: self.pads = [self.held, 0]
            self.strobe = b & 1
        return 0

    def edge(self, cycle):
        """The time of an NMI edge that is not served and seen in this cycle, or None. The CPU looks one dot after the access of the cycle."""
        return next((t for t in self.p.nmi_times[-3:] if t > self.served and t <= 3 * cycle), None)

    def vector(self, start):
        """After the pushes of BRK or an interrupt: an NMI in the first four cycles takes the vector."""
        self.p.run(3 * (start + 3) + 1); at = 0xFFFE; t = self.edge(start + 3)
        if t is not None: at = 0xFFFA; self.served = t
        return self.m[at] + 256 * self.m[at + 1]

    def instruction(self):
        m, start = self.m, self.now; pc, a, x, y, s, p = self.regs
        if self.take:
            for v in (pc >> 8, pc & 255, p): m[256 + s] = v; s = (s - 1) % 256
            self.now += 7; self.take = False; self.regs = [self.vector(start), a, x, y, s, p | 4]; return
        if 0x2000 <= pc < 0x4018: raise RuntimeError(f'runs in the registers at {pc:04x}: not in this model')
        if m[pc] not in OPS: raise RuntimeError(f'opcode {m[pc]:02x} at {pc:04x}')
        name, mode = OPS[m[pc]]; length = step(m.copy(), *self.regs)[6]; stall = 0; done = False
        looks = {3: [start], 4: [start, start + 2]}.get(length, [start + length - 2]) if mode == 'r' else [start + length - 2]
        for c, kind, at, v in accesses(m, *self.regs, length):
            if kind == 'r' and 0x2000 <= at < 0x6000: m.io[at] = self.read(at, start + c)
        after = step(writes := m.copy(), *self.regs)                    # now with the bytes that were read
        for c, kind, at, v in accesses(m, *self.regs, length):
            if kind == 'w' and 0x2000 <= at < 0x6000: stall += self.write(at, v, start + c, c == length - 1)
        for at, v in writes.items(): m[at] = v
        self.regs = list(after[:6]); self.now += length
        if name == 'BRK': self.regs[0] = self.vector(start)
        else: self.p.run(3 * looks[-1] + 1); self.take = any(self.edge(c) is not None for c in looks)
        self.now += stall
