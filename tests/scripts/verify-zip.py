#!/usr/bin/env python3
"""Check the ZIP words of EXTENSION against Python's zipfile, zip, and damaged files."""
import argparse
import io
import random
import os
import shutil
import struct
import subprocess
import tempfile
import time
import warnings
import zipfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FORMAT, UNSUPPORTED, DATA, ERANGE, ENOENT = -320, -321, -322, -546, -514

PRELUDE = r'''
REQUIRE-EXTENSION ALSO EXTENSION DECIMAL
VARIABLE BUF 0 BUF !
: U.N ( n -- ) 0 .R SPACE ;
\ One line for each file: the ior of ZIP-OPEN, then for each entry its size, name, ior, and CRC.
: SHOW { zip | size -- }
   zip ZIP-COUNT U.N
   zip ZIP-COUNT 0 ?DO
      I zip ZIP-SIZE TO size
      I zip ZIP-NAME 0 -ROT CRC32 U.N size U.N
      size 20000000 > IF 0 0 I zip ZIP-READ U.N U.N 0 U.N ELSE
         size 16 + ALLOCATE THROW BUF !  BUF @ size 16 + 165 FILL
         BUF @ 8 + size I zip ZIP-READ U.N U.N
         0 BUF @ 8 + size CRC32 U.N
         BUF @ C@ 165 <> BUF @ 7 + C@ 165 <> OR BUF @ 8 + size + C@ 165 <> OR BUF @ size 15 + + C@ 165 <> OR
         IF ." OUTSIDE " THEN
         BUF @ FREE THROW
      THEN
   LOOP ;
: CASE: ( c-addr u -- )
   ZIP-OPEN DUP U.N IF U.N ELSE DUP SHOW ZIP-CLOSE U.N THEN
   DEPTH IF ." DEPTH " .S CLEARSTACK THEN CR ;
CR .( READY) CR
'''


class Forth:
    def __init__(self, sigma, folder):
        self.sigma, self.folder = sigma, folder

    def run(self, code):
        source = self.folder / 'check.fs'
        source.write_text(PRELUDE + code + '\nBYE\n', encoding='utf-8')
        result = subprocess.run([str(self.sigma.resolve()), str(source)], cwd=self.folder, capture_output=True, timeout=600)
        if result.returncode or result.stderr.strip():
            raise AssertionError((result.returncode, result.stderr[-500:], result.stdout[-500:]))
        lines = result.stdout.decode().splitlines()
        return lines[lines.index('READY') + 1:]

    def open_all(self, files):
        """The numbers SHOW prints for each of the byte strings."""
        names = []
        for index, data in enumerate(files):
            name = 'c%05d.zip' % index
            (self.folder / name).write_bytes(data)
            names.append(name)
        lines = self.run('\n'.join('S" %s" CASE:' % name for name in names))
        assert len(lines) == len(files), (len(lines), len(files), lines[-2:])
        for name in names:
            (self.folder / name).unlink()
        return [[int(word) for word in line.split()] for line in lines]


def expected(entries):
    """entries: (name bytes, data) -> what SHOW prints for a good file."""
    out = [0, len(entries)]
    for name, data in entries:
        out += [zlib.crc32(name), len(data), 0, len(data), zlib.crc32(data)]
    return out + [0]


def python_zip(entries, method, comment=b'', stream=False):
    raw = io.BytesIO()

    class Pipe(io.RawIOBase):
        # Without seek and tell zipfile writes data descriptors.
        def writable(self):
            return True

        def write(self, data):
            return raw.write(data)
    with zipfile.ZipFile(Pipe() if stream else raw, 'w', method) as archive:
        for name, data in entries:
            archive.writestr(name, data)
        archive.comment = comment
    return raw.getvalue()


def reading(forth):
    rng = random.Random(1707)
    text = b'The quick brown fox jumps over the lazy dog. ' * 300
    entries = [('a.txt', b'hello'), ('empty', b''), ('dir/', b''), ('dir/b.bin', rng.randbytes(70000)), ('text', text),
               ('日本語.txt', 'テスト'.encode()), ('zeros', bytes(300000)), ('one', b'x')]
    raw = [(name.encode(), data) for name, data in entries]
    good = []
    for method in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
        for comment in (b'', b'a comment', b'PK\x05\x06' + bytes(30), bytes(65535)):
            good.append((python_zip(entries, method, comment), expected(raw)))
        good.append((python_zip(entries, method, stream=True), expected(raw)))
        good.append((python_zip([], method), [0, 0, 0]))
    many = [('n%d' % i, b'%d' % i) for i in range(3000)]
    good.append((python_zip(many, zipfile.ZIP_DEFLATED), expected([(n.encode(), d) for n, d in many])))
    for (data, want), got in zip(good, forth.open_all([data for data, _ in good])):
        assert got == want, (len(data), want[:12], got[:12])
    print('PASS', len(good), 'files of zipfile')

    if shutil.which('zip'):
        made = forth.folder / 'made'
        made.mkdir()
        (made / 'x.txt').write_bytes(text)
        (made / 'r.bin').write_bytes(entries[3][1])
        subprocess.run(['zip', '-q', '../tool.zip', 'x.txt', 'r.bin'], cwd=made, check=True)
        got = forth.open_all([(forth.folder / 'tool.zip').read_bytes()])[0]
        assert got == expected([(b'x.txt', text), (b'r.bin', entries[3][1])]), got
        print('PASS file of zip')

    base = python_zip([('a', b'hello hello hello hello'), ('b', b'world')], zipfile.ZIP_DEFLATED)
    end = len(base) - 22
    start, size = struct.unpack_from('<I', base, end + 16)[0], struct.unpack_from('<I', base, end + 12)[0]

    def changed(at, form, value, data=base):
        out = bytearray(data)
        struct.pack_into(form, out, at, value)
        return bytes(out)
    ok = forth.open_all([base])[0]
    assert ok[0] == 0 and ok[1] == 2

    whole = [  # the ior of ZIP-OPEN
        (b'', FORMAT), (b'PK', FORMAT), (bytes(22), FORMAT), (bytes(70000), FORMAT), (base[:-1], FORMAT), (base + b'x', FORMAT),
        (b'x' * 100 + base, FORMAT), (changed(end + 4, '<H', 1), UNSUPPORTED), (changed(end + 6, '<H', 1), UNSUPPORTED),
        (changed(end + 8, '<H', 1), UNSUPPORTED), (changed(end + 8, '<I', 0xFFFFFFFF), UNSUPPORTED),
        (changed(end + 12, '<I', 0xFFFFFFFF), UNSUPPORTED), (changed(end + 16, '<I', 0xFFFFFFFF), UNSUPPORTED),
        (changed(end + 8, '<I', 0x00010001), FORMAT), (changed(end + 8, '<I', 0x00030003), FORMAT), (changed(end + 8, '<I', 0xFFFEFFFE), FORMAT),
        (changed(end + 12, '<I', size - 1), FORMAT), (changed(end + 12, '<I', size + 1), FORMAT), (changed(end + 12, '<I', 0xFFFFFFFE), FORMAT),
        (changed(end + 16, '<I', start + 1), FORMAT), (changed(end + 16, '<I', 0xFFFFFFFE), FORMAT),
        (changed(start, '<I', 0), FORMAT), (changed(start + 28, '<H', 0xFFFF), FORMAT), (changed(start + 30, '<H', 0xFFFF), FORMAT),
        (changed(start + 32, '<H', 2), FORMAT)]
    for index, ((_, want), got) in enumerate(zip(whole, forth.open_all([data for data, _ in whole]))):
        assert got == [want, 0], (index, want, got)
    print('PASS', len(whole), 'files refused by ZIP-OPEN')

    stored = python_zip([('a', b'hello hello hello hello'), ('b', b'world')], zipfile.ZIP_STORED)
    sstart = struct.unpack_from('<I', stored, len(stored) - 6)[0]
    entry = [  # the ior of ZIP-READ of the first entry; the second can still be read
        (changed(start + 8, '<H', 1), UNSUPPORTED), (changed(start + 8, '<H', 0x40), UNSUPPORTED), (changed(start + 10, '<H', 12), UNSUPPORTED), (changed(start + 34, '<H', 1), UNSUPPORTED), (changed(start + 34, '<H', 0xFFFF), UNSUPPORTED),
        (changed(start + 20, '<I', 0xFFFFFFFF), UNSUPPORTED), (changed(start + 24, '<I', 0xFFFFFFFF), UNSUPPORTED), (changed(start + 42, '<I', 0xFFFFFFFF), UNSUPPORTED),
        (changed(start + 16, '<I', 1), DATA), (changed(start + 24, '<I', 22), DATA), (changed(start + 24, '<I', 24), DATA), (changed(start + 24, '<I', 0), DATA),
        (changed(start + 20, '<I', 1), DATA), (changed(start + 20, '<I', 0), DATA), (changed(start + 20, '<I', 0xFFFFFFFE), FORMAT),
        (changed(start + 42, '<I', start - 29), FORMAT), (changed(start + 42, '<I', 0xFFFFFFFE), FORMAT), (changed(start + 42, '<I', 1), FORMAT),
        (changed(26, '<H', 0xFFFF), FORMAT), (changed(28, '<H', 0xFFFF), FORMAT), (changed(0, '<I', 0), FORMAT), (changed(31, '<B', 0xFF), DATA),
        (changed(sstart + 20, '<I', 22, stored), DATA), (changed(sstart + 20, '<I', 24, stored), DATA), (changed(sstart + 24, '<I', 22, stored), DATA),
        (changed(40, '<B', 0, stored), DATA)]
    for index, ((_, want), got) in enumerate(zip(entry, forth.open_all([data for data, _ in entry]))):
        assert got[:2] == [0, 2] and got[4] == want and got[5] == 0, (index, want, got)
        assert got[7:] == [zlib.crc32(b'b'), 5, 0, 5, zlib.crc32(b'world'), 0][:len(got[7:])] and len(got) == 13, (index, got)
    print('PASS', len(entry), 'entries refused by ZIP-READ')

    allowed = {0, FORMAT, UNSUPPORTED, DATA}
    cases = [base[:cut] for cut in range(len(base))]
    for data in (base, stored):
        for bit in range(len(data) * 8):
            out = bytearray(data)
            out[bit // 8] ^= 1 << (bit % 8)
            cases.append(bytes(out))
    for _ in range(1500):
        out = bytearray(rng.choice((base, stored)))
        for _ in range(rng.randrange(1, 6)):
            out[rng.randrange(len(out))] = rng.choice((0, 1, 0x7F, 0x80, 0xFF, rng.randrange(256)))
        cases.append(bytes(out))
    for got in forth.open_all(cases):
        assert got[0] in allowed, got
        if got[0] == 0:
            assert len(got) == 3 + 5 * got[1] and got[-1] == 0, got
            for i in range(got[1]):
                # SHOW gives an entry that claims more than 20 MB no memory.
                assert got[4 + 5 * i] in (allowed if got[3 + 5 * i] <= 20000000 else {ERANGE, UNSUPPORTED}), got
    print('PASS', len(cases), 'cut or changed files: no crash, nothing outside the area')


def contracts(forth):
    (forth.folder / 'k.zip').write_bytes(python_zip([('a', b'hello'), ('A', b'upper'), ('a', b'again')], zipfile.ZIP_DEFLATED))
    got = forth.run(r'''
: T ( n -- ) U.N ;
S" none.zip" ZIP-OPEN T T CR
VARIABLE Z  S" k.zip" ZIP-OPEN T Z !  CREATE AREA-B 64 ALLOT  AREA-B 64 165 FILL CR
S" a" Z @ ZIP-FIND T T S" A" Z @ ZIP-FIND T T S" b" Z @ ZIP-FIND T S" " Z @ ZIP-FIND T CR
AREA-B 4 0 Z @ ZIP-READ T T AREA-B C@ T AREA-B 64 1 Z @ ZIP-READ T T AREA-B 5 TYPE SPACE AREA-B 5 + C@ T CR
AREA-B 64 3 Z @ ' ZIP-READ CATCH T CLEARSTACK -1 Z @ ' ZIP-NAME CATCH T CLEARSTACK 3 Z @ ' ZIP-SIZE CATCH T CLEARSTACK
AREA-B -1 0 Z @ ' ZIP-READ CATCH T CLEARSTACK -5 9 0 Z @ ' ZIP-READ CATCH T CLEARSTACK CR
Z @ ZIP-CLOSE T Z @ ' ZIP-CLOSE CATCH T CLEARSTACK Z @ ' ZIP-COUNT CATCH T CLEARSTACK 0 ' ZIP-COUNT CATCH T CLEARSTACK -8 ' ZIP-CLOSE CATCH T CLEARSTACK AREA-B ' ZIP-COUNT CATCH T CLEARSTACK CR
\ Memory and file ids are given back: far more rounds than either would last.
: ROUNDS 3000 0 DO S" k.zip" ZIP-OPEN THROW >R AREA-B 64 0 R@ ZIP-READ THROW DROP R> ZIP-CLOSE THROW
   S" check.fs" ZIP-OPEN ZIP-E-FORMAT <> THROW THROW LOOP ; ROUNDS 33000000 ALLOCATE NIP 0= T DEPTH T CR
''')
    assert [line.strip() for line in got] == ['%d 0' % ENOENT, '0', '-1 0 -1 1 0 0', '%d 0 165 0 5 upper 165' % ERANGE, '-24 -24 -24 -9 -9',
                                              '0 -24 -24 -24 -24 -24', '-1 0'], got
    print('PASS names, areas, closed zips, and 3000 rounds')


def writing(forth):
    rng = random.Random(1708)
    files = {'a.txt': b'hello', 'empty': b'', 'one': b'x', 'two': b'xx', 'dir/': b'', 'dir/sub/random.bin': rng.randbytes(70000),
             '\u65e5\u672c\u8a9e/\u30c6\u30b9\u30c8.txt': b'utf-8 ' * 50, 'zeros': bytes(1000000), '...': b'dots', 'a..b/..c/d..': b'dots too'}
    source = forth.folder / 'in'
    source.mkdir()
    code = ['VARIABLE Z S" w.zip" ZIP-CREATE U.N Z ! CR']
    for index, (name, data) in enumerate(files.items()):
        (source / str(index)).write_bytes(data)
        code.append('S" in/%d" SLURP-FILE S" %s" Z @ ZIP-ADD U.N DEPTH U.N CR' % (index, name))
    code.append('Z @ ZIP-CLOSE U.N Z @ \' ZIP-CLOSE CATCH U.N CLEARSTACK S" w.zip" CASE:')
    before = time.time()
    got = forth.run('\n'.join(code))
    assert got[0].strip() == '0' and all(line.strip() == '0 0' for line in got[1:-1]), got
    assert got[-1].startswith('0 -24 '), got[-1]
    assert [int(word) for word in got[-1].split()[2:]] == expected([(name.encode(), data) for name, data in files.items()]), got[-1]
    path = forth.folder / 'w.zip'
    with zipfile.ZipFile(path) as archive:
        assert archive.testzip() is None and archive.namelist() == list(files)
        for info in archive.infolist():
            data = files[info.filename]
            assert archive.read(info) == data and info.is_dir() == info.filename.endswith('/')
            assert info.compress_size <= info.file_size and (info.compress_type == 8) == (info.compress_size < info.file_size), info
            made = time.mktime(info.date_time + (0, 0, -1))
            assert before - 3 <= made <= time.time() + 1, (info.date_time, before)
        assert archive.getinfo('zeros').compress_size < 2000 and archive.getinfo('dir/sub/random.bin').compress_type == 0
    if shutil.which('unzip'):
        subprocess.run(['unzip', '-tq', str(path)], check=True, stdout=subprocess.DEVNULL)
    print('PASS', len(files), 'entries written, read by ZIP-READ, zipfile and unzip')

    got = forth.run(r'''
: T ( n -- ) U.N ;
VARIABLE Z  S" n.zip" ZIP-CREATE T Z !  CREATE LONG-N 65536 ALLOT LONG-N 65536 97 FILL
: BAD ( c-addr u -- ) 2>R S" data" 2R> Z @ ZIP-ADD T ; CR
S" " BAD S" /a" BAD S" ../a" BAD S" a/../b" BAD S" a/.." BAD S" .." BAD S" a\b" BAD S\" a\zb" BAD S" d/" BAD S\" \xFF" BAD S\" a\xC3" BAD LONG-N 65536 BAD CR
LONG-N 65535 BAD S" a" BAD S" a" BAD DEPTH T CR
PAD -1 S" x" Z @ ' ZIP-ADD CATCH T CLEARSTACK PAD 1 PAD -1 Z @ ' ZIP-ADD CATCH T CLEARSTACK -9 1 S" x" Z @ ' ZIP-ADD CATCH T CLEARSTACK
Z @ ' ZIP-COUNT CATCH T CLEARSTACK S" n" Z @ ' ZIP-FIND CATCH T CLEARSTACK CR
Z @ ZIP-CLOSE T S" e.zip" ZIP-CREATE T ZIP-CLOSE T S" none/x.zip" ZIP-CREATE T T CR
S" n.zip" ZIP-OPEN T Z ! Z @ ZIP-COUNT T 0 Z @ ZIP-NAME NIP T S" data" S" q" Z @ ' ZIP-ADD CATCH T CLEARSTACK Z @ ZIP-CLOSE T CR
\ Without memory for the compressor nothing is written, and the zip can be used further.
S" m.zip" ZIP-CREATE T Z ! S" small" S" 1" Z @ ZIP-ADD T  33400000 ALLOCATE THROW
S" small" S" 2" Z @ ZIP-ADD -257 = T  DUP 33400000 S" 3" Z @ ZIP-ADD -500 < T  FREE THROW S" small" S" 4" Z @ ZIP-ADD T DEPTH T Z @ ZIP-CLOSE T CR
: ROUNDS 2000 0 DO S" r.zip" ZIP-CREATE THROW >R S" hello hello hello" S" a" R@ ZIP-ADD THROW S" x" S" /" R@ ZIP-ADD ZIP-E-NAME <> THROW R> ZIP-CLOSE THROW LOOP ;
ROUNDS 33000000 ALLOCATE 0= T FREE THROW DEPTH T CR
\ 65534 entries are the most.
: MANY 65534 0 DO PAD 0 I 0 <# #S #> Z @ ZIP-ADD THROW LOOP ; S" l.zip" ZIP-CREATE T Z ! MANY PAD 0 S" more" Z @ ZIP-ADD T Z @ ZIP-CLOSE T CR
''')
    want = ['0', ' '.join(['-324'] * 12), '0 0 0 0', '-9 -9 -9 -24 -24', '0 0 0 %d 0' % ENOENT, '0 3 65535 -24 0', '0 0 -1 -1 0 0 0', '-1 0', '0 -323 0']
    assert [line.strip() for line in got] == want, [pair for pair in zip(got, want) if pair[0].strip() != pair[1]]
    for name, count in (('n', 3), ('e', 0), ('m', 2), ('r', 1), ('l', 65534)):
        with zipfile.ZipFile(forth.folder / (name + '.zip')) as archive:
            assert archive.testzip() is None and len(archive.namelist()) == count, name
    print('PASS names, limits, areas, memory, and 2000 rounds')

    # A step limit at every place of ZIP-ADD and ZIP-CLOSE: whatever says 0 has made a good file.
    got = forth.run(r'''
VARIABLE Z  VARIABLE RESULT-L  VARIABLE GAP  CREATE NAME-L 1200 ALLOT NAME-L 1200 98 FILL
: ADD-L S" again again again" NAME-L 1200 Z @ ZIP-ADD RESULT-L ! ;
: CLOSE-L Z @ ZIP-CLOSE RESULT-L ! ;
: START-L S" s.zip" ZIP-CREATE THROW Z ! S" first first first" S" 1" Z @ ZIP-ADD THROW 64 ALLOCATE THROW GAP ! ;
: GOOD? { n most -- } S" s.zip" ZIP-OPEN IF DROP ." BAD " EXIT THEN >R
   R@ ZIP-COUNT n most 1+ WITHIN 0= IF ." COUNT " THEN R@ ZIP-COUNT 0 ?DO PAD 80 I R@ ZIP-READ NIP IF ." DATA " THEN LOOP R> ZIP-CLOSE DROP ;
: ADDS ( steps -- limited? ) START-L 1 RESULT-L ! ['] ADD-L SWAP EXEC-LIMITED DUP IF -280 <> IF ." ODD " THEN
      \ Stopped: the entry can be added again (it may be there already), or the zip says that it failed.
      ADD-L RESULT-L @ IF Z @ ZIP-CLOSE 0= IF ." LOST " THEN ELSE CLOSE-L RESULT-L @ IF ." CLOSE " THEN 2 3 GOOD? THEN TRUE
   ELSE DROP CLOSE-L 2 2 GOOD? FALSE THEN GAP @ FREE DROP ;
: CLOSES ( steps -- limited? ) START-L 1 RESULT-L ! ['] CLOSE-L SWAP EXEC-LIMITED DUP IF DROP
      Z @ ['] ZIP-CLOSE CATCH IF DROP ELSE 0= IF 1 1 GOOD? THEN THEN TRUE
   ELSE DROP 1 1 GOOD? FALSE THEN GAP @ FREE DROP ;
: ALL-L 1 BEGIN DUP ADDS WHILE 1+ REPEAT U.N 1 BEGIN DUP CLOSES WHILE 1+ REPEAT U.N ; ALL-L DEPTH U.N CR
'''.replace('\\\\', '\\'))
    words = got[-1].split()
    assert len(got) == 1 and len(words) == 3 and int(words[0]) > 100 and int(words[1]) > 50 and words[2] == '0', got[-1][-400:]
    print('PASS a step limit at', int(words[0]) + int(words[1]), 'places')

    if os.path.exists('/dev/full'):
        (forth.folder / 'full.zip').symlink_to('/dev/full')
        got = forth.run(r'''
VARIABLE Z  CREATE BIG-A 300000 ALLOT  : NOISE 1 300000 0 DO 1103515245 * 12345 + DUP 16 RSHIFT BIG-A I + C! LOOP DROP ; NOISE
S" full.zip" ZIP-CREATE U.N Z ! BIG-A 300000 S" a" Z @ ZIP-ADD U.N S" b" S" b" Z @ ZIP-ADD U.N Z @ ZIP-CLOSE U.N DEPTH U.N CR
S" full.zip" ZIP-CREATE U.N Z ! S" b" S" b" Z @ ZIP-ADD U.N Z @ ZIP-CLOSE U.N DEPTH U.N 33000000 ALLOCATE NIP 0= U.N CR
''')
        assert [line.strip() for line in got] == ['0 -540 -540 -540 0', '0 0 -540 0 -1'], got
        print('PASS a full disk: the error stays, everything is given back')


def main():
    warnings.simplefilter('ignore', UserWarning)  # the same name twice
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sigma', type=Path, default=ROOT / 'zig-out/bin/sigma')
    arguments = parser.parse_args()
    work = ROOT / '.work/1704'
    work.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='zip-', dir=work) as folder:
        forth = Forth(arguments.sigma, Path(folder))
        reading(forth)
        contracts(forth)
        writing(forth)


if __name__ == '__main__':
    main()
