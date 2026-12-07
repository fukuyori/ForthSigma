"""Original hand-assembled ROM and strict HEX fixtures; no AVR toolchain needed.

Run from repository root: python emu/arduboy/tools/fixtures.py
Only writes .work/arduboy/1484/. The executable emulator remains Forth only.
Word annotations and expected state are in tests/roms/sum.md.
"""
from pathlib import Path

out = Path('.work/arduboy/1484')
out.mkdir(parents=True, exist_ok=True)


def record(address, kind, data=b''):
    raw = bytes([len(data), address >> 8, address & 255, kind]) + data
    return ':' + (raw + bytes([-sum(raw) & 255])).hex().upper()


def save(name, text):
    (out / (name + '.hex')).write_bytes(text.encode('latin1'))


eof = record(0, 1)
words = [0xE00A, 0xE010, 0x0F10, 0x950A, 0xF7E9, 0x9310, 0x0300, 0xCFFF]
program = b''.join(w.to_bytes(2, 'little') for w in words)
save('sum', record(0, 0, program) + '\n' + eof + '\n')
good = {
    'lowercase': record(0, 0, b'\xEF\xCD\xAB').lower() + '\n' + eof.lower(),
    'spaces': '\t \n \t' + record(1, 0, b'\x12\x34\x56') + '\t \r\n ' + eof + ' \r\n\t',
    'last': record(32767, 0, b'\x42') + '\n' + eof,
    'extensions': '\n'.join([record(0, 2, b'\0\1'), record(2, 0, b'\xAA'),
                             record(0, 4, b'\0\0'), record(3, 0, b'\xBB'),
                             record(0, 3, b'\x01\x02\x03\x04'),
                             record(0, 5, b'\x05\x06\x07\x08'), eof]),
    'no-eof': record(0, 0, b'\x12\x34') + '\r\n' + record(2, 0, b'\x56\x78'),
    'maxrecord': record(0, 0, bytes(range(255))) + '\n' + eof,
}
for name, text in good.items():
    save(name, text)
data = record(0, 0, b'\0\0')
bad = {
    'checksum': data[:-2] + 'FF\n' + eof,
    'length': ':030000000000FC\n' + eof,
    'odd': ':00000001F\n',
    'digit': ':02000000000GFE\n' + eof,
    'bom': '\xef\xbb\xbf' + data + '\n' + eof,
    'colon': data[1:] + '\n' + eof,
    'inside-space': data[:5] + ' ' + data[5:] + '\n' + eof,
    'comment': data + ';comment\n' + eof,
    'duplicate': data + '\n' + data + '\n' + eof,
    'overlap': data + '\n' + record(1, 0, b'\0') + '\n' + eof,
    'no-eof-cut': data + '\n' + record(2, 0, b'\0\0')[:12],
    'no-eof-empty': '\n',
    'two-eof': data + '\n' + eof + '\n' + eof,
    'after-eof': data + '\n' + eof + '\n' + data,
    'empty': eof,
    'zero-data': record(0, 0) + '\n' + eof,
    'eof-count': data + '\n' + record(0, 1, b'\0'),
    'eof-address': data + '\n' + record(1, 1),
    'unknown': record(0, 6) + '\n' + data + '\n' + eof,
    'segment-count': record(0, 2, b'\0') + '\n' + data + '\n' + eof,
    'segment-address': record(1, 2, b'\0\0') + '\n' + data + '\n' + eof,
    'linear-count': record(0, 4, b'\0') + '\n' + data + '\n' + eof,
    'linear-address': record(1, 4, b'\0\0') + '\n' + data + '\n' + eof,
    'start3-count': record(0, 3, b'\0\0') + '\n' + data + '\n' + eof,
    'start3-address': record(1, 3, b'\0\0\0\0') + '\n' + data + '\n' + eof,
    'start5-count': record(0, 5, b'\0\0') + '\n' + data + '\n' + eof,
    'start5-address': record(1, 5, b'\0\0\0\0') + '\n' + data + '\n' + eof,
    'past-flash': record(32768, 0, b'\0') + '\n' + eof,
    'past-end': record(32767, 0, b'\0\0') + '\n' + eof,
    'boundary': record(65535, 0, b'\0\0') + '\n' + eof,
    'linear-high': record(0, 4, b'\xff\xff') + '\n' + data + '\n' + eof,
    'segment-high': record(0, 2, b'\xff\xff') + '\n' + data + '\n' + eof,
    'longline': ' ' + ':' + '0' * 522,
    'cr-inside': data[:3] + '\r' + data[3:] + '\n' + eof,
    'bare-cr': data + '\n' + eof + '\r',
    'large': '\n' * (1048576 + 1),
}
for name, text in bad.items():
    save('bad-' + name, text)
good_max = data + '\n' + eof + '\n'
save('maxfile', good_max + '\n' * (1048576 - len(good_max)))
# Generated test calls are a fixture manifest, not an opcode decoder/oracle.
calls = '\n'.join(f' S" .work/arduboy/1484/bad-{name}.hex" AB@TEST-HEX-FAIL'
                  for name in bad)
(out / 'bad-cases.fs').write_text(': AB@TEST-HEX-ALL-BAD\n' + calls + '\n;\n', encoding='ascii', newline='\n')
print('HEX fixtures: good=8 bad=' + str(len(bad)))
