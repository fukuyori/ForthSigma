"""1694: basic blocks by executed instructions. Usage: blocks.py HEX HIST"""
import re, subprocess, sys
h = {int(a): int(b) for a, b in re.findall(r'^H (\d+) (\d+)', open(sys.argv[2]).read(), re.M)}
o = subprocess.run(['python3', '.work/arduboy/1487/avrdis.py', sys.argv[1], '0x0', '0', '16000'], capture_output=True, text=True).stdout
ins = {int(m[1], 16): m[2] for m in re.finditer(r'0x([0-9a-f]+): (.*)', o)}; tot = sum(h.values())
FLOW = re.compile(r'(br\w+|rjmp|jmp|rcall|call|ret|reti|icall|ijmp|cpse|sbrc|sbrs|sbic|sbis|sleep)\b')
pcs = sorted(h); blocks = []; cur = []
for p in pcs:
    if cur and (h[p] != h[cur[-1]] or FLOW.match(ins.get(cur[-1], '?')) or p-cur[-1] > 2): blocks.append(cur); cur = []
    cur.append(p)
blocks.append(cur); blocks.sort(key=lambda b: -h[b[0]]*len(b)); acc = 0
print('instructions', tot, 'addresses', len(pcs), 'blocks', len(blocks), 'mean length executed %.2f' % (tot/sum(h[b[0]] for b in blocks)))
for n, b in enumerate(blocks, 1):
    acc += h[b[0]]*len(b)
    if n in (1, 5, 10, 20, 40, 80, 160, 320): print(f'top {n} blocks: {acc/tot:.1%}')
for b in blocks[:8]: print(f'{h[b[0]]*len(b)/tot:.1%} x{h[b[0]]}', hex(b[0]), '; '.join(ins.get(p, '?') for p in b)[:300])
mn = {}
for p in pcs: k = ins.get(p, '?').split(' ')[0]; mn[k] = mn.get(k, 0)+h[p]
print(' '.join(f'{k}:{v/tot:.1%}' for k, v in sorted(mn.items(), key=lambda x: -x[1])[:24]))
