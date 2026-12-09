"""The NTSC picture unit of the NES (2C02), one dot at a time: slow and plain, the reference for emu/nes/ppu.fs.

Time is a number of dots since power-on. Line 0 dot 0 of the first frame is time 0. A register access at time T
happens after all dots before T and before dot T. So a status read at line 241 dot 1 comes just before the vblank flag,
and at dot 2 just after it. Writes act at once: the delays of a few dots that the real chip
has after writes to $2001 and $2006 are not modelled, nor are the stop of the
sprite counters while the picture is off inside a line, open bus decay, emphasis, the analogue picture,
the registers that ignore writes in the first frame after power-on, the damage to OAM when rendering starts with
OAMADDR of 8 or more, and the effect of $2004 writes during rendering on the sprite search.
Behaviour as described at https://www.nesdev.org/wiki/PPU_rendering, PPU_scrolling, PPU_sprite_evaluation and PPU_frame_timing."""

LINE, LINES = 341, 262


class PPU:
    def __init__(self, chr_, mirror, chr_ram=False):
        """chr_: 8 KiB of patterns. mirror: the 1 KiB page (0 or 1) for each of the four name tables."""
        self.chr = bytearray(chr_); self.mirror = mirror; self.chr_ram = chr_ram
        self.vram = bytearray(2048); self.palette = bytearray(32); self.oam = bytearray(256)
        self.ctrl = self.mask = self.status = self.oamaddr = self.v = self.t = self.x = self.w = self.buffer = self.bus = 0
        self.line = self.dot = self.time = self.odd = 0
        self.last_nmi = -1; self.nmi_times, self.hits, self.overflows = [], [], []    # when the NMI line becomes active, when the flags are set
        self.no_vblank = False                                    # a status read one dot before the flag suppresses it
        self.nt = self.at = self.lo = self.hi = self.bg_lo = self.bg_hi = self.at_lo = self.at_hi = 0
        self.second = bytearray([255] * 32); self.found = 0; self.zero_next = self.zero_now = self.hit_next = False
        self.units = []                                           # sprites of this line: [x, attributes, low, high, is sprite 0]
        self.eval_start()
        self.picture = [bytearray(256) for _ in range(240)]       # palette entries 0-63, after $2001 bit 0
        self.frames = []; self.watch = None; self.skip = False                       # called in each dot with the time and bit 12 of the address on the bus

    # Memory of the PPU
    def entry(self, a):
        a &= 31
        return a & 15 if a & 3 == 0 else a

    def read(self, a):
        a &= 0x3FFF
        return self.chr[a] if a < 0x2000 else self.vram[self.mirror[a >> 10 & 3] << 10 | a & 1023]

    def write(self, a, b):
        a &= 0x3FFF
        if a >= 0x3F00: self.palette[self.entry(a)] = b & 63
        elif a >= 0x2000: self.vram[self.mirror[a >> 10 & 3] << 10 | a & 1023] = b
        elif self.chr_ram: self.chr[a] = b

    def color(self, entry): return self.palette[self.entry(entry)] & (0x30 if self.mask & 1 else 0x3F)

    @property
    def rendering(self): return self.mask & 0x18 != 0 and (self.line < 240 or self.line == 261)

    # Registers
    def cpu_write(self, reg, b):
        self.bus = b
        if reg == 0:
            before = self.ctrl & 128; self.ctrl = b; self.t = self.t & 0x73FF | (b & 3) << 10
            if b & 128 and not before and self.status & 128 and (self.line, self.dot) != (261, 1): self.nmi()   # the flag goes in this very dot: too short
            if before and not b & 128: self.drop_nmi()
        elif reg == 1: self.mask = b
        elif reg == 3: self.oamaddr = b
        elif reg == 4:
            if self.rendering: self.oamaddr = self.oamaddr + 4 & 0xFC
            else: self.oam[self.oamaddr] = b & 0xE3 if self.oamaddr & 3 == 2 else b; self.oamaddr = self.oamaddr + 1 & 255
        elif reg == 5:
            if not self.w: self.t = self.t & ~31 | b >> 3; self.x = b & 7
            else: self.t = self.t & 0x0C1F | (b & 7) << 12 | (b & 0xF8) << 2
            self.w ^= 1
        elif reg == 6:
            if not self.w: self.t = self.t & 0x00FF | (b & 63) << 8
            else: self.t = self.t & 0x7F00 | b; self.v = self.t
            self.w ^= 1
        elif reg == 7: self.write(self.v, b); self.next_address()

    def cpu_read(self, reg):
        if reg == 2:
            self.bus = self.status | self.bus & 31; self.status &= 0x7F; self.w = 0
            if (self.line, self.dot) == (241, 1): self.no_vblank = True
            self.drop_nmi()
        elif reg == 4: self.bus = self.oam_read()
        elif reg == 7:
            a = self.v & 0x3FFF
            if a >= 0x3F00: self.bus = self.bus & 0xC0 | self.color(a); self.buffer = self.read(a - 0x1000)
            else: self.bus, self.buffer = self.buffer, self.read(a)
            self.next_address()
        return self.bus

    def drop_nmi(self):
        """The line goes back within two dots: too short for the CPU to see."""
        if self.last_nmi >= 0 and self.time - self.last_nmi <= 2: self.nmi_times.pop(); self.last_nmi = -1

    def nmi(self): self.nmi_times.append(self.time); self.last_nmi = self.time

    def oam_read(self):
        if self.rendering and self.line < 240:
            if 1 <= self.dot <= 64: return 255
            if 65 <= self.dot <= 256: return self.latch
            if 257 <= self.dot <= 320: slot, step = divmod(self.dot - 257, 8); return self.second[slot * 4 + min(step, 3)]
            return self.second[0]
        return self.oam[self.oamaddr]

    def next_address(self):
        if self.rendering: self.inc_x(); self.inc_y()
        else: self.v = self.v + (32 if self.ctrl & 4 else 1) & 0x7FFF

    # Scrolling
    def inc_x(self): self.v = (self.v & ~31) ^ 0x400 if self.v & 31 == 31 else self.v + 1

    def inc_y(self):
        if self.v & 0x7000 != 0x7000: self.v += 0x1000; return
        self.v &= 0x0FFF; row = self.v >> 5 & 31
        if row == 29: row = 0; self.v ^= 0x800
        else: row = row + 1 & 31
        self.v = self.v & ~0x3E0 | row << 5

    # Background: one memory access in two dots, done in the second
    def fetch(self):
        step = self.dot - 1 & 7; table = (self.ctrl & 16) << 8
        if step == 1: self.nt = self.read(0x2000 | self.v & 0xFFF)
        elif step == 3:
            b = self.read(0x23C0 | self.v & 0xC00 | self.v >> 4 & 0x38 | self.v >> 2 & 7)
            self.at = b >> (self.v >> 4 & 4 | self.v & 2) & 3
        elif step == 5: self.lo = self.read(table | self.nt << 4 | self.v >> 12)
        elif step == 7: self.hi = self.read(table | self.nt << 4 | 8 | self.v >> 12); self.inc_x()

    def shift(self):
        self.bg_lo, self.bg_hi, self.at_lo, self.at_hi = (r << 1 & 0xFFFF for r in (self.bg_lo, self.bg_hi, self.at_lo, self.at_hi))
        if self.dot & 7 == 0:    # the next tile goes into the low halves
            self.bg_lo |= self.lo; self.bg_hi |= self.hi; self.at_lo |= 255 * (self.at & 1); self.at_hi |= 255 * (self.at >> 1)

    # Sprites
    def height(self): return 16 if self.ctrl & 32 else 8

    def eval_start(self): self.phase = 'copy'; self.n = self.m = self.found = 0; self.zero_next = False; self.latch = 255; self.first = True; self.copied = 0

    def evaluate(self):
        """Dots 65-256: odd dots read OAM, even dots write to the second OAM."""
        if self.dot == 65: self.eval_start(); self.n = self.oamaddr >> 2; self.m = self.oamaddr & 3
        if self.dot & 1: self.latch = self.oam[self.n << 2 | self.m]; return
        inside = 0 <= self.line - self.latch < self.height()
        if self.phase == 'copy':
            self.second[self.found * 4 + (0 if self.first else self.copied)] = self.latch
            if self.first:
                if inside:
                    if self.dot == 66: self.zero_next = True
                    self.first = False; self.copied = 1; self.step_m()
                else: self.m = 0; self.step_n()
            else:
                self.copied += 1; self.step_m()
                if self.copied == 4 and not inside: self.m = 0                   # X is compared with the line like Y
                if self.copied == 4: self.first = True; self.found += 1; self.phase = 'overflow' if self.found == 8 and self.phase == 'copy' else self.phase
        elif self.phase == 'overflow':
            if inside:
                if not self.status & 32: self.status |= 32; self.overflows.append(self.time)
                self.phase = 'done'
            else:                # the fault of the chip: m grows together with n
                self.m = self.m + 1 & 3; self.step_n()
        else: self.n = self.n + 1 & 63

    def step_n(self):
        self.n = self.n + 1 & 63
        if self.n == 0: self.phase = 'done'

    def step_m(self):
        self.m = self.m + 1 & 3
        if self.m == 0: self.step_n()

    def sprite_fetch(self):
        """Dots 257-320, eight for each of eight sprites; the patterns come in the sixth and the eighth."""
        self.oamaddr = 0; self.zero_now = self.zero_next; slot, step = divmod(self.dot - 257, 8)
        if step not in (5, 7): return
        y, tile, attr, x = self.second[slot * 4:slot * 4 + 4]; used = slot < self.found; row = self.line - y if used else 0; h = self.height()
        row &= h - 1
        if attr & 128 and used: row = h - 1 - row
        if h == 16: a = (tile & 1) << 12 | (tile & 0xFE) << 4 | (row & 8) << 1 | row & 7
        else: a = (self.ctrl & 8) << 9 | tile << 4 | row
        b = self.read(a + (8 if step == 7 else 0))
        if attr & 64: b = int(f'{b:08b}'[::-1], 2)
        if not used: return
        if step == 5 or len(self.units) <= slot:    # a plane that was not fetched is empty
            while len(self.units) <= slot: self.units.append([x, attr, 0, 0, len(self.units) == 0 and self.zero_now])
        self.units[slot][2 if step == 5 else 3] = b

    # One pixel
    def pixel(self):
        x = self.dot - 1; bg = entry = 0; left = x < 8
        if self.mask & 8 and not (left and not self.mask & 2):
            bit = 15 - self.x
            bg = self.bg_lo >> bit & 1 | (self.bg_hi >> bit & 1) << 1
            entry = bg and (self.at_hi >> bit & 1) << 3 | (self.at_lo >> bit & 1) << 2 | bg
        if self.mask & 16 and not (left and not self.mask & 4):
            for sx, attr, lo, hi, zero in self.units:
                k = x - sx
                if not 0 <= k < 8: continue
                c = lo >> 7 - k & 1 | (hi >> 7 - k & 1) << 1
                if not c: continue
                if zero and bg and x != 255: self.hit_next = True
                if not bg or not attr & 32: entry = 16 | (attr & 3) << 2 | c
                break
        if not self.mask & 0x18 and self.v & 0x3F00 == 0x3F00: entry = self.v & 31    # the palette entry that v points to
        self.picture[self.line][x] = self.color(entry)

    def a12(self):
        """With the picture on: patterns are addressed in the dots 8k+5 to 8k+8 of place k (blargg's mmc3_test 4-scanline_timing)."""
        if not self.rendering: return self.v >> 12 & 1
        d = self.dot - 1; place = d >> 3
        if d < 0 or d & 4 == 0 or place > 41: return 0
        if 32 <= place < 40: return self.second[(place - 32) * 4 + 1] & 1 if self.ctrl & 32 else self.ctrl >> 3 & 1
        return self.ctrl >> 4 & 1

    def tick(self):
        line, dot = self.line, self.dot
        if self.watch: self.watch(self.time, self.a12())
        if self.hit_next:        # the flag comes one dot after the pixel is chosen: dot 2 at the earliest
            if not self.status & 64: self.status |= 64; self.hits.append(self.time)
            self.hit_next = False
        if line == 241 and dot == 1:
            if not self.no_vblank:
                self.status |= 128
                if self.ctrl & 128: self.nmi()
            self.no_vblank = False
        if line == 261 and dot == 1: self.status = 0
        if line < 240 and 1 <= dot <= 256: self.pixel()
        if dot == 257: self.units = []
        if self.rendering:
            if 1 <= dot <= 256 or 321 <= dot <= 336: self.fetch(); self.shift()
            if dot == 256: self.inc_y()
            if dot == 257: self.v = self.v & ~0x41F | self.t & 0x41F
            if line == 261 and 280 <= dot <= 304: self.v = self.v & 0x41F | self.t & ~0x41F
            if line < 240:
                if dot == 1: self.second[:] = bytes([255] * 32)
                if 65 <= dot <= 256: self.evaluate()
            elif dot == 1: self.found = 0; self.zero_next = False
            if 257 <= dot <= 320: self.sprite_fetch()
        self.time += 1; self.dot += 1
        if line == 261 and dot == 338: self.skip = self.odd and self.mask & 0x18                 # odd frames are one dot shorter, when the
        if line == 261 and dot == 339 and self.skip: self.dot = LINE                            # picture is on as dot 339 begins
        if self.dot == LINE:
            self.dot = 0; self.line += 1
            if self.line == 240: self.frames.append([bytes(r) for r in self.picture])
            if self.line == LINES: self.line = 0; self.odd ^= 1

    def run(self, time):
        while self.time < time: self.tick()
