#!/usr/bin/env python3
"""Turns a 128K .szx snapshot (zx-state 1.x) into a .z80 of version 2, for the tests: python3 szx2z80.py in.szx out.z80

Only what a 128K .z80 holds is kept: the registers, IM, IFF1 and IFF2, the border, port $7FFD, the AY and the 8 pages.
Version 2 has no T-state, so the machine starts at T-state 0 of a picture (the test programs wait for a key). A
snapshot taken in HALT, or after EI, or of another machine, is refused."""
import re, struct, sys, zlib


def blocks(data):
    if data[:4] != b'ZXST': raise SystemExit('not a .szx file')
    at = 8
    while at < len(data):
        kind, size = data[at:at + 4], struct.unpack('<I', data[at + 4:at + 8])[0]
        yield kind, data[at + 8:at + 8 + size]
        at += 8 + size


def swapped_af(crtr):
    """As libspectrum: files made by libspectrum 0.5.0 or older hold A before F in AF and AF'."""
    m = re.search(rb'libspectrum: (\d+)\.(\d+)\.(\d+)', crtr[36:])
    if not m: return False
    v1, v2, v3 = map(int, m.groups())
    return v1 == 0 and (v2 < 5 or (v2 == 5 and v3 == 0))


def convert(data):
    if data[6] != 2: raise SystemExit('not a 128K snapshot')
    regs = spcr = ay = None; pages = {}; swap = False
    for kind, body in blocks(data):
        if kind == b'CRTR': swap = swapped_af(body)
        elif kind == b'Z80R': regs = body
        elif kind == b'SPCR': spcr = body
        elif kind == b'AY\0\0': ay = body
        elif kind == b'RAMP':
            flags, page = struct.unpack('<H', body[:2])[0], body[2]
            pages[page] = zlib.decompress(body[3:]) if flags & 1 else body[3:]
    if regs is None or spcr is None or sorted(pages) != list(range(8)) or any(len(p) != 16384 for p in pages.values()):
        raise SystemExit('registers, port state or pages missing')
    af, bc, de, hl, af2, bc2, de2, hl2, ix, iy, sp, pc = struct.unpack('<12H', regs[:24])
    if swap: af, af2 = ((af & 255) << 8) | (af >> 8), ((af2 & 255) << 8) | (af2 >> 8)
    i, r, iff1, iff2, im = regs[24:29]
    if regs[34] & 3: raise SystemExit('taken in HALT or after EI')
    head = bytearray(30)
    head[0], head[1] = af >> 8, af & 255
    struct.pack_into('<HHHH', head, 2, bc, hl, 0, sp)
    head[10], head[11] = i, r & 127
    head[12] = (r >> 7) | ((spcr[0] & 7) << 1)
    struct.pack_into('<HHHH', head, 13, de, bc2, de2, hl2)
    head[21], head[22] = af2 >> 8, af2 & 255
    struct.pack_into('<HH', head, 23, iy, ix)
    head[27], head[28], head[29] = 1 if iff1 else 0, 1 if iff2 else 0, im & 3
    extra = bytearray(23)
    struct.pack_into('<H', extra, 0, pc)
    extra[2] = 3                       # version 2: the 128K
    extra[3] = spcr[1]                 # port $7FFD
    if ay is not None: extra[6] = ay[1] & 15; extra[7:23] = ay[2:18]
    out = head + struct.pack('<H', 23) + extra
    for page in range(8): out += struct.pack('<HB', 0xFFFF, page + 3) + pages[page]
    return bytes(out)


if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    with open(sys.argv[1], 'rb') as f: data = f.read()
    with open(sys.argv[2], 'wb') as f: f.write(convert(data))
