"""1694 prototype: hot AVR traces to Forth words. Usage: gen.py HEX HIST OUT.fs"""
import re, sys; sys.path.insert(0, '.work/arduboy/1487')
src = open('.work/arduboy/1487/avrdis.py').read(); ns = {}; exec(src[src.index('def load'):src.index('IO = {')], ns); mem = ns['load'](sys.argv[1])
hist = {int(a): int(b) for a, b in re.findall(r'^H (\d+) (\d+)', open(sys.argv[2]).read(), re.M)}; total = sum(hist.values())
w = lambda p: mem[2*p] | mem[2*p+1] << 8; H = lambda p: hist.get(p, 0); R = lambda n: f'R{n}'
sx = lambda v, b: v-(1 << b) if v >> (b-1) & 1 else v
long = lambda o: o & 0xfe0e in (0x940c, 0x940e) or o & 0xfe0f in (0x9000, 0x9200)
ALL = 63
def flags(live, table, carry=None, zkeep=False):
    if not live: return ''
    if live == 1 and carry: return f' f 254 AND {carry} OR TO f'
    return f' {table}{" f 253 OR AND" if zkeep else ""} f 192 AND OR TO f'
def part(live, mask, bits):  # bits ( -- new flags in mask )
    return f' {bits} f {255-mask} AND OR TO f' if live & mask else ''
PAIR = lambda n: f'{R(n)} C@ {R(n+1)} C@ 8 LSHIFT OR'
SETP = lambda n: f'DUP {R(n)} C! 8 RSHIFT {R(n+1)} C!'
# one instruction: None, or dict(len, cost, defs, uses, code(live, bail), kind...)
def op(pc):
    o = w(pc); d = o >> 4 & 31; r = (o >> 5 & 16) | o & 15; K = o >> 4 & 0xf0 | o & 15; dh = 16+(o >> 4 & 15); n = pc+1
    def I(defs, uses, code, cost=1, ln=1, sync=False, **k): return dict(len=ln, cost=cost, defs=defs, uses=uses, code=code, sync=sync, **k)
    def arith(kind, a, b, store, c):
        def code(live, bail):
            s = f'{R(a)} C@ TO a {b} TO b '+(f'f 1 AND TO c ' if c else '')
            s += f'a b {"+" if kind == "ADD" else "-"}{(" c +" if kind == "ADD" else " c -") if c else ""} TO r'+(f' r {R(a)} C!' if store else '')
            return s+flags(live, f'a 8 LSHIFT b OR {"c 16 LSHIFT OR " if c else ""}{kind}T + C@', 'r 8 RSHIFT 1 AND', c and kind == 'SUB')
        return I(63, (3 if kind == 'SUB' else 1) if c else 0, code)
    def logic(a, b, f): return I(30, 0, lambda l, x: f'{R(a)} C@ {b} {f} DUP {R(a)} C!'+(f' LOGT + C@ f 225 AND OR TO f' if l & 30 else ' DROP'))
    t = o & 0xfc00
    if o in (0, 0x95a8): return I(0, 0, lambda l, x: '')
    for code, kind, st, c in ((0x0c00, 'ADD', 1, 0), (0x1c00, 'ADD', 1, 1), (0x1800, 'SUB', 1, 0), (0x0800, 'SUB', 1, 1), (0x1400, 'SUB', 0, 0), (0x0400, 'SUB', 0, 1)):
        if t == code: return arith(kind, d, f'{R(r)} C@', st, c)
    for code, st, c in ((0x5000, 1, 0), (0x4000, 1, 1), (0x3000, 0, 0)):
        if o & 0xf000 == code: return arith('SUB', dh, str(K), st, c)
    if t == 0x2400 and d == r: return I(30, 0, lambda l, x: f'0 {R(d)} C!'+(' f 225 AND 2 OR TO f' if l & 30 else ''))
    for code, f in ((0x2000, 'AND'), (0x2800, 'OR'), (0x2400, 'XOR')):
        if t == code: return logic(d, f'{R(r)} C@', f)
    if o & 0xf000 == 0x7000: return logic(dh, str(K), 'AND')
    if o & 0xf000 == 0x6000: return logic(dh, str(K), 'OR')
    if t == 0x2c00: return I(0, 0, lambda l, x: f'{R(r)} C@ {R(d)} C!')
    if o & 0xff00 == 0x0100: D, S = (o >> 4 & 15)*2, (o & 15)*2; return I(0, 0, lambda l, x: f'{R(S)} C@ {R(D)} C! {R(S+1)} C@ {R(D+1)} C!')
    if o & 0xf000 == 0xe000: return I(0, 0, lambda l, x: f'{K} {R(dh)} C!')
    e = o & 0xfe0f
    if e == 0x9400: return I(31, 0, lambda l, x: f'{R(d)} C@ 255 XOR DUP {R(d)} C!'+(' LOGT + C@ 1 OR f 224 AND OR TO f' if l & 31 else ' DROP'))
    if e == 0x9401: return I(63, 0, lambda l, x: f'{R(d)} C@ TO b 0 b - {R(d)} C!'+flags(l, 'b SUBT + C@'))
    if e == 0x9402: return I(0, 0, lambda l, x: f'{R(d)} C@ DUP 4 LSHIFT SWAP 4 RSHIFT OR {R(d)} C!')
    if e == 0x9403: return I(30, 0, lambda l, x: f'{R(d)} C@ 1+ 255 AND DUP {R(d)} C!'+(' INCT + C@ f 225 AND OR TO f' if l & 30 else ' DROP'))
    if e == 0x940a: return I(30, 0, lambda l, x: f'{R(d)} C@ 1- 255 AND DUP {R(d)} C!'+(' DECT + C@ f 225 AND OR TO f' if l & 30 else ' DROP'))
    sh = lambda res, tab, uses: I(31, uses, lambda l, x: f'{R(d)} C@ {"f 1 AND 8 LSHIFT OR " if uses else ""}TO a {res} {R(d)} C!'+(f' a {tab} + C@ f 224 AND OR TO f' if l & 31 else ''))
    if e == 0x9406: return sh('a 1 RSHIFT', 'RORT', 0)
    if e == 0x9407: return sh('a 1 RSHIFT', 'RORT', 1)
    if e == 0x9405: return I(31, 0, lambda l, x: f'{R(d)} C@ DUP 128 AND 1 LSHIFT OR TO a a 1 RSHIFT {R(d)} C!'+(' a RORT + C@ f 224 AND OR TO f' if l & 31 else ''))
    if o & 0xfe00 == 0x9600:
        D = (o >> 4 & 3)*2+24; k = o >> 2 & 48 | o & 15; sub = o & 0x100
        ov, ca = ('a INVERT r AND', 'a r INVERT AND') if not sub else ('a r INVERT AND', 'a INVERT r AND')
        return I(31, 0, lambda l, x: f'{PAIR(D)} TO a a {k} {"-" if sub else "+"} 65535 AND TO r r {SETP(D)}'+(f' {ov} 15 RSHIFT 1 AND TO b r 15 RSHIFT TO c {ca} 15 RSHIFT 1 AND r 0= 2 AND OR c 2 LSHIFT OR b 3 LSHIFT OR b c XOR 4 LSHIFT OR f 224 AND OR TO f' if l & 31 else ''), 2)
    if t == 0x9c00: return I(3, 0, lambda l, x: f'{R(d)} C@ {R(r)} C@ * TO r r {SETP(0)}'+(' r 15 RSHIFT r 0= 2 AND OR f 252 AND OR TO f' if l & 3 else ''), 2)
    if o & 0xfe0f == 0x9000 or o & 0xfe0f == 0x9200:
        a = w(n)
        if not 256 <= a < 2816: return None
        return I(0, 0, (lambda l, x: f'D0 {a} + C@ {R(d)} C!') if e == 0x9000 else (lambda l, x: f'{R(d)} C@ D0 {a} + C!'), 2, 2)
    mm = None
    if o & 0xd000 == 0x8000: q = o & 7 | o >> 7 & 24 | o >> 8 & 32; mm = (28 if o & 8 else 30, q, 0, bool(o & 0x200))
    elif o & 0xfc00 == 0x9000:
        m = {12: (26, 0), 13: (26, 1), 14: (26, -1), 9: (28, 1), 10: (28, -1), 1: (30, 1), 2: (30, -1)}.get(o & 15)
        if m: mm = (m[0], 0, m[1], bool(o & 0x200))
    if mm:
        P, q, step, st = mm
        if step and d in (P, P+1): return None
        def code(l, bail):
            s = f'{PAIR(P)}'+(f' {q} + 65535 AND' if q else '')+(' 1- 65535 AND' if step < 0 else '')+f' TO a a 256 2816 WITHIN 0= IF {bail} THEN '
            s += f'{R(d)} C@ D0 a + C!' if st else f'D0 a + C@ {R(d)} C!'
            return s+(f' a {"1+ 65535 AND " if step > 0 else ""}{SETP(P)}' if step else '')
        return I(0, 0, code, 2, sync=True)
    if e in (0x9004, 0x9005) or o == 0x95c8:
        D = 0 if o == 0x95c8 else d
        if e == 0x9005 and d in (30, 31): return None
        return I(0, 0, lambda l, bail: f'{PAIR(30)} TO a a 32767 > IF {bail} THEN F0 a + C@ {R(D)} C!'+(f' a 1+ {SETP(30)}' if e == 0x9005 else ''), 3)
    SP = 'SPL C@ SPH C@ 8 LSHIFT OR TO s'; SPS = 'DUP SPL C! 8 RSHIFT SPH C!'
    if e == 0x920f: return I(0, 0, lambda l, bail: f'{SP} s 256 2816 WITHIN 0= IF {bail} THEN {R(d)} C@ D0 s + C! s 1- {SPS}', 2)
    if e == 0x900f: return I(0, 0, lambda l, bail: f'{SP} s 255 2815 WITHIN 0= IF {bail} THEN s 1+ TO s D0 s + C@ {R(d)} C! s {SPS}', 2)
    if o & 0xf800 == 0xb000:
        a = (o & 15 | o >> 5 & 48)+32
        if a in (93, 94): return I(0, 0, lambda l, x: f'D0 {a} + C@ {R(d)} C!')
        if a == 95: return I(0, 63, lambda l, x: f'f {R(d)} C!')
        return None
    if o == 0x94f8: return I(0, 0, lambda l, x: 'f 127 AND TO f')
    if o & 0xfe08 == 0xfa00: return I(0, 0, lambda l, x: f'f 191 AND {R(d)} C@ {o & 7} RSHIFT 1 AND 6 LSHIFT OR TO f')
    if o & 0xfe08 == 0xf800: return I(0, 0, lambda l, x: f'{R(d)} C@ {255-(1 << (o & 7))} AND f 6 RSHIFT 1 AND {o & 7} LSHIFT OR {R(d)} C!')
    push = lambda ret: lambda l, bail: f'{SP} s 257 2816 WITHIN 0= IF {bail} THEN {ret & 255} D0 s + C! {ret >> 8} D0 s + 1- C! s 2 - {SPS}'
    if o & 0xf000 == 0xc000: return I(0, 0, lambda l, x: '', 2, go=n+sx(o & 4095, 12))
    if o & 0xf000 == 0xd000: return I(0, 0, push(n), 3, go=n+sx(o & 4095, 12))
    if o & 0xfe0e == 0x940c: return I(0, 0, lambda l, x: '', 3, 2, go=w(n))
    if o & 0xfe0e == 0x940e: return I(0, 0, push(n+1), 4, 2, go=w(n))
    if o == 0x9508: return I(0, 0, lambda l, bail: f'{SP} s 255 2814 WITHIN 0= IF {bail} THEN D0 s + 1+ C@ 8 LSHIFT D0 s + 2 + C@ OR TO a a 16383 > IF {bail} THEN s 2 + {SPS}', 4, ret=True)
    if o & 0xf800 == 0xf000: return I(0, 0, None, 1, sync=True, cond=f'f {1 << (o & 7)} AND', inv=bool(o & 0x400), to=n+sx(o >> 3 & 127, 7), tcost=2)
    sk = 2 if long(w(n)) else 1
    if o & 0xfc08 == 0xfc00: return I(0, 0, None, 1, sync=True, cond=f'{R(d)} C@ {1 << (o & 7)} AND', inv=not o & 0x200, to=n+sk, tcost=1+sk)
    if t == 0x1000: return I(0, 0, None, 1, sync=True, cond=f'{R(d)} C@ {R(r)} C@ =', inv=False, to=n+sk, tcost=1+sk)
    return None
MAXC = int(sys.argv[5]) if len(sys.argv) > 5 else 60; TOP = int(sys.argv[4]) if len(sys.argv) > 4 else 60
def trace(entry):
    pc, ops, seen, acc = entry, [], set(), 0
    while pc not in seen:
        i = op(pc)
        if not i or acc+max(i['cost'], i.get('tcost', 0)) > MAXC: break
        seen.add(pc); i = dict(i, pc=pc, acc=acc); ops.append(i); nx = pc+i['len']
        if i.get('ret'): return ops, None
        if 'cond' in i: i['follow'] = H(nx) < H(pc)/2 and H(i['to']) > H(nx); acc += i['tcost'] if i['follow'] else i['cost']; pc = i['to'] if i['follow'] else nx
        else: acc += i['cost']; pc = i.get('go', nx)
    return ops, pc
def emit(entry):
    ops, end = trace(entry)
    if not ops: return None
    out = lambda target, acc: f'f {target} {acc} XIT'
    live = ALL; code = []
    for i in reversed(ops):
        bail = out(i['pc'], i['acc'])+' EXIT'
        if 'cond' in i:
            inv = i['inv'] != i['follow']; tgt, c = (i['pc']+i['len'], i['cost']) if i['follow'] else (i['to'], i['tcost'])
            s = f"{i['cond']}{' 0=' if inv else ''} IF {out(tgt, i['acc']+c)} EXIT THEN"
        else: s = i['code'](live, bail)
        live = live & ~i['defs'] | i['uses']
        if i['sync']: live = ALL
        code.append(s)
    last = ops[-1]; acc = last['acc']+(last['tcost'] if last.get('follow') else last['cost']); code.reverse()
    code.append(out('a' if end is None else end, acc)); worst = max(i['acc']+max(i['cost'], i.get('tcost', 0)) for i in ops)
    return f": B{entry:X} SREG C@ 0 0 0 0 0 {{ f a b c r s -- }}\n "+'\n '.join(c for c in code if c)+f" ;\n' B{entry:X} {entry} 2 * CELLS AB@BLK + ! {worst} {entry} 2 * 1+ CELLS AB@BLK + !\n", ops
lead, prev = set(), None
for p in sorted(hist):
    i = op(prev) if prev is not None else None
    if prev is None or H(p) != H(prev) or not i or 'cond' in i or 'go' in i or i.get('ret') or p-prev > 2: lead.add(p)
    prev = p
todo = [p for p in lead if H(p) > total*2e-5]; done = {}
while todo:
    p = todo.pop()
    if p in done: continue
    e = emit(p); done[p] = e
    if e:
        ops, end = trace(p)
        for q in [end]+[i['pc']+i['len'] if i.get('follow') else i['to'] for i in ops if 'cond' in i]:
            if q is not None and H(q) > total*2e-5: todo.append(q)
good = {p: e for p, e in sorted(((p, e) for p, e in done.items() if e), key=lambda x: -H(x[0]))[:TOP]}
open(sys.argv[3], 'w').write('\\ Generated by gen.py (1694 prototype).\n'+''.join(e[0] for _, e in sorted(good.items()))); print('traces', len(good), 'mean length', sum(len(e[1]) for e in good.values())/len(good))
