#!/usr/bin/env python3
"""Checks ppu_model.py against pictures computed in another way (each pixel directly from the tables) and known times.
python3 emu/nes/tests/test_model.py [scenes] [seed]"""
import random, sys
from ppu_model import PPU

FRAME = 341 * 262


def scene(rnd):
    chr_ = bytearray(rnd.randrange(256) if rnd.random() < .6 else 0 for _ in range(8192))
    s = dict(chr=chr_, mirror=rnd.choice(([0, 0, 1, 1], [0, 1, 0, 1], [0] * 4, [1] * 4)), vram=bytes(rnd.randrange(256) for _ in range(2048)),
             palette=bytes(rnd.randrange(64) for _ in range(32)), ctrl=rnd.randrange(64) & 0x3B, mask=rnd.choice((0x1E, 0x1E, 0x18, 0x08, 0x10, 0x0A, 0x14, 0x1F)),
             sx=rnd.randrange(256), sy=rnd.randrange(240))
    few = rnd.random() < .5; oam = bytearray()
    for _ in range(64): oam += bytes((rnd.randrange(240, 256) if few and rnd.random() < .8 else rnd.randrange(256), rnd.randrange(256), rnd.randrange(256) & 0xE3, rnd.randrange(256)))
    s['oam'] = oam; return s


def load(p, s):
    """Sets the memories directly and the registers as a program does, with the picture off."""
    p.vram[:] = s['vram']; p.oam[:] = s['oam']
    p.cpu_read(2); p.cpu_write(6, 0x3F); p.cpu_write(6, 0)
    for i in list(range(32)): p.cpu_write(7, s['palette'][i])
    p.cpu_write(0, s['ctrl']); p.cpu_write(5, s['sx']); p.cpu_write(5, s['sy']); p.cpu_write(1, s['mask'])


def direct(s):
    """The whole picture from the tables, without any state of the chip. Returns it, the first sprite 0 hit and the overflow line."""
    pal = [0] * 32
    for i in range(32): pal[i & 15 if i & 3 == 0 else i] = s['palette'][i]
    ctrl, mask, chr_ = s['ctrl'], s['mask'], s['chr']; big = 16 if ctrl & 32 else 8; out = []; hit = None
    for y in range(240):
        row = bytearray(256); line = [0] * 256
        if mask & 8:
            for x in range(256):
                if x < 8 and not mask & 2: continue
                wx = x + s['sx'] + 256 * (ctrl & 1); wy = y + s['sy'] + 240 * (ctrl >> 1 & 1); wx %= 512; wy %= 480
                table = s['mirror'][wx // 256 + 2 * (wy // 240)] * 1024; cx, cy = wx % 256 // 8, wy % 240 // 8
                tile = s['vram'][table + cy * 32 + cx]; a = s['vram'][table + 960 + cy // 4 * 8 + cx // 4] >> (cy // 2 % 2 * 4 + cx // 2 % 2 * 2) & 3
                at = (4096 if ctrl & 16 else 0) + tile * 16 + wy % 240 % 8; bit = 7 - wx % 8
                c = (chr_[at] >> bit & 1) + 2 * (chr_[at + 8] >> bit & 1); line[x] = 4 * a + c if c else 0
        front = [None] * 256; on = [i for i in range(64) if 0 <= y - 1 - s['oam'][4 * i] < big][:8] if y else []
        if mask & 16:
            for i in on:
                oy, tile, attr, ox = s['oam'][4 * i:4 * i + 4]; r = y - 1 - oy
                if attr & 128: r = big - 1 - r
                base = (tile % 2 * 4096 + (tile - tile % 2) * 16 + r // 8 * 16 + r % 8) if big == 16 else (4096 if ctrl & 8 else 0) + tile * 16 + r
                for k in range(8):
                    x = ox + k; bit = k if attr & 64 else 7 - k; c = (chr_[base] >> bit & 1) + 2 * (chr_[base + 8] >> bit & 1)
                    if x > 255 or not c or x < 8 and not mask & 4 or front[x]: continue
                    front[x] = (16 + attr % 4 * 4 + c, attr & 32)
                    if i == 0 and line[x] and x != 255 and (hit is None): hit = (y, x)
        for x in range(256):
            e = line[x]
            if front[x] and (not e or not front[x][1]): e = front[x][0]
            row[x] = pal[e] & (0x30 if mask & 1 else 0x3F)
        out.append(bytes(row))
    return out, hit


def overflow_time(oam, big):
    """Dots from the start of the picture to the overflow flag, with the diagonal search of the chip; None without."""
    for y in range(240):
        n = found = 0; dot = 66; inside = lambda b: 0 <= y - b < big
        while n < 64 and found < 8: hit = inside(oam[4 * n]); found += hit; dot += 8 if hit else 2; n += 1
        for k in range(64 - n):
            if inside(oam[4 * (n + k) + k % 4]): return y * 341 + dot + 2 * k
    return None


def check(ok, text):
    if not ok: print('FAIL', text); sys.exit(1)


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 20; rnd = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 1); hits = overflow = 0
    for k in range(n):
        s = scene(rnd); p = PPU(s['chr'], s['mirror']); p.run(245 * 341); load(p, s); p.run(FRAME + 250 * 341)
        want, hit = direct(s)
        check(len(p.frames) == 2, 'two frames')
        bad = [(y, x) for y in range(240) for x in range(256) if want[y][x] != p.frames[1][y][x]]
        check(not bad, f'scene {k}: {len(bad)} pixels differ, first {bad[:3]}')
        # the second frame starts at FRAME; pixel x comes out in dot x + 1, the flag follows in dot x + 2
        check(p.hits == ([FRAME + hit[0] * 341 + hit[1] + 2] if hit else []), f'scene {k}: sprite 0 hit {p.hits}, {hit}'); hits += bool(hit)
        big = 16 if s['ctrl'] & 32 else 8
        o = overflow_time(s['oam'], big) if s['mask'] & 0x18 else None
        check(p.overflows[:1] == ([FRAME + o] if o is not None else []), f'scene {k}: overflow {p.overflows}, {o}')
        overflow += bool(p.overflows)
    # nine sprites in a row: found at once, dot 66 + 8 * 8 sprites
    p = PPU(bytes(8192), [0, 0, 1, 1]); p.oam[:] = bytes([255] * 256); p.mask = 0x18
    for i in range(9): p.oam[i * 4] = 50
    p.run(60 * 341); check(p.overflows == [50 * 341 + 66 + 64], f'overflow time {p.overflows}')
    # eight sprites, a ninth outside, and a tenth whose tile number looks like a Y inside: a false overflow
    p.oam[32] = 200; p.oam[36:40] = bytes((200, 50, 0, 0)); q = PPU(bytes(8192), [0, 0, 1, 1]); q.oam[:] = p.oam; q.mask = 0x18
    q.run(60 * 341); check(q.overflows == [50 * 341 + 66 + 64 + 2], f'false overflow {q.overflows}')
    # the picture goes off and on between the two pattern reads of a sprite
    q = PPU(bytes([255] * 8192), [0, 0, 1, 1]); q.oam[:] = bytes([255] * 256); q.oam[:4] = bytes((50, 0, 0, 9)); q.mask = 0x18
    q.run(50 * 341 + 260); q.mask = 0; q.run(50 * 341 + 263); q.mask = 0x18; q.run(50 * 341 + 322); check(q.units == [[9, 0, 0, 255, True]], f'half sprite {q.units}')
    # the picture is off only in dot 257: sprite 0 is still sprite 0
    q = PPU(bytes([255] * 8192), [0, 0, 1, 1]); q.oam[:] = bytes([255] * 256); q.oam[:4] = bytes((50, 0, 0, 9)); q.mask = 0x1E
    q.run(50 * 341 + 257); q.mask = 0; q.run(50 * 341 + 258); q.mask = 0x1E; q.run(52 * 341); check(q.hits == [51 * 341 + 11], f'sprite 0 after a gap {q.hits}')
    # $2004 during the sprite fetches: Y, tile, attributes, X, and X four times more
    q = PPU(bytes(8192), [0, 0, 1, 1]); q.oam[:] = bytes([255] * 256); q.oam[:4] = bytes((50, 11, 2, 9)); q.mask = 0x18; got = []
    for d in range(257, 265): q.run(50 * 341 + d); got.append(q.cpu_read(4))
    check(got == [50, 11, 2, 9, 9, 9, 9, 9], f'OAM read {got}')
    # frame lengths: 89342 dots, and 89341 for odd frames with the picture on
    for mask, want in ((0, [89342] * 3), (8, [89341, 89342, 89341])):
        p = PPU(bytes(8192), [0, 0, 1, 1]); p.ctrl = 128; p.mask = mask; p.run(89342 * 4 + 1000 - 341 * 21 + 341 * 5); t = p.nmi_times
        check(t[0] == 241 * 341 + 1, f'first NMI {t}'); gaps = [b - a for a, b in zip(t, t[1:])]
        check(gaps[:3] == ([89342, 89341, 89342] if mask else want), f'frame lengths {gaps}')
    # reading the status around the flag: value, NMI
    for at, flag, nmi in ((0, 0, 1), (1, 0, 0), (2, 128, 0), (3, 128, 0), (4, 128, 1)):
        p = PPU(bytes(8192), [0, 0, 1, 1]); p.ctrl = 128; p.run(241 * 341 + at); v = p.cpu_read(2) & 128; p.run(250 * 341)
        check((v, len(p.nmi_times)) == (flag, nmi), f'status read at dot {at}: {v} {p.nmi_times}')
    # a new scroll in the middle of the picture: X from the next line, through $2005; all four values through $2006
    s = scene(rnd); s['mask'] = 0x0A; s['ctrl'] &= 0x3C; p = PPU(s['chr'], s['mirror']); p.run(245 * 341); load(p, s); p.run(FRAME + 100 * 341 + 200)
    s2 = dict(s, sx=rnd.randrange(256)); p.cpu_write(5, s2['sx']); p.cpu_write(5, 77); p.run(FRAME + 250 * 341); a, b = direct(s)[0], direct(s2)[0]
    fine = [bytes(c) for c in p.frames[1]]
    check(fine[:100] == a[:100] and fine[101:] == b[101:], 'split')
    print(f'{n} scenes equal, {hits} with a sprite 0 hit, {overflow} with the overflow flag; times as expected')


if __name__ == '__main__': main()
