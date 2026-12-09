"""The sound unit of the NES (NTSC 2A03), one CPU cycle after the other: the reference for emu/nes/apu.fs.
An access in cycle c comes before what the unit does in cycle c. Even cycles are "get" cycles, odd ones "put" cycles, as for DMA.
Left out: the cycles that a DMC fetch needs on the bus (the byte is there at once), a length counter written in the very cycle in which
it is clocked (the real one ignores a new length then), and that a write to $4017 just after a clock does not clock again.
The frame interrupt is off at first, see APU-POWER there. A triangle with a period below 2 (above 27 kHz) stands still, as in apu.fs."""

LENGTHS = [10, 254, 20, 2, 40, 4, 80, 6, 160, 8, 60, 10, 14, 12, 26, 14, 12, 16, 24, 18, 48, 20, 96, 22, 192, 24, 72, 26, 16, 28, 32, 30]
DUTIES = ['01000000', '01100000', '01111000', '10011111']
NOISE = [4, 8, 16, 32, 64, 96, 128, 160, 202, 254, 380, 508, 762, 1016, 2034, 4068]
DMC = [428, 380, 340, 320, 286, 254, 226, 214, 190, 160, 142, 128, 106, 84, 72, 54]
TRIANGLE, NOISE_WEIGHT, DMC_WEIGHT = 121551, 81693, 44173       # 10^9 / 8227, 12241 and 22638: the resistors of the mixer
QUARTERS = {0: (7457, 14913, 22371, 29829), 1: (7457, 14913, 22371, 37281)}
HALVES = {0: (14913, 29829), 1: (14913, 37281)}


STEP, WHOLE = 28122, 1 << 20                                    # a cycle is this part of a sample: 48000 in a second


class Envelope:
    def __init__(self): self.start = self.decay = self.divider = self.loop = self.constant = self.volume = 0

    def clock(self):
        if self.start: self.start = 0; self.decay = 15; self.divider = self.volume
        elif self.divider: self.divider -= 1
        else:
            self.divider = self.volume
            if self.decay: self.decay -= 1
            elif self.loop: self.decay = 15

    def level(self): return self.volume if self.constant else self.decay


class Pulse:
    def __init__(self, second):
        self.second = second; self.e = Envelope(); self.duty = self.period = self.step = self.length = self.enabled = 0; self.timer = 0
        self.sweep_on = self.sweep_period = self.negate = self.shift = self.sweep_divider = self.sweep_reload = 0

    def target(self):
        change = self.period >> self.shift
        return max(0, self.period - change - (not self.second)) if self.negate else self.period + change

    def muted(self): return self.period < 8 or self.target() > 2047

    def sweep(self):
        if not self.sweep_divider and self.sweep_on and self.shift and not self.muted(): self.period = self.target()
        if not self.sweep_divider or self.sweep_reload: self.sweep_divider = self.sweep_period; self.sweep_reload = 0
        else: self.sweep_divider -= 1

    def tick(self):                                             # every second cycle
        if self.timer: self.timer -= 1
        else: self.timer = self.period; self.step = (self.step + 1) % 8

    def level(self): return 0 if not self.length or self.muted() or DUTIES[self.duty][self.step] == '0' else self.e.level()


class APU:
    def __init__(self, read):
        self.fetch = read; self.now = 0; self.pulses = [Pulse(0), Pulse(1)]
        self.t_control = self.t_load = self.t_linear = self.t_reload = self.t_period = self.t_timer = self.t_step = self.t_length = self.t_enabled = 0
        self.n_env = Envelope(); self.n_mode = self.n_length = self.n_enabled = 0; self.n_period = NOISE[0]; self.n_timer = 0; self.n_bits = 1
        self.d_irq_on = self.d_loop = self.d_level = self.d_left = 0; self.d_address = self.d_at = 0xC000; self.d_size = 1; self.d_period = DMC[0]; self.d_timer = DMC[0] - 1
        self.d_buffer = None; self.d_shift = 0; self.d_bits = 8; self.d_silent = True; self.d_start = None; self.d_irq = False; self.fetches = []
        self.done = [-1] * 4; self.mode = 0; self.inhibit = 0; self.count = -1; self.reset = None; self.f_irq = False; self.f_clear = None
        self.position = self.given = 0; self.sums = {}; self.irq_log = []; self.group = [0, 0]                  # the two sums of the mixer: pulses, and the rest with weights

    # ---- one cycle
    def quarter(self):
        for p in self.pulses: p.e.clock()
        self.n_env.clock()
        if self.t_reload: self.t_linear = self.t_load
        elif self.t_linear: self.t_linear -= 1
        if not self.t_control: self.t_reload = 0

    # The lengths of the channels 0, 1 (pulses), 2 (triangle), 3 (noise). A write to a halt flag or a length in a cycle that
    # clocks lengths: the clock sees the old flag; a new length is ignored when the length is not 0, else it is not clocked.
    def length(self, k): return self.pulses[k].length if k < 2 else self.t_length if k == 2 else self.n_length
    def set_length(self, k, v):
        if k < 2: self.pulses[k].length = v
        elif k == 2: self.t_length = v
        else: self.n_length = v
    def halted(self, k): return self.pulses[k].e.loop if k < 2 else self.t_control if k == 2 else self.n_env.loop
    def clock_length(self, k):
        if self.done[k] != self.now and self.length(k) and not self.halted(k): self.set_length(k, self.length(k) - 1)
    def half_now(self):
        c = self.now
        return bool(self.mode) if self.reset == c else self.count + 1 in HALVES[self.mode]
    def halt_write(self, k):
        if self.half_now(): self.clock_length(k); self.done[k] = self.now
    def load(self, k, b):
        if self.half_now():
            if self.length(k): self.clock_length(k); self.done[k] = self.now; return
            self.done[k] = self.now
        self.set_length(k, LENGTHS[b >> 3])

    def half(self):
        for k, p in enumerate(self.pulses): self.clock_length(k); p.sweep()
        self.clock_length(2); self.clock_length(3)

    def get_byte(self):
        """A byte for the DMC. The CPU has to wait; nes_model.py takes the cycles from self.fetches."""
        if self.d_buffer is not None or not self.d_left: return
        self.d_buffer = self.fetch(self.d_at); self.fetches.append(self.now); self.d_at = self.d_at + 1 if self.d_at < 0xFFFF else 0x8000; self.d_left -= 1
        if not self.d_left:
            if self.d_loop: self.d_at, self.d_left = self.d_address, self.d_size
            elif self.d_irq_on: self.d_irq = True

    def tick(self):
        c = self.now
        if self.f_clear == c: self.f_irq = False; self.f_clear = None
        if self.reset == c:
            self.count = 0; self.reset = None
            if self.mode: self.quarter(); self.half()
        else: self.count += 1
        if self.count in QUARTERS[self.mode]: self.quarter()
        if self.count in HALVES[self.mode]: self.half()
        if self.mode == 0 and self.count in (29828, 29829, 29830):
            if not self.inhibit: self.f_irq = True
        if self.count == (29830, 37282)[self.mode]: self.count = 0
        if c % 2:
            for p in self.pulses: p.tick()
        if self.t_timer: self.t_timer -= 1
        else:
            self.t_timer = self.t_period
            if self.t_linear and self.t_length and self.t_period > 1: self.t_step = (self.t_step + 1) % 32
        if self.n_timer: self.n_timer -= 1
        else: self.n_timer = self.n_period - 1; b = self.n_bits; self.n_bits = b >> 1 | ((b ^ b >> (6 if self.n_mode else 1)) & 1) << 14
        if self.d_timer: self.d_timer -= 1
        else:
            self.d_timer = self.d_period - 1
            if not self.d_silent:
                if self.d_shift & 1: self.d_level += 2 * (self.d_level < 126)
                else: self.d_level -= 2 * (self.d_level > 1)
            self.d_shift >>= 1; self.d_bits -= 1
            if not self.d_bits:
                self.d_bits = 8; self.d_silent = self.d_buffer is None
                if not self.d_silent: self.d_shift = self.d_buffer; self.d_buffer = None; self.d_start is None and self.get_byte()
        if self.d_start == c: self.d_start = None; self.get_byte()
        self.now += 1; line = self.line()
        if not self.irq_log or self.irq_log[-1][1] != line: self.irq_log.append((self.now, line))
        t = self.t_step; noise = 0 if self.n_bits & 1 or not self.n_length else self.n_env.level()
        self.group = [self.pulses[0].level() + self.pulses[1].level(), (15 - t if t < 16 else t - 16) * TRIANGLE + noise * NOISE_WEIGHT + self.d_level * DMC_WEIGHT]

        k, share = divmod(self.position, WHOLE); over = max(0, share + STEP - WHOLE); self.position += STEP
        for i, part in ((k, STEP - over), (k + 1, over)):
            if part: sums = self.sums.setdefault(i, [0, 0]); sums[0] += part * self.group[0]; sums[1] += part * self.group[1]

    def samples(self):
        """The samples that are complete and were not given out yet: the sums of both groups over the time of each."""
        first, self.given = self.given, self.position // WHOLE; return [self.sums.pop(k) for k in range(first, self.given)]

    def fetches_now(self):
        """Will tick() read a byte for the DMC?"""
        if not self.d_left: return False
        moves = not self.d_timer and self.d_bits == 1 and self.d_buffer is not None
        return moves if self.d_start is None else self.d_start == self.now and (moves or self.d_buffer is None)

    def line(self): return bool(self.f_irq or self.d_irq)

    def run(self, cycle):
        while self.now < cycle: self.tick()

    # ---- registers: call run(cycle) first
    def status(self):
        c = self.now; b = sum((n > 0) << i for i, n in enumerate((self.pulses[0].length, self.pulses[1].length, self.t_length, self.n_length, self.d_left)))
        shown = self.f_irq or (self.mode == 0 and self.count in (29828, 29829))
        if self.f_irq and self.f_clear is None: self.f_clear = c + (c + 1) % 2   # gone before the next get cycle
        return b | shown << 6 | self.d_irq << 7

    def write(self, r, b):
        c = self.now
        if r < 8:
            p = self.pulses[r >> 2]; r &= 3
            if r == 0: self.halt_write(self.pulses.index(p)); p.duty = b >> 6; p.e.loop = b >> 5 & 1; p.e.constant = b >> 4 & 1; p.e.volume = b & 15
            elif r == 1: p.sweep_on = b >> 7; p.sweep_period = b >> 4 & 7; p.negate = b >> 3 & 1; p.shift = b & 7; p.sweep_reload = 1
            elif r == 2: p.period = p.period & 0x700 | b
            else:
                p.period = p.period & 255 | (b & 7) << 8; p.step = 0; p.e.start = 1
                if p.enabled: self.load(self.pulses.index(p), b)
        elif r == 8: self.halt_write(2); self.t_control = b >> 7; self.t_load = b & 127
        elif r == 10: self.t_period = self.t_period & 0x700 | b
        elif r == 11:
            self.t_period = self.t_period & 255 | (b & 7) << 8; self.t_reload = 1
            if self.t_enabled: self.load(2, b)
        elif r == 12: self.halt_write(3); self.n_env.loop = b >> 5 & 1; self.n_env.constant = b >> 4 & 1; self.n_env.volume = b & 15
        elif r == 14: self.n_mode = b >> 7; self.n_period = NOISE[b & 15]
        elif r == 15:
            self.n_env.start = 1
            if self.n_enabled: self.load(3, b)
        elif r == 16:
            self.d_irq_on = b >> 7; self.d_loop = b >> 6 & 1; self.d_period = DMC[b & 15]
            if not self.d_irq_on: self.d_irq = False
        elif r == 17: self.d_level = b & 127
        elif r == 18: self.d_address = 0xC000 + b * 64
        elif r == 19: self.d_size = b * 16 + 1
        elif r == 21:
            self.pulses[0].enabled, self.pulses[1].enabled, self.t_enabled, self.n_enabled = (b >> i & 1 for i in range(4))
            for p in self.pulses:
                if not p.enabled: p.length = 0
            if not self.t_enabled: self.t_length = 0
            if not self.n_enabled: self.n_length = 0
            self.d_irq = False
            if not b & 16: self.d_left = 0; self.d_start = None
            elif not self.d_left:
                self.d_at, self.d_left = self.d_address, self.d_size
                self.d_start = c + (3 if c % 2 else 4)
        elif r == 23:
            self.mode = b >> 7; self.inhibit = b >> 6 & 1; self.reset = c + (2 if c % 2 else 3)
            if self.inhibit: self.f_irq = False; self.f_clear = None
