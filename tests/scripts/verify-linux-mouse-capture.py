#!/usr/bin/env python3
"""MOUSE-CAPTURE in a real window on Linux (Issue #15).

  python3 verify-linux-mouse-capture.py gnome SIGMA   a private headless GNOME, XWayland
  python3 verify-linux-mouse-capture.py gnome2 SIGMA  the same with two monitors
  python3 verify-linux-mouse-capture.py xvfb SIGMA    a private Xvfb, a plain X server

Both have a mouse of their own: the user's desktop and mouse are not touched. About 20
seconds each; exit code 77 when a program it needs is missing.
"""
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import threading
import time

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[1] / 'experiments')]
from linux_x11_test_support import OwnedXvfb, require_linux, skip
from linux_x11_probe import Connection

P = struct.pack
LEFT, RIGHT = 1, 3


class X:
    """What the checks ask of the X server, on a connection of their own."""
    def __init__(self, display):
        self.c = Connection(display)
        self.fixes = self.extension(b'XFIXES')
        self.ask(self.fixes, 0, P('<II', 4, 0))
        self.xtest = self.extension(b'XTEST')

    def do(self, opcode, detail=0, body=b''):
        self.c.deadline = time.monotonic() + 5
        return self.c.request(opcode, detail, body)

    def ask(self, opcode, detail=0, body=b''):
        return self.c.reply(self.do(opcode, detail, body))

    def sync(self):
        self.c.deadline = time.monotonic() + 5
        self.c.sync()

    def extension(self, name):
        head, _ = self.ask(98, 0, P('<HH', len(name), 0) + name)
        assert head[8], name
        return head[9]

    def pointer(self):
        return struct.unpack_from('<hh', self.ask(38, 0, P('<I', self.c.root))[0], 16)

    def cursor_shows(self):
        head, pixels = self.ask(self.fixes, 4)
        width, height = struct.unpack_from('<HH', head, 12)
        return any(pixels[:width * height * 4])

    def client(self, window):
        head, _ = self.ask(14, 0, P('<I', window))
        width, height = struct.unpack_from('<HH', head, 16)
        head, _ = self.ask(40, 0, P('<IIhh', window, self.c.root, 0, 0))
        return struct.unpack_from('<hh', head, 12) + (width, height)

    def find(self, pid, seconds=10):
        atom = self.c.atom(b'_NET_WM_PID')
        end = time.time() + seconds
        while time.time() < end:
            todo = [self.c.root]
            while todo:
                window = todo.pop()
                try:
                    _, value = self.ask(20, 0, P('<IIIII', window, atom, 6, 0, 1))
                    if value[:4] == P('<I', pid):
                        return window
                    _, more = self.ask(15, 0, P('<I', window))
                except RuntimeError:
                    continue  # The window went meanwhile.
                todo += struct.unpack('<%dI' % (len(more) // 4), more)
            time.sleep(0.05)
        raise AssertionError('no window of the process')

    def key(self, window, character):
        head, symbols = self.ask(101, 0, bytes((8, 248, 0, 0)))
        code = next(i for i in range(248) if struct.unpack_from('<I', symbols, i * head[1] * 4)[0] == ord(character)) + 8
        for kind in (2, 3):
            event = P('<BBHIIIIhhhhHBB', kind, code, 0, 123, self.c.root, window, 0, 0, 0, 0, 0, 0, 1, 0)
            self.do(25, 0, P('<II', window, kind - 1) + event)
        self.sync()

    def iconify(self, window, atom=b'WM_CHANGE_STATE', value=3):
        event = P('<BBHII5I', 33, 32, 0, window, self.c.atom(atom), value, 0, 0, 0, 0)
        self.do(25, 0, P('<II', self.c.root, 3 << 19) + event)
        self.sync()


class GnomeDesktop:
    xwayland = True

    def __init__(self, monitors=('1280x800',)):
        try:
            from linux_headless_gnome import Gnome
            import gi  # noqa: F401
        except ImportError as error:
            skip(str(error))
        for program in ('gnome-shell', 'dbus-run-session', 'gcc', 'Xwayland', 'xev'):
            if not shutil.which(program):
                skip(program + ' is required')
        self.gnome = Gnome(monitors)
        self.env = self.gnome.client
        os.environ.update(DISPLAY=self.env['DISPLAY'], XAUTHORITY=self.env['XAUTHORITY'])
        self.x = X(self.env['DISPLAY'])

    def move(self, dx, dy=0, times=1):
        self.gnome.move(dx, dy, times, 0.004)

    def button(self, down, button=LEFT):
        self.gnome.button(down, {LEFT: 0x110, RIGHT: 0x111}[button])

    def wheel(self):
        self.gnome.wheel(-1)

    def place(self, x, y):
        self.gnome.at(x, y)

    def focus(self, window):
        pass  # The click gives it.

    def lose_focus(self, window):
        for down in (True, False):
            self.gnome.key(56, down) if down else None
            self.gnome.key(15, down)
            time.sleep(0.05)
        self.gnome.key(56, False)

    def close(self):
        self.gnome.close()


class XvfbDesktop:
    xwayland = False

    def __init__(self):
        self.xvfb = OwnedXvfb()
        self.xvfb.__enter__()
        self.env = self.xvfb.environment()
        self.x = X(self.env['DISPLAY'])

    def fake(self, kind, detail=0, x=0, y=0):
        self.x.do(self.x.xtest, 2, P('<BBHII8xhh8x', kind, detail, 0, 0, 0, x, y))
        self.x.sync()

    def move(self, dx, dy=0, times=1):
        for _ in range(times):
            self.fake(6, 1, dx, dy)
            time.sleep(0.004)

    def button(self, down, button=LEFT):
        self.fake(4 if down else 5, button)

    def wheel(self):
        self.fake(4, 4)
        self.fake(5, 4)

    def place(self, x, y):
        self.fake(6, 0, x, y)

    def focus(self, window):
        self.x.do(42, 0, P('<II', window, 0))
        self.x.sync()

    def lose_focus(self, window):
        self.focus(1)  # PointerRoot: no window of its own has it.

    def close(self):
        self.xvfb.close()


class Sigma:
    def __init__(self, exe, desktop, *first):
        self.desktop, self.lines, self.seen = desktop, [], 0
        self.process = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1, env=desktop.env, start_new_session=True)
        threading.Thread(target=self.read, daemon=True).start()
        self.say(*first)

    def say(self, *lines):
        self.process.stdin.write('\n'.join(lines) + '\n')
        self.process.stdin.flush()

    def read(self):
        for line in self.process.stdout:
            self.lines.append(line.strip())

    def wait(self, pattern, seconds=5):
        end = time.time() + seconds
        while time.time() < end:
            for index in range(self.seen, len(self.lines)):
                found = re.search(pattern, self.lines[index])
                if found:
                    self.seen = index + 1
                    return found
            time.sleep(0.005)
        raise AssertionError('no "%s" in %r' % (pattern, self.lines[self.seen:]))

    def way(self, window):
        time.sleep(0.08)
        self.desktop.x.key(window, 'p')
        return [int(value) for value in self.wait(r'way (-?\d+) (-?\d+) mouse (-?\d+) (-?\d+)').groups()]

    def answer(self, code):
        """What a line of Forth prints between marks."""
        self.say('.( <) %s .( >) CR' % code)
        return self.wait(r'<\s*(.*?)\s*>').group(1)

    def stop(self):
        self.process.kill()
        self.process.wait()


def click(desktop, window, up=True):
    x, y, w, h = desktop.x.client(window)
    at = (x + w // 4, y + h // 4)
    # On a busy machine the window may not be there yet: X tells when the mouse is in it.
    end = time.time() + 5
    while True:
        desktop.place(*at)
        time.sleep(0.05)
        if desktop.x.pointer() == at:
            break
        assert time.time() < end, ('the mouse does not come into the window', desktop.x.pointer(), at)
    desktop.focus(window)
    desktop.button(True)
    if up:
        desktop.button(False)
    return at


def is_back(desktop, at, shown=True):
    """The mouse itself is at `at`: it moves on from there, not only X's idea of it."""
    time.sleep(0.15)
    assert desktop.x.pointer() == at, (desktop.x.pointer(), at)
    assert desktop.x.cursor_shows() == shown
    desktop.move(3, 2)
    time.sleep(0.1)
    assert desktop.x.pointer() == (at[0] + 3, at[1] + 2), (desktop.x.pointer(), at)


def check_program(desktop, exe):
    """check-mouse-capture.fs, as on Windows."""
    program = (HERE / 'check-mouse-capture.fs').as_posix()
    sigma = Sigma(exe, desktop, 'CREATE CAPTURE-BY-PROGRAM', 'INCLUDE ' + program, 'CHECK-CAPTURE')
    try:
        window = desktop.x.find(sigma.process.pid)
        time.sleep(0.5)
        at = click(desktop, window)
        sigma.wait('capture 1')
        sigma.wait('kind 2')
        time.sleep(0.1)
        assert not desktop.x.cursor_shows(), 'the cursor shows'
        _, _, mouse_x, mouse_y = sigma.way(window)
        assert abs(mouse_x - 80) <= 1 and abs(mouse_y - 50) <= 1, (mouse_x, mouse_y)
        x, y, w, h = desktop.x.client(window)
        scale = w / 320

        # One way, for much more than the window is wide.
        parts = []
        for _ in range(4):
            desktop.move(30, times=40)
            dx, dy, *still = sigma.way(window)
            parts.append(dx)
            assert dy == 0 and still == [mouse_x, mouse_y], (dy, still)
            place = desktop.x.pointer()
            assert x <= place[0] < x + w and y <= place[1] < y + h, place
        assert all(abs(part - 1200 / scale) <= 1 for part in parts), parts
        desktop.move(0, -30, times=80)
        up = sigma.way(window)[:2]
        assert up[0] == 0 and abs(up[1] + 2400 / scale) <= 1, up
        print('one way, 4 x 1200 right and 2400 up at scale %g:' % scale, parts, up)
        desktop.move(1, 0, 61)
        slow = sigma.way(window)[0]
        desktop.move(-1, 0, 61)
        back = sigma.way(window)[0]
        assert abs(slow - 61 / scale) <= 1 and abs(slow + back) <= 1, (slow, back)
        print('61 slow steps and back:', slow, back)

        # Moved right, pressed, moved down, released: in that order, also all at once.
        event = r'event way (-?\d+) (-?\d+) kind %d button %s'
        for pause in (0.1, 0):
            sigma.way(window)
            desktop.move(40, times=5)
            time.sleep(pause)
            desktop.button(True)
            desktop.move(0, 40, times=5)
            time.sleep(pause)
            desktop.button(False)
            desktop.wheel()
            press = tuple(map(int, sigma.wait(event % (1, 1)).groups()))
            release = tuple(map(int, sigma.wait(event % (2, 1)).groups()))
            wheel = tuple(map(int, sigma.wait(event % (3, r'-?1')).groups()))
            far = round(200 / scale)
            assert abs(press[0] - far) <= 1 and press[1] == 0, press
            assert release[0] == press[0] and abs(release[1] - far) <= 1 and wheel == release, (press, release, wheel)
        print('way at the press, the release and the wheel:', press, release, wheel)

        # A held button and the mouse are let go when the window loses the focus.
        desktop.button(True)
        sigma.wait('kind 1')
        desktop.move(20, times=3)
        desktop.lose_focus(window)
        sigma.wait('kind 2')
        sigma.wait('capture 0')
        desktop.button(False)
        time.sleep(0.3)
        lost_at = desktop.x.pointer()
        assert lost_at == at, (lost_at, at)
        desktop.move(3, 2)
        time.sleep(0.1)
        if not desktop.xwayland:
            assert desktop.x.pointer() == (at[0] + 3, at[1] + 2), desktop.x.pointer()
        desktop.lose_focus(window) if desktop.xwayland else desktop.focus(window)
        time.sleep(0.4)
        assert 'capture 1' not in sigma.lines[sigma.seen:]
        if desktop.xwayland:
            desktop.move(1, 0)
            time.sleep(0.1)
            # X hears nothing of the mouse in between; it moved on from where it was taken.
            assert desktop.x.pointer() == (at[0] + 4, at[1] + 2), (desktop.x.pointer(), at)
        assert desktop.x.cursor_shows()
        print('focus lost: button released, cursor back, not taken again')

        if desktop.xwayland:
            click(desktop, window)
            sigma.wait('capture 1')
            desktop.x.iconify(window)
            sigma.wait('capture 0')
            desktop.x.iconify(window, b'_NET_ACTIVE_WINDOW', 2)
            time.sleep(0.6)
            assert 'capture 1' not in sigma.lines[sigma.seen:]
            print('minimized: let go')

        at = click(desktop, window)
        sigma.wait('capture 1')
        desktop.move(25, times=30)
        desktop.x.key(window, 'r')
        sigma.wait('capture 0')
        is_back(desktop, at)
        at = click(desktop, window)
        sigma.wait('capture 1')
        desktop.move(20, times=5)
        desktop.x.key(window, 'x')
        time.sleep(0.2)
        assert sigma.process.poll() is None, sigma.lines[-5:]
        is_back(desktop, at)
        print('let go by the program, and after an error: cursor back')
    finally:
        sigma.stop()


def check_words(desktop, exe):
    """The words by themselves, from the terminal."""
    sigma = Sigma(exe, desktop, 'REQUIRE-GRAPHICS ALSO GRAPHICS DECIMAL 0 0 0')
    ask = 'MOUSE-CAPTURE? .'
    take = 'TRUE MOUSE-CAPTURE ' + ask
    leave = 'FALSE MOUSE-CAPTURE ' + ask
    try:
        assert sigma.answer(take) == '0', 'taken without a window'
        sigma.answer('320 200 GFX-INIT DISPLAY-WINDOW SHOW 2000 WINDOW-PAINT-WAIT DROP')
        window = desktop.x.find(sigma.process.pid)
        time.sleep(0.4)
        desktop.focus(window)
        at = click(desktop, window)
        time.sleep(0.1)
        assert sigma.answer(take) == '-1'
        # MOUSE-CURSOR meanwhile does not show it; its last wish counts afterwards.
        sigma.answer('FALSE MOUSE-CURSOR TRUE MOUSE-CURSOR')
        time.sleep(0.05)
        assert not desktop.x.cursor_shows()
        sigma.answer('FALSE MOUSE-CURSOR')
        assert sigma.answer(leave) == '0'
        is_back(desktop, at, shown=False)
        # The mouse is free though its cursor stays hidden: it can leave the window.
        x, y, w, h = desktop.x.client(window)
        desktop.move(-w, 0)
        time.sleep(0.1)
        assert desktop.xwayland or desktop.x.pointer()[0] < max(x, 1)
        desktop.move(w, 0)
        time.sleep(0.1)
        sigma.answer('TRUE MOUSE-CURSOR')

        # Ended while a button is held: its release still comes.
        at = click(desktop, window, up=False)
        time.sleep(0.1)
        assert sigma.answer(take) == '-1'
        desktop.move(20, times=10)
        assert sigma.answer(leave) == '0'
        desktop.move(5)
        time.sleep(0.1)
        assert sigma.answer('MOUSE . 2DROP') == '1'
        desktop.button(False)
        time.sleep(0.1)
        assert sigma.answer('MOUSE . 2DROP') == '0'
        assert desktop.x.pointer() == (at[0] + 5, at[1]), (desktop.x.pointer(), at)

        # Again and again: no way is lost or made up, and the cursor comes back.
        at = click(desktop, window)
        time.sleep(0.1)
        for _ in range(10):
            assert sigma.answer(take) == '-1'
            desktop.move(-37, 21, times=12)
            time.sleep(0.03)
            dx, dy = map(int, sigma.answer('MOUSE-DELTA SWAP . .').split())
            assert abs(dx + 444 * 320 / w) <= 1 and abs(dy - 252 * 320 / w) <= 1, (dx, dy)
            assert sigma.answer(leave) == '0'
            assert desktop.x.pointer() == at
        assert sigma.answer('MOUSE-DELTA SWAP . .') == '0 0'

        # Another size of the window and of the image while captured.
        assert sigma.answer(take) == '-1'
        sigma.answer('400 300 WINDOW-SIZE 40 30 GFX-INIT SHOW 2000 WINDOW-PAINT-WAIT DROP')
        time.sleep(0.5)
        mouse_x, mouse_y = map(int, sigma.answer('MOUSE DROP SWAP . .').split())
        assert 0 <= mouse_x < 40 and 0 <= mouse_y < 30, (mouse_x, mouse_y)
        sigma.answer('MOUSE-DELTA 2DROP')
        desktop.move(20, times=50)
        time.sleep(0.05)
        dx, dy = map(int, sigma.answer('MOUSE-DELTA SWAP . .').split())
        assert sigma.answer(ask) == '-1' and abs(dx - 100) <= 1 and dy == 0, (dx, dy)

        # XWayland cannot take a mouse that is elsewhere, and says so; X can.
        assert sigma.answer(leave) == '0'
        x, y, w, h = desktop.x.client(window)
        desktop.place(x + w + 60, y + h + 60)
        time.sleep(0.1)
        assert sigma.answer(take) == ('0' if desktop.xwayland else '-1')
        if desktop.xwayland:
            desktop.place(x + 30, y + 30)
            time.sleep(0.1)
            assert sigma.answer(take) == '-1'

        # The window closed by the program, and captured when the program ends.
        assert sigma.answer('WINDOW-CLOSE ' + ask) == '0'
        assert sigma.answer(take) == '0'
        sigma.answer('SHOW 2000 WINDOW-PAINT-WAIT DROP')
        window = desktop.x.find(sigma.process.pid)
        time.sleep(0.4)
        desktop.focus(window)
        at = click(desktop, window)
        time.sleep(0.1)
        assert sigma.answer(take) == '-1'
        desktop.move(20, times=10)
        sigma.say('BYE')
        assert sigma.process.wait(5) == 0
        time.sleep(0.2)
        assert desktop.x.pointer() == at and desktop.x.cursor_shows()
        print('words: no window, MOUSE-CURSOR, held button, 10 times, other sizes, close, BYE')
    finally:
        sigma.stop()


def main():
    require_linux()
    kinds = {'gnome': GnomeDesktop, 'gnome2': lambda: GnomeDesktop(('1280x800', '1024x768')), 'xvfb': XvfbDesktop}
    if len(sys.argv) != 3 or sys.argv[1] not in kinds:
        sys.exit(__doc__)
    exe = str(Path(sys.argv[2]).resolve())
    desktop = kinds[sys.argv[1]]()
    other = None
    try:
        if desktop.xwayland:
            other = subprocess.Popen(['xev', '-geometry', '60x60'], env=desktop.env, stdout=subprocess.DEVNULL)
            time.sleep(0.5)
        check_program(desktop, exe)
        check_words(desktop, exe)
        print('PASS', sys.argv[1])
    finally:
        if other:
            other.kill()
            other.wait()
        desktop.close()


if __name__ == '__main__':
    main()
