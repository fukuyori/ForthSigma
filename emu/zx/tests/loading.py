#!/usr/bin/env python3
"""Loading with the ROM of emu/zx: a tape of a BASIC program that loads and runs machine code, as .tap and as
.tzx (with blocks of text, pauses and groups around the data), typed LOAD "" and ENTER on the keyboard. The code
must have run. The same on the 128K, with ENTER on Tape Loader in the menu of its ROM. Tapes that cannot be read
must give -4594, and other names -4595.

    python3 emu/zx/tests/loading.py SIGMA     (from the repository root)
"""
import os
import subprocess
import sys
import tempfile

MARK = 0x9000  # the code writes 42 there


def block(flag, data):
    parity = flag
    for b in data:
        parity ^= b
    return bytes([flag]) + bytes(data) + bytes([parity])


def header(kind, name, length, param1, param2):
    name = name.encode().ljust(10)[:10]
    return block(0, bytes([kind]) + name + bytes([length & 255, length >> 8, param1 & 255, param1 >> 8,
                                                  param2 & 255, param2 >> 8]))


def basic_line(number, text):
    return bytes([number >> 8, number & 255, len(text) & 255, len(text) >> 8]) + text


# 10 LOAD "" CODE : RANDOMIZE USR 32768
PROGRAM = basic_line(10, bytes([0xEF, 0x22, 0x22, 0xAF, 0x3A, 0xF9, 0xC0]) + b"32768"
                     + bytes([0x0E, 0, 0, 0x00, 0x80, 0, 0x0D]))
# LD A,42 : LD (MARK),A : LD A,2 : OUT ($FE),A : RET
CODE = bytes([0x3E, 42, 0x32, MARK & 255, MARK >> 8, 0x3E, 2, 0xD3, 0xFE, 0xC9])
BLOCKS = [header(0, "loader", len(PROGRAM), 10, len(PROGRAM)), block(255, PROGRAM),
          header(3, "code", len(CODE), 32768, 32768), block(255, CODE)]


def tap(blocks):
    return b"".join(bytes([len(b) & 255, len(b) >> 8]) + b for b in blocks)


def tzx(blocks, extra=b""):
    text = b"made by loading.py"
    out = b"ZXTape!\x1a" + bytes([1, 20])
    out += bytes([0x30, len(text)]) + text                       # text
    out += bytes([0x32]) + (3 + len(text)).to_bytes(2, "little") + bytes([1, 0, len(text)]) + text  # archive info
    out += bytes([0x33, 1, 0, 1, 0])                              # hardware: a 48K
    out += bytes([0x35]) + b"custom info     " + (4).to_bytes(4, "little") + b"abcd"
    out += bytes([0x21, 5]) + b"group"
    for b in blocks:
        out += bytes([0x10]) + (1000).to_bytes(2, "little") + len(b).to_bytes(2, "little") + b
        out += bytes([0x20, 100, 0])                              # pause
    out += bytes([0x22, 0x31, 5, 4]) + b"done" + bytes([0x2A, 0, 0, 0, 0, 0x2B, 1, 0, 0, 0, 1])
    out += bytes([0x5A]) + b"XTape!\x1a" + bytes([1, 20])          # glue, after joining files
    return out + extra


FORTH = r"""INCLUDE emu/zx/load.fs
ALSO Z80 ALSO SPECTRUM DECIMAL
: FRAMES-RUN ( n -- ) 0 ?DO FRAME LOOP ;
: DOWN ( row bit -- ) 1 SWAP LSHIFT INVERT SWAP KEY-ROWS + DUP C@ ROT AND SWAP C! ;
: UP ( row bit -- ) 1 SWAP LSHIFT SWAP KEY-ROWS + DUP C@ ROT OR SWAP C! ;
: PRESS ( row bit -- ) 2DUP DOWN 3 FRAMES-RUN UP 10 FRAMES-RUN ; \ down for 3 pictures, up for 10: the ROM
\ takes the same key again only some pictures after it went up
: QUOTE ( -- ) 7 1 DOWN 5 0 PRESS 7 1 UP ; \ SYMBOL SHIFT with P
: TYPE-LOAD ( -- ) 150 FRAMES-RUN 6 3 PRESS QUOTE QUOTE 6 0 PRESS ; \ J is LOAD, then "", ENTER
: RESULT ( -- ) 300 FRAMES-RUN ." mark " MEMORY $9000 + C@ . ." blocks " BLOCK# @ . BLOCKS# @ . CR ;
: MENU-LOAD ( -- ) 100 FRAMES-RUN 6 0 PRESS ; \ the 128K: ENTER on Tape Loader, chosen at first
: TRY ( c-addr u -- ) ['] LOAD-FILE CATCH DUP IF NIP NIP THEN ." error " . CR ;
"""


def main():
    sigma = sys.argv[1]
    with tempfile.TemporaryDirectory() as tmp:
        files = {
            "game.tap": tap(BLOCKS),
            "GAME.TZX": tzx(BLOCKS),
            "cut.tap": tap(BLOCKS)[:-3],
            "turbo.tzx": tzx(BLOCKS, bytes([0x11]) + bytes(20)),
            "cut.tzx": tzx(BLOCKS)[:-4],
            "version.tzx": b"ZXTape!\x1a" + bytes([2, 0]),
            "game.bin": b"",
        }
        for name, data in files.items():
            with open(os.path.join(tmp, name), "wb") as f:
                f.write(data)
        p = lambda n: os.path.join(tmp, n)
        script = [FORTH]
        for name in ["game.tap", "GAME.TZX"]:
            script.append(f'S" {p(name)}" LOAD-FILE TYPE-LOAD RESULT')
        for name in ["game.tap", "GAME.TZX"]:
            script.append(f'128K S" {p(name)}" LOAD-FILE MENU-LOAD RESULT 48K')
        for name in ["cut.tap", "turbo.tzx", "cut.tzx", "version.tzx", "game.bin"]:
            script.append(f'S" {p(name)}" TRY')
        script.append("BYE")
        fs = p("run.fs")
        with open(fs, "w") as f:
            f.write("\n".join(script) + "\n")
        out = subprocess.run([sigma, fs], capture_output=True, text=True, timeout=600).stdout
        got = [x.split() for x in out.splitlines() if x.strip() and not x.startswith("WARNING")]
        want = [["mark", "42", "blocks", "4", "4"]] * 4 + [["error", "-4594"]] * 4 + [["error", "-4595"]]
        failures = 0
        names = ["game.tap", "GAME.TZX", "128K game.tap", "128K GAME.TZX", "cut.tap", "turbo.tzx", "cut.tzx", "version.tzx", "game.bin"]
        for i, name in enumerate(names):
            line = got[i] if i < len(got) else ["(nothing)"]
            if line != want[i]:
                failures += 1
                print("FAIL", name, " ".join(line), "expected", " ".join(want[i]))
        if len(got) != len(want):
            print(out[-2000:])
            failures += 1
        print(f"{len(want)} checks, {failures} failed")
        sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
