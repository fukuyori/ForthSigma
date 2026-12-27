#!/usr/bin/env python3
"""WINDOW-TITLE in real windows on Linux, read from X.

  python3 verify-linux-title.py xvfb SIGMA    a private Xvfb, a plain X server
  python3 verify-linux-title.py gnome SIGMA   a private headless GNOME, XWayland

Reads _NET_WM_NAME and WM_NAME, with their types, of the program's own window and of the
Tk window at each step the program makes, as verify-windows-title.py does on Windows. The
user's desktop is not touched. A few seconds each; exit code 77 when a program it needs is
missing.
"""
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[1] / 'experiments')]
from linux_x11_test_support import OwnedXvfb, require_linux, skip
from linux_x11_probe import Connection

P = struct.pack
DEFAULT = 'FORTH/Sigma graphics'
SIGNS = '\u984c\u540d {[$x\\ 0x10'
LONG = '\u3042' * 85  # 255 bytes of UTF-8
BEYOND = 'A\U0001f600B'  # A character of four bytes.


class X:
    def __init__(self, display):
        self.c = Connection(display)
        self.names = {}

    def ask(self, opcode, detail=0, body=b''):
        self.c.deadline = time.monotonic() + 5
        return self.c.reply(self.c.request(opcode, detail, body))

    def property(self, window, atom):
        """The type's name and the bytes; None without the property."""
        head, value = self.ask(20, 0, P('<IIIII', window, atom, 0, 0, 1024))
        kind, _, count = struct.unpack_from('<III', head, 8)
        if not kind:
            return None
        if kind not in self.names:
            answer, name = self.ask(17, 0, P('<I', kind))
            self.names[kind] = name[:struct.unpack_from('<H', answer, 8)[0]].decode()
        return self.names[kind], value[:count * head[1] // 8]

    def windows(self, kind):
        """The windows shown whose class in WM_CLASS begins with `kind` and that have a title."""
        found, todo = [], [self.c.root]
        while todo:
            window = todo.pop()
            try:
                _, more = self.ask(15, 0, P('<I', window))
                todo += struct.unpack('<%dI' % (len(more) // 4), more)
                owner = self.property(window, 67)
                if owner and owner[1].split(b'\0')[1].startswith(kind) and self.property(window, 39) \
                        and self.ask(3, 0, P('<I', window))[0][26] == 2:
                    found.append(window)
            except RuntimeError:
                continue  # The window went meanwhile.
        return found

    def titles(self, kind):
        net = self.c.atom(b'_NET_WM_NAME')
        result = []
        for window in self.windows(kind):
            try:
                result.append((self.property(window, net), self.property(window, 39)))
            except RuntimeError:
                pass
        return result

    def close_by_user(self, kind):
        """What the window manager's close button sends."""
        for window in self.windows(kind):
            event = P('<BBHII5I', 33, 32, 0, window, self.c.atom(b'WM_PROTOCOLS'),
                      self.c.atom(b'WM_DELETE_WINDOW'), 0, 0, 0, 0)
            self.c.request(25, 0, P('<II', window, 0) + event)
        self.c.deadline = time.monotonic() + 5
        self.c.sync()


def check(x, env, sigma, kind, start):
    process = subprocess.Popen([sigma], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, start_new_session=True)
    own = kind == b'Sigma'
    good = True

    def right(seen, wanted):
        if wanted is None:
            return seen == []
        if len(seen) != 1 or seen[0][0] != ('UTF8_STRING', wanted.encode()):
            return False
        # Tk chooses the type of WM_NAME itself.
        return not own or seen[0][1] == ('STRING' if wanted.isascii() else 'UTF8_STRING', wanted.encode())

    def step(line, wanted, name):
        nonlocal good
        if line is None:
            x.close_by_user(kind)
        else:
            process.stdin.write((line + '\n').encode())
            process.stdin.flush()
        end = time.monotonic() + 5
        while not right(seen := x.titles(kind), wanted) and time.monotonic() < end:
            time.sleep(0.02)
        ok = right(seen, wanted)
        good = good and ok
        shown = [(net and (net[0], net[1].decode(errors='replace')), old and old[0]) for net, old in seen]
        print(f'{"ok  " if ok else "FAIL"} {name}: {ascii(shown)[:110]}', flush=True)

    try:
        step('REQUIRE-GRAPHICS ALSO GRAPHICS 160 100 GFX-INIT ' + start + ' SHOW', DEFAULT, 'no title asked for')
        step('S" My Game" WINDOW-TITLE', 'My Game', 'an open window')
        step('S" ' + SIGNS + '" WINDOW-TITLE', SIGNS, 'Japanese and signs')
        step('WINDOW-CLOSE', None, 'closed')
        step('SHOW', SIGNS, 'opened again')
        step('WINDOW-CLOSE S" 007" WINDOW-TITLE', None, 'asked for while closed')
        step('SHOW', '007', 'opened with it')
        step(None, None, 'closed by the user')
        step('S" After" WINDOW-TITLE 200 MS', None, 'asked for after that')
        time.sleep(0.3)
        step('SHOW', 'After', 'opened with it')
        step('S" ' + LONG + '" WINDOW-TITLE', LONG, '255 bytes')
        if own:  # Tk 8.6 does not write such a character as UTF-8.
            step('S" ' + BEYOND + '" WINDOW-TITLE', BEYOND, 'a character of four bytes')
        step('S" " WINDOW-TITLE', DEFAULT, 'empty: the default title')
    finally:
        try:
            output, _ = process.communicate(b'BYE\n', timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()
            output, _ = process.communicate()
            good = False
            print('FAIL the program did not end')
    if process.returncode != 0:
        good = False
        print('FAIL exit code', process.returncode)
    if not good:
        print(output.decode(errors='replace')[-2000:])
    return good


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ('xvfb', 'gnome'):
        raise SystemExit(__doc__)
    require_linux()
    sigma = os.path.abspath(sys.argv[2])
    if sys.argv[1] == 'xvfb':
        desktop = OwnedXvfb()  # Skips without Xvfb or wish.
        desktop.start()
        env = desktop.environment()
    else:
        for program in ('gnome-shell', 'dbus-run-session', 'gcc', 'Xwayland'):
            if not shutil.which(program):
                skip(program + ' is required')
        try:
            import gi  # noqa: F401
        except ImportError as error:
            skip(str(error))
        from linux_headless_gnome import Gnome
        desktop = Gnome()
        env = desktop.client
    try:
        os.environ.update(DISPLAY=env['DISPLAY'], XAUTHORITY=env['XAUTHORITY'])
        x = X(env['DISPLAY'])
        print('own window')
        good = check(x, env, sigma, b'Sigma', 'DISPLAY-WINDOW')
        if shutil.which('wish'):
            print('Tk window')
            good = check(x, env, sigma, b'Sigma-tk-', 'DISPLAY-TK') and good
        else:
            print('Tk window: not checked, wish is not on PATH')
    finally:
        desktop.close()
    print('PASS' if good else 'FAIL')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main())
