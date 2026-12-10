"""A plain model of the ZX Spectrum 48K, written apart from emu/zx/zx.fs, for compare_zx.py.

It knows only the Z80 instructions that compare_zx.py puts in its programs (see OPS); test_model.py checks them,
T-state by T-state, against the public data of SingleStepTests/z80. Everything is worked out T-state by T-state:
- Wait states: in the 192 lines of the screen, from T-state 14335 of the picture, for 128 T-states of each
  224: 6 5 4 3 2 1 0 0. A memory cycle at $4000-$7FFF waits at its start; a cycle without memory, at each of its
  T-states. Ports as in Fuse: see io_cycle.
- The picture is made at the end from the memory at the start and the list of writes: each group of 8 dots
  shows what was there before T-state 8948 + 224 * line + 4 * group.
- Floating bus: from T-state 14338 of the picture, in each line, 16 times: bitmap, attribute, the next bitmap,
  the next attribute, then 4 T-states of 255.
- Sound: sample n (counted from the start, 48000 a second) shows bit 4 of the last write to the ULA before
  T-state n * 3500000 // 48000.
"""

FRAME = 69888
CONTENDED = [6, 5, 4, 3, 2, 1, 0, 0]


def wait(t):
    t -= 14335
    if t < 0 or t // 224 >= 192 or t % 224 >= 128: return 0
    return CONTENDED[t % 8]


def contended(address): return 0x4000 <= address < 0x8000


def screen_address(line, col): return 0x4000 | (line & 0xC0) << 5 | (line & 7) << 8 | (line & 0x38) << 2 | col


def parity(v): return bin(v).count('1') % 2 == 0


def sz53(v): return (v & 0xA8) | (0x40 if v == 0 else 0)


class Machine:
    def __init__(self, rom, keys=None):
        self.mem = bytearray(65536); self.mem[:16384] = rom
        self.t = 0; self.base = 0; self.frames = 0
        self.a = self.f = 0xFF; self.b = self.c = self.d = self.e = self.h = self.l = 0
        self.ix = self.iy = 0; self.sp = 0xFFFF; self.pc = 0; self.i = 0; self.r = 0; self.wz = 0
        self.iff1 = self.iff2 = 0; self.im = 0; self.halted = False; self.after_ei = False
        self.ula = 0; self.border = 0; self.keys = [31] * 8
        self.writes = []; self.border_changes = []; self.start_mem = bytes(self.mem); self.start_border = 0
        self.beeper = []          # (tick, bit 4), all of them
        self.reads = []           # values of IN, for the comparison
        self.samples_done = 0; self.pending = []
        self.trace = None         # test_model.py: the address of each T-state, without wait states
        self.port_value = None    # test_model.py: what every port gives

    # ---- registers
    def get16(self, name):
        if name == 'sp': return self.sp
        if name == 'ix': return self.ix
        if name == 'af': return self.a << 8 | self.f
        return getattr(self, name[0]) << 8 | getattr(self, name[1])

    def set16(self, name, v):
        v &= 0xFFFF
        if name == 'sp': self.sp = v
        elif name == 'ix': self.ix = v
        elif name == 'af': self.a, self.f = v >> 8, v & 255
        else: setattr(self, name[0], v >> 8); setattr(self, name[1], v & 255)

    # ---- bus cycles
    def contend(self, address):
        if self.trace is None and contended(address): self.t += wait(self.t)

    def note(self, *addresses):
        if self.trace is not None: self.trace += addresses

    def m1(self):
        self.contend(self.pc); v = self.mem[self.pc]; self.note(self.pc, self.pc, self.i << 8 | self.r, self.i << 8 | self.r)
        self.pc = (self.pc + 1) & 0xFFFF; self.t += 4
        self.r = (self.r & 0x80) | ((self.r + 1) & 0x7F); return v

    def rd(self, address):
        self.contend(address); self.t += 3; self.note(address, address, address); return self.mem[address]

    def wr(self, address, v):
        self.contend(address); self.t += 3; self.note(address, address, address)
        if address >= 0x4000 or self.trace is not None:
            if address < 0x5B00: self.writes.append((self.t, address, v))
            self.mem[address] = v

    def idle(self, address, n):
        for _ in range(n): self.contend(address); self.t += 1; self.note(address)

    def ir(self): return self.i << 8 | ((self.r - 1) & 0x7F) | (self.r & 0x80)

    def imm(self):
        v = self.rd(self.pc); self.pc = (self.pc + 1) & 0xFFFF; return v

    def imm16(self): lo = self.imm(); return self.imm() << 8 | lo

    def push(self, v):
        self.sp = (self.sp - 1) & 0xFFFF; self.wr(self.sp, v >> 8); self.sp = (self.sp - 1) & 0xFFFF; self.wr(self.sp, v & 255)

    def pop(self):
        lo = self.rd(self.sp); self.sp = (self.sp + 1) & 0xFFFF; hi = self.rd(self.sp); self.sp = (self.sp + 1) & 0xFFFF
        return hi << 8 | lo

    # ---- ports, as Fuse does them: one T-state (with a wait at $40-$7F), then for the ULA (even ports) a wait
    # and 2, otherwise at $40-$7F wait 1 wait 1 wait, else 2; the read comes there, then 1 more T-state.
    # A write comes after the first T-state.
    def io_cycle(self, port, value=None):
        high = contended(port) and self.trace is None; self.note(port, port, port, port)
        if high: self.t += wait(self.t)
        self.t += 1
        if value is not None: self.port_write(port, value)
        if port & 1 == 0: self.t += wait(self.t); self.t += 2
        elif high:
            for k in range(3):
                self.t += wait(self.t)
                if k < 2: self.t += 1
        else: self.t += 2
        result = self.port_read(port) if value is None else None
        self.t += 1; return result

    def port_read(self, port):
        if self.port_value is not None: return self.port_value
        if port & 1 == 0:
            v = 0xFF if self.ula & 0x10 else 0xBF
            for row in range(8):
                if not port >> 8 & 1 << row: v &= 0xE0 | self.keys[row]
            return v
        d = self.t - 14338
        if d < 0 or d // 224 >= 192: return 0xFF
        line, x = d // 224, d % 224
        if x >= 128 or x % 8 >= 4: return 0xFF
        col = x // 8 * 2 + (x % 8 >> 1)
        return self.mem[screen_address(line, col) if x % 2 == 0 else 0x5800 + line // 8 * 32 + col]

    def port_write(self, port, v):
        if port & 1 or self.trace is not None: return
        self.pending += self.sound(self.base + min(self.t, FRAME))
        self.ula = v; self.border_changes.append((self.t, v & 7)); self.beeper.append((self.base + self.t, v >> 4 & 1))

    # ---- flags
    def inc8(self, v):
        r = (v + 1) & 255; self.f = (self.f & 1) | sz53(r) | (0x10 if r & 15 == 0 else 0) | (4 if r == 0x80 else 0); return r

    def dec8(self, v):
        r = (v - 1) & 255; self.f = (self.f & 1) | sz53(r) | (0x10 if r & 15 == 15 else 0) | (4 if r == 0x7F else 0) | 2; return r

    def alu(self, op, n):
        a = self.a
        if op in (0, 1, 2, 3, 7):      # ADD ADC SUB SBC CP
            c = self.f & 1 if op in (1, 3) else 0
            if op in (0, 1):
                r = a + n + c; h = (a & 15) + (n & 15) + c > 15; v = (~(a ^ n) & (a ^ r) & 0x80) != 0; nf = 0
            else:
                r = a - n - c; h = (a & 15) - (n & 15) - c < 0; v = ((a ^ n) & (a ^ r) & 0x80) != 0; nf = 2
            res = r & 255
            f = sz53(res) | (0x10 if h else 0) | (4 if v else 0) | nf | (1 if r & 0x100 else 0)
            if op == 7: f = (f & ~0x28) | (n & 0x28)
            else: self.a = res
            self.f = f
        else:
            res = {4: a & n, 5: a ^ n, 6: a | n}[op]; self.a = res
            self.f = sz53(res) | (4 if parity(res) else 0) | (0x10 if op == 4 else 0)

    # ---- instructions: compare_zx.py uses only these
    def reg8(self, r):
        return self.rd(self.get16('hl')) if r == 6 else getattr(self, 'bcdehl_a'[r])

    def step(self):
        op = self.m1()
        if op == 0x00: return
        if op & 0xC7 == 0x06 and op != 0x36: setattr(self, 'bcdehl_a'[op >> 3], self.imm()); return
        if op in (0x01, 0x11, 0x21, 0x31): self.set16(['bc', 'de', 'hl', 'sp'][op >> 4], self.imm16()); return
        if op == 0x36: n = self.imm(); self.wr(self.get16('hl'), n); return
        if 0x40 <= op < 0x80 and op != 0x76:
            src, dst = op & 7, op >> 3 & 7
            if dst == 6: self.wr(self.get16('hl'), getattr(self, 'bcdehl_a'[src])); return
            setattr(self, 'bcdehl_a'[dst], self.reg8(src)); return
        if op == 0x3A: nn = self.imm16(); self.a = self.rd(nn); self.wz = (nn + 1) & 0xFFFF; return
        if op == 0x32: nn = self.imm16(); self.wr(nn, self.a); self.wz = self.a << 8 | ((nn + 1) & 255); return
        if op in (0x03, 0x13, 0x23, 0x0B, 0x1B, 0x2B):
            self.idle(self.ir(), 2); name = ['bc', 'de', 'hl'][op >> 4 & 3]
            self.set16(name, self.get16(name) + (1 if op & 8 == 0 else -1)); return
        if op & 0xC7 in (0x04, 0x05) and op not in (0x34, 0x35):
            name = 'bcdehl_a'[op >> 3]; setattr(self, name, (self.inc8 if op & 1 == 0 else self.dec8)(getattr(self, name))); return
        if op in (0x34, 0x35):
            hl = self.get16('hl'); v = self.rd(hl); self.idle(hl, 1); self.wr(hl, self.inc8(v) if op == 0x34 else self.dec8(v)); return
        if 0x80 <= op < 0xC0: self.alu(op >> 3 & 7, self.reg8(op & 7)); return
        if op & 0xC7 == 0xC6: self.alu(op >> 3 & 7, self.imm()); return
        if op == 0xD3:
            n = self.imm(); port = self.a << 8 | n; self.wz = self.a << 8 | ((n + 1) & 255); self.io_cycle(port, self.a); return
        if op == 0xDB:
            n = self.imm(); port = self.a << 8 | n; self.wz = (port + 1) & 0xFFFF; self.a = self.io_cycle(port); self.reads.append(self.a); return
        if op == 0x18: self.jr(True); return
        if op in (0x20, 0x28, 0x30, 0x38):
            cond = [not self.f & 64, self.f & 64, not self.f & 1, self.f & 1][op >> 3 & 3]; self.jr(cond); return
        if op == 0x10:
            self.idle(self.ir(), 1); self.b = (self.b - 1) & 255; self.jr(self.b != 0); return
        if op == 0xC3: self.pc = self.wz = self.imm16(); return
        if op == 0xCD:
            nn = self.imm16(); self.idle((self.pc - 1) & 0xFFFF, 1); self.push(self.pc); self.pc = self.wz = nn; return
        if op == 0xC9: self.pc = self.wz = self.pop(); return
        if op in (0xC5, 0xD5, 0xE5, 0xF5): self.idle(self.ir(), 1); self.push(self.get16(['bc', 'de', 'hl', 'af'][op >> 4 & 3])); return
        if op in (0xC1, 0xD1, 0xE1, 0xF1): self.set16(['bc', 'de', 'hl', 'af'][op >> 4 & 3], self.pop()); return
        if op == 0xE3:
            lo = self.rd(self.sp); hi = self.rd((self.sp + 1) & 0xFFFF); self.idle((self.sp + 1) & 0xFFFF, 1)
            self.wr((self.sp + 1) & 0xFFFF, self.h); self.wr(self.sp, self.l); self.idle(self.sp, 2)
            self.h, self.l = hi, lo; self.wz = hi << 8 | lo; return
        if op == 0xF3: self.iff1 = self.iff2 = 0; return
        if op == 0xFB: self.iff1 = self.iff2 = 1; self.after_ei = True; return
        if op == 0x76: self.halted = True; return
        if op == 0xCB:
            op2 = self.m1(); bit = 1 << (op2 >> 3 & 7)
            if op2 & 0xC0 != 0x40: raise ValueError(f'CB {op2:02X}')
            if op2 & 7 == 6:
                hl = self.get16('hl'); v = self.rd(hl); self.idle(hl, 1); xy = self.wz >> 8
            else: v = getattr(self, 'bcdehl_a'[op2 & 7]); xy = v
            z = v & bit == 0
            self.f = (self.f & 1) | 0x10 | (0x44 if z else 0) | (0x80 if bit == 0x80 and not z else 0) | (xy & 0x28); return
        if op == 0xDD:
            op2 = self.m1()
            if op2 == 0x21: self.ix = self.imm16(); return
            if op2 == 0x7E:
                d = self.imm(); self.idle((self.pc - 1) & 0xFFFF, 5); address = (self.ix + (d ^ 0x80) - 0x80) & 0xFFFF
                self.wz = address; self.a = self.rd(address); return
            raise ValueError(f'DD {op2:02X}')
        if op == 0xED:
            op2 = self.m1()
            if op2 == 0x78:
                bc = self.get16('bc'); self.wz = (bc + 1) & 0xFFFF; v = self.io_cycle(bc); self.a = v; self.reads.append(v)
                self.f = (self.f & 1) | sz53(v) | (4 if parity(v) else 0); return
            if op2 == 0x79: bc = self.get16('bc'); self.wz = (bc + 1) & 0xFFFF; self.io_cycle(bc, self.a); return
            if op2 == 0x47: self.idle(self.ir(), 1); self.i = self.a; return
            if op2 in (0x56, 0x5E): self.im = 1 if op2 == 0x56 else 2; return
            if op2 in (0xA0, 0xB0):
                hl, de = self.get16('hl'), self.get16('de'); v = self.rd(hl); self.wr(de, v); self.idle(de, 2)
                n = (v + self.a) & 255; bc = (self.get16('bc') - 1) & 0xFFFF; self.set16('bc', bc)
                self.f = (self.f & 0xC1) | (n & 8) | (n & 2) << 4 | (4 if bc else 0)
                self.set16('hl', hl + 1); self.set16('de', de + 1)
                if op2 == 0xB0 and bc:
                    self.idle(de, 5); self.pc = (self.pc - 2) & 0xFFFF; self.wz = (self.pc + 1) & 0xFFFF
                    self.f = (self.f & 0xD7) | (self.pc >> 8 & 0x28)
                return
            raise ValueError(f'ED {op2:02X}')
        raise ValueError(f'{op:02X} at {self.pc - 1:04X}')

    def jr(self, cond):
        d = self.imm()
        if cond:
            self.idle((self.pc - 1) & 0xFFFF, 5); self.pc = self.wz = (self.pc + (d ^ 0x80) - 0x80) & 0xFFFF

    def interrupt(self):
        self.halted = False; self.iff1 = self.iff2 = 0; self.r = (self.r & 0x80) | ((self.r + 1) & 0x7F); self.t += 7
        self.push(self.pc)
        if self.im == 2:
            v = self.i << 8 | 0xFF; lo = self.rd(v); hi = self.rd((v + 1) & 0xFFFF); self.pc = hi << 8 | lo
        else: self.pc = 0x38
        self.wz = self.pc

    # ---- one picture
    def frame(self):
        self.writes = []; self.border_changes = []; self.start_mem = bytes(self.mem[0x4000:0x5B00]); self.start_border = self.border
        while self.t < FRAME:
            if self.iff1 and self.t < 32 and not self.after_ei: self.interrupt(); continue
            self.after_ei = False
            if self.halted:
                while True:
                    self.contend(self.pc); self.t += 4; self.r = (self.r & 0x80) | ((self.r + 1) & 0x7F)
                    if self.t >= FRAME: break
                continue
            self.step()
        picture = self.picture()
        samples = self.pending + self.sound(self.base + FRAME); self.pending = []
        self.t -= FRAME; self.base += FRAME; self.frames += 1; self.border = self.border_changes[-1][1] if self.border_changes else self.border
        return picture, samples

    def picture(self):
        mem = bytearray(65536); mem[0x4000:0x5B00] = self.start_mem; border = self.start_border
        events = sorted([(t, 0, a, v) for t, a, v in self.writes] + [(t, 1, 0, c) for t, c in self.border_changes], key=lambda e: e[0])
        flash = self.frames % 32 >= 16; out = bytearray(320 * 240); k = 0
        for row in range(240):
            for group in range(40):
                fixed = 8948 + 224 * row + 4 * group
                while k < len(events) and events[k][0] < fixed:
                    _, kind, a, v = events[k]; k += 1
                    if kind: border = v
                    else: mem[a] = v
                line, col = row - 24, group - 4
                if 0 <= line < 192 and 0 <= col < 32:
                    bits = mem[screen_address(line, col)]; attr = mem[0x5800 + line // 8 * 32 + col]
                    bright = 8 if attr & 64 else 0; ink, paper = (attr & 7) + bright, (attr >> 3 & 7) + bright
                    if attr & 128 and flash: ink, paper = paper, ink
                    dots = [ink if bits & 128 >> n else paper for n in range(8)]
                else: dots = [border] * 8
                out[row * 320 + group * 8:row * 320 + group * 8 + 8] = bytes(dots)
        return bytes(out)

    def sound(self, end):
        """The samples n with n * 3500000 // 48000 <= end that are not yet made."""
        out = []; n = self.samples_done + 1
        while n * 3500000 // 48000 <= end:
            at = n * 3500000 // 48000; level = 0
            for tick, bit in self.beeper:
                if tick < at: level = bit
                else: break
            out.append(4096 if level else 0); n += 1
        self.samples_done = n - 1
        cut = [b for b in self.beeper if b[0] < (self.samples_done + 1) * 3500000 // 48000]
        if len(cut) > 1: self.beeper = self.beeper[len(cut) - 1:]
        return out

    def state(self):
        return [self.pc, self.sp, self.a, self.f, self.get16('bc'), self.get16('de'), self.get16('hl'), self.ix, self.i, self.r, self.iff1, self.im, self.wz, self.t]
