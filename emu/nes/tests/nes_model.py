"""CPU (emu/6502/tests/compare.py), picture (ppu_model.py) and sound (apu_model.py) together, with nothing planned ahead: the reference for nes.fs."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '6502' / 'tests'))
from compare import OPS, accesses, step
from ppu_model import PPU
from apu_model import APU


class Cartridge:
    """Mappers 0 to 4. Nothing is copied or kept ready: each access finds its byte from the registers."""
    def __init__(self, data):
        new = data[7] & 12 == 8; self.mapper = data[6] >> 4 | (data[7] & 0xF0 if new or not any(data[12:16]) else 0); assert self.mapper < 5, 'mappers 0 to 4 only'
        at = 16 + 128 * (data[6] & 4); n = data[4] * 16384; self.prg = data[at:at + n]; self.chr = bytearray(data[at + n:at + n + data[5] * 8192] or 8192); self.chr_ram = not data[5]
        self.fixed = [0, 1, 0, 1] if data[6] & 1 else [0, 0, 1, 1]; self.bank = 0; self.conflicts = new and data[8] >> 4 == 2
        self.control, self.chr0, self.chr1, self.bank1 = 12, 0, 0, 0; self.serial = []; self.wrote = -9
        self.select = 0; self.r = [0, 2, 4, 5, 6, 7, 0, 1]; self.latch = self.count = 0; self.reload = self.on = False; self.irq_log = []; self.high = 0    # MMC3

    def rom(self, a):
        n = len(self.prg); half = a >> 14 & 1; low = a & 16383
        if self.mapper == 4:
            slot = a >> 13 & 3; last = n // 8192 - 1; slot ^= 2 if self.select & 64 and not slot & 1 else 0
            return self.prg[([self.r[6], self.r[7], last - 1, last][slot] * 8192 + (a & 8191)) % n]
        if self.mapper == 2: k = n // 16384 - 1 if half else self.bank
        elif self.mapper == 1:
            mode = self.control >> 2 & 3; outer = self.chr0 & 16 if n > 262144 else 0; b = self.bank1 & 15
            k = outer + (b & 14 | half if mode < 2 else b if half == (mode == 2) else 0 if mode == 2 else min(n // 16384, 16) - 1)
        else: k = half
        return self.prg[(k * 16384 + low) % n]

    def chr_at(self, a):
        if self.mapper == 3: return (self.bank * 8192 + a) % len(self.chr)
        if self.mapper == 4:
            b = a ^ (self.select & 128) << 5; k = self.r[b >> 11] & 254 | b >> 10 & 1 if b < 4096 else self.r[(b >> 10) - 2]
            return (k * 1024 + (a & 1023)) % len(self.chr)
        if self.mapper == 1:
            if self.control & 16: return ((self.chr1 if a & 4096 else self.chr0) * 4096 + (a & 4095)) % len(self.chr)
            return ((self.chr0 >> 1) * 8192 + a) % len(self.chr)
        return a

    def __getitem__(self, a): return self.chr[self.chr_at(a)]

    def __setitem__(self, a, b): self.chr[self.chr_at(a)] = b

    def a12(self, time, level):
        """Each dot: the counter goes on when the line rises after at least 10 low dots."""
        if not level: return
        if time - self.high >= 10:
            if not self.count or self.reload: self.count = self.latch; self.reload = False
            else: self.count -= 1
            if not self.count and self.on and not (self.irq_log and self.irq_log[-1][1]): self.irq_log.append((time, True))
        self.high = time + 1

    def irq(self, cycle): return next((line for t, line in reversed(self.irq_log) if t <= 3 * cycle), False)

    def wram(self): return self.mapper != 1 or not self.bank1 & 16

    def mirror(self): return [[0] * 4, [1] * 4, [0, 1, 0, 1], [0, 0, 1, 1]][self.control & 3] if self.mapper == 1 else self.fixed

    def write(self, a, b, cycle):
        if self.conflicts: b &= self.rom(a)
        if self.mapper in (2, 3): self.bank = b
        if self.mapper == 4:
            kind = a >> 13 & 3, a & 1
            if kind == (0, 0): self.select = b
            elif kind == (0, 1): self.r[self.select & 7] = b
            elif kind == (1, 0): self.fixed = [0, 0, 1, 1] if b & 1 else [0, 1, 0, 1]
            elif kind == (2, 0): self.latch = b
            elif kind == (2, 1): self.count = 0; self.reload = True
            elif kind == (3, 1): self.on = True
            elif kind == (3, 0):
                self.on = False
                if self.irq_log and self.irq_log[-1][1]: self.irq_log.append((3 * cycle + 1, False))        # the CPU sees it in the next cycle
        if self.mapper != 1: return
        again = cycle == self.wrote + 1; self.wrote = cycle
        if again: return
        if b & 128: self.serial = []; self.control |= 12; return
        self.serial.append(b & 1)
        if len(self.serial) == 5:
            v = sum(bit << i for i, bit in enumerate(self.serial)); self.serial = []
            setattr(self, ('control', 'chr0', 'chr1', 'bank1')[a >> 13 & 3], v)


class Memory:
    """What step() and accesses() see. Registers show the byte that the bus gave last; writes to them and to ROM do nothing here."""
    def __init__(self, cart): self.ram = bytearray(2048); self.more = bytearray(8192); self.cart = cart; self.io = {}

    def is_io(self, a): return 0x2000 <= a < 0x6000 or 0x6000 <= a < 0x8000 and not self.cart.wram()

    def __getitem__(self, a):
        if a < 0x2000: return self.ram[a & 2047]
        if a >= 0x8000: return self.cart.rom(a)
        return self.more[a - 0x6000] if a >= 0x6000 and self.cart.wram() else self.io.get(a, a >> 8)   # nothing answers: the high byte of the address

    def __setitem__(self, a, b):
        if a < 0x2000: self.ram[a & 2047] = b
        elif 0x6000 <= a < 0x8000 and self.cart.wram(): self.more[a - 0x6000] = b

    def copy(self): return Trial(self)


class Trial(dict):
    """A copy that keeps its writes to itself."""
    def __init__(self, m): self.m = m

    def __missing__(self, a): return self.m[a]


class NES:
    def __init__(self, data):
        assert data[:4] == b'NES\x1a'; self.cart = cart = Cartridge(data); self.m = Memory(cart)
        self.p = PPU(bytes(8192), cart.mirror(), cart.chr_ram); self.p.chr = cart; self.p.watch = cart.a12 if cart.mapper == 4 else None
        self.regs = [self.m[0xFFFC] + 256 * self.m[0xFFFD], 0, 0, 0, 253, 0x24]; self.now = 7
        self.take = False; self.served = -1; self.held = self.strobe = 0; self.pads = [0, 0]
        self.s = APU(lambda a: self.m[a]); self.waited = 0; self.wrote = -1; self.dma = (0, 0)

    def read(self, a, c, bus=None):
        bus = a >> 8 if bus is None else bus
        if a < 0x4000: self.p.run(3 * c); return self.p.cpu_read(a & 7)
        if a in (0x4016, 0x4017):
            n = a - 0x4016
            if self.strobe: self.pads = [self.held, 0]
            b = self.pads[n] & 1; self.pads[n] = self.pads[n] >> 1 | 128; return b | bus & 0xE0
        if a == 0x4015: self.s.run(c); return self.s.status()
        return bus

    def write(self, a, b, c, last):
        """Returns the cycles that the CPU has to wait."""
        if a < 0x4000: self.p.run(3 * c); self.p.cpu_write(a & 7, b)
        elif a == 0x4014 and last:
            first = c + 2 + c % 2
            for i in range(256):
                at = b << 8 | i; v = self.read(at, first + 2 * i) if self.m.is_io(at) else self.m[at]
                self.p.run(3 * (first + 2 * i + 1)); self.p.cpu_write(4, v)
            self.dma = (c + 1, c + 514 + c % 2); return 513 + c % 2
        elif a == 0x4016:
            if self.strobe or b & 1: self.pads = [self.held, 0]
            self.strobe = b & 1
        elif a <= 0x4013 or a in (0x4015, 0x4017): self.s.run(c); self.s.write(a & 31, b)
        elif a >= 0x8000: self.p.run(3 * c); self.s.run(c); self.cart.write(a, b, c); self.p.mirror = self.cart.mirror()
        return 0

    def edge(self, cycle):
        """The time of an NMI edge that is not served and seen in this cycle, or None. The CPU looks one dot after the access of the cycle."""
        return next((t for t in self.p.nmi_times[-3:] if t > self.served and t <= 3 * cycle), None)

    def nmi_next(self): return any(self.served < t <= 3 * self.now for t in self.p.nmi_times[-3:])

    def irq(self, cycle):
        self.s.run(cycle); self.p.run(max(self.p.time, 3 * cycle + 1)); return self.cart.irq(cycle) or next((line for t, line in reversed(self.s.irq_log) if t <= cycle), False)

    def sound_waits(self):
        """The CPU waits for bytes that the DMC has read: 4 cycles, 3 from a get cycle, about 2 inside a sprite DMA (cost); here after the instruction."""
        self.s.run(self.now)
        while self.waited < len(self.s.fetches):
            for f in self.s.fetches[self.waited:]: self.now += self.cost(f)
            self.s.run(self.now)

    def cost(self, f):
        """By the results of blargg's sprdma_and_dmc_dma tests: 2 in the cycle of the write to $4014 and inside a sprite DMA,
        except 1 three cycles before its end and 3 one cycle before; one less than usual three cycles after its end."""
        self.waited += 1; start, end = self.dma
        if f == start - 1: return 2
        if start <= f < end: return 1 if f == end - 3 else 3 if f == end - 1 else 2
        return 3 + f % 2 - (f == end + 3)

    def hold(self, c, last, write, at=None):
        """Before an access to I/O in cycle c: the wait for the DMC comes first if its byte is due in an earlier cycle or in this read cycle.
        It cannot stop the CPU in a write cycle. Returns the wait, by how much the CPU looks later at the interrupts, and the byte on the bus."""
        s = self.s; waits = later = 0; bus = None
        while True:
            while s.now < c and not s.fetches_now(): s.tick()
            f = s.now
            if f > c or not s.fetches_now() or write and f in (c, self.wrote): break
            if f == c: self.read(at, c)                         # the CPU repeats this read while it waits; controllers notice only one
            s.tick(); w = self.cost(f)
            if f == c:
                bus = s.d_buffer
                if at not in (0x4016, 0x4017):
                    for k in range(1, w - 1): self.read(at, c + k)
            if f < last: later += w
            c += w; last += w; waits += w
        if write: self.wrote = c
        return waits, later, bus

    def vector(self, start):
        """After the pushes of BRK or an interrupt: an NMI in the first four cycles takes the vector."""
        self.p.run(3 * (start + 3) + 1); at = 0xFFFE; t = self.edge(start + 3)
        if t is not None: at = 0xFFFA; self.served = t
        return self.m[at] + 256 * self.m[at + 1]

    def instruction(self): self.one(); self.sound_waits()

    def one(self):
        m, start = self.m, self.now; pc, a, x, y, s, p = self.regs
        if self.take:
            for v in (pc >> 8, pc & 255, p): m[256 + s] = v; s = (s - 1) % 256
            self.now += 7; self.take = False; self.regs = [self.vector(start), a, x, y, s, p | 4]; return
        if 0x2000 <= pc < 0x4018: raise RuntimeError(f'runs in the registers at {pc:04x}: not in this model')
        if m[pc] not in OPS: raise RuntimeError(f'opcode {m[pc]:02x} at {pc:04x}')
        name, mode = OPS[m[pc]]; length = step(m.copy(), *self.regs)[6]; stall = waits = shift = 0
        looks = {3: [start], 4: [start, start + 2]}.get(length, [start + length - 2]) if mode == 'r' else [start + length - 2]
        for c, kind, at, v in accesses(m, *self.regs, length):
            if kind == 'r' and m.is_io(at):
                w, later, bus = self.hold(start + c + waits, start + length - 1 + waits, False, at); waits += w; shift += later; m.io[at] = self.read(at, start + c + waits, bus)
        after = step(writes := m.copy(), *self.regs)                    # now with the bytes that were read
        for c, kind, at, v in accesses(m, *self.regs, length):
            if kind == 'w' and (m.is_io(at) or at >= 0x8000):
                w, later, bus = self.hold(start + c + waits, start + length - 1 + waits, True); waits += w; shift += later; stall += self.write(at, v, start + c + waits, c == length - 1)
        for at, v in writes.items(): m[at] = v
        self.regs = list(after[:6]); self.now += length + waits; looks = [c + shift for c in looks]
        if name == 'BRK': self.regs[0] = self.vector(start)
        else: self.p.run(3 * looks[-1] + 1); masked = (p if name in ('CLI', 'SEI', 'PLP') else after[5]) & 4; self.take = any(self.edge(c) is not None or not masked and self.irq(c) for c in looks)
        self.now += stall
