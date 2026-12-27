"""MOUSE-CAPTURE in a real window (Issue #15): python verify-windows-mouse-capture.py SIGMA

Moves the desktop's own mouse and clicks in the window for about 15 seconds: leave the
mouse and the keyboard alone meanwhile. It starts when they were not used for 8 seconds,
and gives up (exit code 2) when that does not come within 50 seconds, or when a hand moved
the mouse meanwhile. Only the Sigma process it started is stopped.
"""
import ctypes
from ctypes import wintypes
from pathlib import Path
import re
import subprocess
import sys
import threading
import time

user = ctypes.WinDLL('user32', use_last_error=True)
user.SetProcessDpiAwarenessContext.argtypes = [ctypes.c_void_p]
user.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
user.WindowFromPoint.argtypes = [wintypes.POINT]
user.WindowFromPoint.restype = wintypes.HWND
user.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
user.mouse_event.argtypes = [wintypes.DWORD, ctypes.c_long, ctypes.c_long, wintypes.DWORD, ctypes.c_size_t]
MOVE, DOWN, UP = 1, 2, 4


class CursorInfo(ctypes.Structure):
    _fields_ = [('size', wintypes.DWORD), ('flags', wintypes.DWORD), ('cursor', wintypes.HANDLE), ('at', wintypes.POINT)]


def cursor():
    info = CursorInfo(ctypes.sizeof(CursorInfo))
    assert user.GetCursorInfo(ctypes.byref(info))
    return (info.at.x, info.at.y), bool(info.cursor)


def clip():
    area = wintypes.RECT()
    user.GetClipCursor(ctypes.byref(area))
    return area.left, area.top, area.right, area.bottom


def move(dx, dy=0, times=1):
    for _ in range(times):
        user.mouse_event(MOVE, dx, dy, 0, 0)
        time.sleep(0.01)


class Sigma:
    def __init__(self, exe):
        program = Path(__file__).with_name('check-mouse-capture.fs').as_posix()
        self.lines, self.seen = [], 0
        self.process = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        threading.Thread(target=self.read, daemon=True).start()
        self.process.stdin.write('CREATE CAPTURE-BY-PROGRAM\nINCLUDE %s\nCHECK-CAPTURE\n' % program)
        self.process.stdin.flush()

    def read(self):
        for line in self.process.stdout:
            self.lines.append(line.strip())

    def wait(self, pattern, seconds=5):
        """The first line from the last one found on that has the pattern."""
        end = time.time() + seconds
        while time.time() < end:
            for index in range(self.seen, len(self.lines)):
                found = re.search(pattern, self.lines[index])
                if found:
                    self.seen = index + 1
                    return found
            time.sleep(0.01)
        raise AssertionError('no "%s" in %r' % (pattern, self.lines[self.seen:]))

    def wait_both(self, one, other):
        """Both lines from the last one found on, whichever is first."""
        start = self.seen
        self.wait(one)
        after, self.seen = self.seen, start
        self.wait(other)
        self.seen = max(self.seen, after)

    def window(self):
        found = []

        @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
        def each(handle, _):
            owner = wintypes.DWORD()
            user.GetWindowThreadProcessId(wintypes.HWND(handle), ctypes.byref(owner))
            name = ctypes.create_unicode_buffer(64)
            user.GetClassNameW(wintypes.HWND(handle), name, 64)
            if owner.value == self.process.pid and name.value == 'SigmaGraphicsWindow':
                found.append(handle)
            return True
        end = time.time() + 10
        while not found and time.time() < end:
            user.EnumWindows(each, 0)
            time.sleep(0.05)
        assert found, self.lines
        return wintypes.HWND(found[0])

    def key(self, handle, character):
        user.PostMessageW(handle, 0x102, ord(character), 1)

    def way(self, handle):
        time.sleep(0.1)
        self.key(handle, 'p')
        found = self.wait(r'way (-?\d+) (-?\d+) mouse (-?\d+) (-?\d+)')
        return [int(value) for value in found.groups()]


class LastInput(ctypes.Structure):
    _fields_ = [('size', wintypes.UINT), ('time', wintypes.DWORD)]


def wait_idle(seconds=8, limit=50):
    kernel = ctypes.WinDLL('kernel32')
    kernel.GetTickCount.restype = wintypes.DWORD
    end = time.time() + limit
    while time.time() < end:
        info = LastInput(ctypes.sizeof(LastInput))
        user.GetLastInputInfo(ctypes.byref(info))
        if (kernel.GetTickCount() - info.time) & 0xFFFFFFFF >= seconds * 1000:
            return True
        time.sleep(0.2)
    return False


class HandMoves(threading.Thread):
    """Counts the mouse events that no program made: with one of them a result tells nothing."""

    class Event(ctypes.Structure):
        _fields_ = [('at', wintypes.POINT), ('data', wintypes.DWORD), ('flags', wintypes.DWORD),
                    ('time', wintypes.DWORD), ('extra', ctypes.c_void_p)]

    def __init__(self):
        super().__init__(daemon=True)
        self.count = 0
        self.ready = threading.Event()
        self.start()
        assert self.ready.wait(5) and self.hook, 'the mouse cannot be watched'

    def run(self):
        kind = ctypes.WINFUNCTYPE(ctypes.c_ssize_t, ctypes.c_int, wintypes.WPARAM, wintypes.LPARAM)
        dll = ctypes.WinDLL('user32')
        dll.SetWindowsHookExW.argtypes = (ctypes.c_int, kind, wintypes.HINSTANCE, wintypes.DWORD)
        dll.SetWindowsHookExW.restype = ctypes.c_void_p
        dll.CallNextHookEx.argtypes = (ctypes.c_void_p, ctypes.c_int, wintypes.WPARAM, wintypes.LPARAM)
        dll.CallNextHookEx.restype = ctypes.c_ssize_t

        def seen(code, message, event):
            if code >= 0 and not self.Event.from_address(event).flags & 1:  # LLMHF_INJECTED
                self.count += 1
            return dll.CallNextHookEx(None, code, message, event)
        self.callback = kind(seen)
        self.hook = dll.SetWindowsHookExW(14, self.callback, None, 0)  # WH_MOUSE_LL
        self.ready.set()
        message = wintypes.MSG()
        while dll.GetMessageW(ctypes.byref(message), None, 0, 0) > 0:
            pass


def client(handle):
    area, origin = wintypes.RECT(), wintypes.POINT(0, 0)
    user.GetClientRect(handle, ctypes.byref(area))
    user.ClientToScreen(handle, ctypes.byref(origin))
    return origin.x, origin.y, area.right, area.bottom


def click(handle, up=True):
    """Clicks a quarter into the window, when nothing covers it there; gives the place."""
    x, y, w, h = client(handle)
    at = (x + w // 4, y + h // 4)
    user.SetCursorPos(*at)
    time.sleep(0.1)
    assert user.WindowFromPoint(wintypes.POINT(*at)) == handle.value, 'another window covers the place to click'
    user.mouse_event(DOWN, 0, 0, 0, 0)
    if up:
        user.mouse_event(UP, 0, 0, 0, 0)
    return at


def main():
    if not wait_idle():
        print('SKIPPED: the mouse or the keyboard is in use')
        sys.exit(2)
    hand = HandMoves()
    try:
        check()
    except AssertionError:
        if not hand.count:
            print('no mouse event came from a hand')
            raise
    if hand.count:
        print('INVALID: %d mouse events came from a hand meanwhile' % hand.count)
        sys.exit(2)
    print('PASS')


def check():
    sigma = Sigma(str(Path(sys.argv[1]).resolve()))
    start = cursor()[0]
    held = False
    try:
        handle = sigma.window()
        time.sleep(0.3)
        user.SetWindowPos(handle, wintypes.HWND(-1), 0, 0, 0, 0, 0x13)  # topmost, for the click
        free = clip()
        at = click(handle)
        sigma.wait('capture 1')
        sigma.wait('kind 2')
        time.sleep(0.2)
        x, y, w, h = client(handle)
        place, shown = cursor()
        assert not shown, 'the cursor shows'
        assert x <= place[0] < x + w and y <= place[1] < y + h, place
        assert clip() != free
        _, _, mouse_x, mouse_y = sigma.way(handle)
        assert abs(mouse_x - 80) <= 1 and abs(mouse_y - 50) <= 1, (mouse_x, mouse_y)

        # One way, for much more than the window is wide: each part of it moves as far.
        parts = []
        for _ in range(4):
            move(30, times=30)
            dx, dy, *still = sigma.way(handle)
            parts.append(dx)
            assert dy == 0 and still == [mouse_x, mouse_y], (dy, still)
        assert min(parts) > 160 and sum(parts) > 640, parts
        # Even steps: a part of them lost or counted twice shows.
        assert max(parts) - min(parts) <= max(parts) // 30, parts
        print('one way, image pixels in four equal parts:', parts)
        # Slow moves are not lost to rounding: 60 single steps and back.
        move(1, 0, 60)
        slow = sigma.way(handle)[0]
        move(-1, 0, 60)
        back = sigma.way(handle)[0]
        assert slow > 0 and abs(slow + back) <= max(1, slow // 10), (slow, back)
        print('60 slow steps and back:', slow, back)

        # Moved right, pressed, moved down, released: in that order.
        move(20, times=5)
        user.mouse_event(DOWN, 0, 0, 0, 0)
        held = True
        move(0, 20, times=5)
        user.mouse_event(UP, 0, 0, 0, 0)
        held = False
        event = r'event way (-?\d+) (-?\d+) kind %d button 1'
        right, down = map(int, sigma.wait(event % 1).groups())
        assert right > 0 and down == 0, (right, down)
        after = tuple(map(int, sigma.wait(event % 2).groups()))
        assert after[0] == right and after[1] > 0, (right, after)
        print('way at the press and at the release:', (right, down), after)
        # All at once, so that one reading has the moves and the button's changes together.
        sigma.way(handle)
        for flags, dx, dy in ((MOVE, 40, 0), (DOWN, 0, 0), (MOVE, 0, 40), (UP, 0, 0)):
            user.mouse_event(flags, dx, dy, 0, 0)
        first = tuple(map(int, sigma.wait(event % 1).groups()))
        second = tuple(map(int, sigma.wait(event % 2).groups()))
        assert first[0] > 0 and first[1] == 0 and second[0] == first[0] and second[1] > 0, (first, second)
        print('the same at once:', first, second)

        # Clicks together with moves that have the cursor put back: Windows may take it back
        # to where it was, which must not count as a move.
        sigma.way(handle)
        ways = []
        for turn in range(24):
            step = 20 if turn % 2 == 0 else -20
            for flags, dx, dy in ((MOVE, step, 0), (DOWN, 0, 0), (MOVE, 0, step), (UP, 0, 0)):
                user.mouse_event(flags, dx, dy, 0, 0)
            ways.append([abs(value) for value in sigma.way(handle)[:2]])
        for each in zip(*ways):
            assert min(each) > 0 and max(each) - min(each) <= 4, ways
        print('24 clicks while moving, the least and the most:', min(ways), max(ways))
        sigma.seen = len(sigma.lines)

        # A held button and the mouse are let go when the window loses the focus.
        user.mouse_event(DOWN, 0, 0, 0, 0)
        held = True
        sigma.wait('kind 1')
        user.ShowWindow(handle, 6)
        # The program may read that the capture ended before the release is queued.
        sigma.wait_both('kind 2', 'capture 0')
        user.mouse_event(UP, 0, 0, 0, 0)
        held = False
        assert clip() == free and cursor()[0] == at, (clip(), cursor(), at)
        user.ShowWindow(handle, 9)
        user.SetForegroundWindow(handle)
        time.sleep(0.5)
        assert 'capture 1' not in sigma.lines[sigma.seen:] and clip() == free
        print('focus lost: released, cursor back, not taken again')

        # The program lets it go, and then ends with an error while it has it.
        at = click(handle)
        sigma.wait('capture 1')
        sigma.key(handle, 'r')
        sigma.wait('capture 0')
        time.sleep(0.1)
        assert clip() == free and cursor() == (at, True), (clip(), cursor(), at)
        at = click(handle)
        sigma.wait('capture 1')
        move(20, times=5)
        sigma.key(handle, 'x')
        time.sleep(0.5)
        assert sigma.process.poll() is None, sigma.lines[-5:]
        assert clip() == free and cursor() == (at, True), (clip(), cursor(), at)
        print('let go by the program, and after an error: cursor back')
    finally:
        if held:
            user.mouse_event(UP, 0, 0, 0, 0)
        if sys.exc_info()[0]:
            print('all lines:', sigma.lines)
        sigma.process.kill()
        sigma.process.wait()
        user.SetCursorPos(*start)


if __name__ == '__main__':
    main()
