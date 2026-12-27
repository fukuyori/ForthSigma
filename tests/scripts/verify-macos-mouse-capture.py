#!/usr/bin/env python3
"""MOUSE-CAPTURE in a real window on macOS (Issue #15): python3 verify-macos-mouse-capture.py SIGMA

Moves the desktop's own mouse and clicks in the window for about 20 seconds: leave the
mouse and the keyboard alone meanwhile. It starts when they were not used for 8 seconds,
and gives up (exit code 2) when that does not come within 50 seconds, or when the program
that runs it may not post events (Privacy & Security, Accessibility); it changes no
setting. Moves are posted to the HID system as relative ones, as a mouse's own are. Only
the Sigma processes it started are stopped, and the program in front before comes back.
"""
import ctypes
from ctypes import c_double, c_int32, c_uint32, c_void_p
from pathlib import Path
import re
import signal
import subprocess
import sys
import threading
import time
import os

cg = ctypes.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices')
io = ctypes.CDLL('/System/Library/Frameworks/IOKit.framework/IOKit')


class Point(ctypes.Structure):
    _fields_ = [('x', c_double), ('y', c_double)]


class Rect(ctypes.Structure):
    _fields_ = [('x', c_double), ('y', c_double), ('w', c_double), ('h', c_double)]


class ShortPoint(ctypes.Structure):
    _fields_ = [('x', ctypes.c_int16), ('y', ctypes.c_int16)]


def declare(library, name, result, *arguments):
    function = getattr(library, name)
    function.restype, function.argtypes = result, arguments
    return function


release = declare(cg, 'CFRelease', None, c_void_p)
event_create = declare(cg, 'CGEventCreate', c_void_p, c_void_p)
event_location = declare(cg, 'CGEventGetLocation', Point, c_void_p)
key_event = declare(cg, 'CGEventCreateKeyboardEvent', c_void_p, c_void_p, ctypes.c_uint16, ctypes.c_bool)
post_to = declare(cg, 'CGEventPostToPid', None, ctypes.c_int, c_void_p)
warp = declare(cg, 'CGWarpMouseCursorPosition', c_int32, Point)
visible = declare(cg, 'CGCursorIsVisible', c_uint32)
may_post = declare(cg, 'CGPreflightPostEventAccess', ctypes.c_bool)
idle = declare(cg, 'CGEventSourceSecondsSinceLastEventType', c_double, c_int32, c_uint32)
window_list = declare(cg, 'CGWindowListCopyWindowInfo', c_void_p, c_uint32, c_uint32)
array_count = declare(cg, 'CFArrayGetCount', ctypes.c_long, c_void_p)
array_at = declare(cg, 'CFArrayGetValueAtIndex', c_void_p, c_void_p, ctypes.c_long)
lookup = declare(cg, 'CFDictionaryGetValue', c_void_p, c_void_p, c_void_p)
number = declare(cg, 'CFNumberGetValue', ctypes.c_bool, c_void_p, ctypes.c_long, c_void_p)
rect_of = declare(cg, 'CGRectMakeWithDictionaryRepresentation', ctypes.c_bool, c_void_p, c_void_p)
string = declare(cg, 'CFStringCreateWithCString', c_void_p, c_void_p, ctypes.c_char_p, c_uint32)
application = declare(cg, 'AXUIElementCreateApplication', c_void_p, ctypes.c_int)
set_attribute = declare(cg, 'AXUIElementSetAttributeValue', c_int32, c_void_p, c_void_p, c_void_p)
copy_attribute = declare(cg, 'AXUIElementCopyAttributeValue', c_int32, c_void_p, c_void_p, c_void_p)
TRUE, FALSE = (c_void_p.in_dll(cg, name).value for name in ('kCFBooleanTrue', 'kCFBooleanFalse'))
matching = declare(io, 'IOServiceMatching', c_void_p, ctypes.c_char_p)
service = declare(io, 'IOServiceGetMatchingService', c_uint32, c_uint32, c_void_p)
io_open = declare(io, 'IOServiceOpen', c_int32, c_uint32, c_uint32, c_uint32, c_void_p)
hid_post = declare(io, 'IOHIDPostEvent', c_int32, c_uint32, c_uint32, ShortPoint, c_void_p, c_uint32, c_uint32, c_uint32)
hid = c_uint32()
DOWN, UP = 1, 2
held = False
# F5, F6 and F7: an input method would take the letters.
KEYS = {'p': 96, 'r': 97, 'x': 98}


def cf(text):
    return string(None, text.encode(), 0x08000100)


def cursor():
    event = event_create(None)
    at = event_location(event)
    release(event)
    return at.x, at.y


def move(dx, dy=0, times=1):
    for _ in range(times):
        data = (c_int32 * 64)(dx, dy)
        # A move, or a drag with the left button; relative to where the cursor is.
        assert hid_post(hid, 6 if held else 5, ShortPoint(0, 0), data, 2, 0, 4) == 0
        time.sleep(0.004)


def go(at):
    """Moves the cursor to a place as a mouse does, not at one jump at its end."""
    here = cursor()
    move(round(at[0] - here[0]) - 5, round(at[1] - here[1]))
    move(1, 0, 5)
    time.sleep(0.05)
    assert near(cursor(), at), (cursor(), at)


def button(kind):
    global held
    # The same way as the moves: posted as a CGEvent, a move sent after it can overtake it.
    data = (c_int32 * 64)()
    assert hid_post(hid, kind, ShortPoint(*map(int, cursor())), data, 2, 0, 0) == 0
    held = kind == DOWN


def windows():
    """The windows on the screen from the front: owner's pid, layer, place."""
    listed, found = window_list(1 | 16, 0), []
    names = [cf(name) for name in ('kCGWindowOwnerPID', 'kCGWindowLayer', 'kCGWindowBounds')]
    for index in range(array_count(listed)):
        each = array_at(listed, index)
        pid, layer, place = c_int32(), c_int32(), Rect()
        number(lookup(each, names[0]), 3, ctypes.byref(pid))
        number(lookup(each, names[1]), 3, ctypes.byref(layer))
        rect_of(lookup(each, names[2]), ctypes.byref(place))
        found.append((pid.value, layer.value, place))
    release(listed)
    return found


def to_front(pid):
    return set_attribute(application(pid), cf('AXFrontmost'), TRUE)


def main_window(pid):
    window = c_void_p()
    assert copy_attribute(application(pid), cf('AXMainWindow'), ctypes.byref(window)) == 0
    return window


def minimize(window, on):
    assert set_attribute(window, cf('AXMinimized'), TRUE if on else FALSE) == 0


def near(a, b):
    return abs(a[0] - b[0]) <= 1 and abs(a[1] - b[1]) <= 1


class Sigma:
    def __init__(self, exe):
        program = Path(__file__).with_name('check-mouse-capture.fs').as_posix()
        self.lines, self.seen, self.window = [], 0, None
        self.process = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        threading.Thread(target=self.read, daemon=True).start()
        self.say('CREATE CAPTURE-BY-PROGRAM\nINCLUDE %s\nCHECK-CAPTURE' % program)

    def say(self, text):
        self.process.stdin.write(text + '\n')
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

    def open(self):
        """Waits for the window, which is of a process of its own, and brings it to the front."""
        end = time.time() + 10
        while time.time() < end:
            children = subprocess.run(['pgrep', '-P', str(self.process.pid)], capture_output=True, text=True).stdout.split()
            for pid, layer, _ in windows():
                if str(pid) in children and layer == 0:
                    self.window = pid
                    to_front(pid)
                    time.sleep(0.4)
                    return
            time.sleep(0.05)
        raise AssertionError('no window: %r' % self.lines)

    def place(self):
        return next(place for pid, layer, place in windows() if pid == self.window and layer == 0)

    def key(self, character):
        for down in (True, False):
            event = key_event(None, KEYS[character], down)
            post_to(self.window, event)
            release(event)

    def way(self):
        time.sleep(0.08)
        self.key('p')
        return [int(value) for value in self.wait(r'way (-?\d+) (-?\d+) mouse (-?\d+) (-?\d+)').groups()]

    def click(self, up=True):
        """Clicks a quarter into the window, when nothing covers it there; gives the place."""
        area = self.place()
        at = (float(int(area.x + area.w / 4)), float(int(area.y + 32 + (area.h - 32) / 4)))
        top = next(pid for pid, layer, p in windows() if layer < 20 and p.x <= at[0] < p.x + p.w and p.y <= at[1] < p.y + p.h)
        assert top == self.window, 'another window covers the place to click'
        go(at)
        button(DOWN)
        if up:
            button(UP)
        return at

    def free(self, at, still=0.0):
        """The cursor is at the place, shows, and moves; `still`: macOS may hold it so long."""
        time.sleep(0.15)
        assert near(cursor(), at) and visible(), (cursor(), at, visible())
        time.sleep(still)
        move(6, 4)
        time.sleep(0.05)
        assert near(cursor(), (at[0] + 6, at[1] + 4)), 'the mouse does not move the cursor'


def main():
    if not may_post():
        print('SKIPPED: this program may not post events')
        sys.exit(2)
    end = time.time() + 50
    while idle(1, 0xFFFFFFFF) < 8:
        if time.time() > end:
            print('SKIPPED: the mouse or the keyboard is in use')
            sys.exit(2)
        time.sleep(0.2)
    task = c_uint32.in_dll(ctypes.CDLL(None), 'mach_task_self_').value
    assert io_open(service(0, matching(b'IOHIDSystem')), task, 1, ctypes.byref(hid)) == 0
    start, front = cursor(), next(pid for pid, layer, _ in windows() if layer == 0)
    exe = str(Path(sys.argv[1]).resolve())
    sigma = Sigma(exe)
    try:
        sigma.open()
        at = sigma.click()
        # Moves made at once after the capture count too.
        sigma.wait('capture 1')
        move(3, 0, 10)
        sigma.wait('kind 2')
        first = sigma.way()
        area = sigma.place()
        # macOS itself leaves out up to a point where the way turns back.
        pixels = 320 / area.w
        point = pixels + 1
        assert abs(first[0] - 30 * pixels) <= 1 and first[1] == 0, (first, 30 * pixels)
        assert not visible(), 'the cursor shows'
        inside = cursor()
        assert near(inside, at), (inside, at)
        still = first[2:]
        assert abs(still[0] - 80) <= 1 and abs(still[1] - 50) <= 1, still
        print('window', area.w, area.h, 'cursor hidden at', inside, 'MOUSE', still)

        # One way, for much more than the screen is wide: each part of it moves as far.
        parts = []
        for _ in range(4):
            move(30, times=50)
            dx, dy, *here = sigma.way()
            parts.append(dx)
            assert dy == 0 and here == still, (dy, here)
        assert all(abs(part - 1500 * pixels) <= 1 for part in parts), (parts, 1500 * pixels)
        assert cursor() == inside, 'the cursor moved'
        print('one way, 1500 points in each of four parts, image pixels:', parts, 'expected', 1500 * pixels)
        move(1, 0, 60)
        slow = sigma.way()[0]
        move(-1, 0, 60)
        back = sigma.way()[0]
        assert abs(slow - 60 * pixels) <= point and abs(slow + back) <= point, (slow, back)
        print('60 slow steps and back:', slow, back)

        # Moved right, pressed, moved down, released: in that order; slowly and at once.
        event = r'event way (-?\d+) (-?\d+) kind %d button 1'
        for times, step in ((20, 10), (1, 200)):
            sigma.way()
            move(step, 0, times)
            button(DOWN)
            move(0, step, times)
            button(UP)
            press = tuple(map(int, sigma.wait(event % 1).groups()))
            up = tuple(map(int, sigma.wait(event % 2).groups()))
            assert abs(press[0] - 200 * pixels) <= point and press[1] == 0, press
            assert up[0] == press[0] and abs(up[1] - 200 * pixels) <= point, (press, up)
            print('way at the press and at the release:', press, up)

        # A held button and the mouse are let go when the window loses the keyboard.
        button(DOWN)
        sigma.wait('kind 1')
        to_front(front)
        sigma.wait('kind 2')
        sigma.wait('capture 0')
        button(UP)
        sigma.free(at)
        to_front(sigma.window)
        time.sleep(0.5)
        assert 'capture 1' not in sigma.lines[sigma.seen:]
        sigma.free((at[0] + 6, at[1] + 4))
        print('focus lost: released, cursor back, not taken again')

        # Minimized; then let go by the program; then an error while it has the mouse.
        at = sigma.click()
        sigma.wait('capture 1')
        window = main_window(sigma.window)
        minimize(window, True)
        sigma.wait('capture 0')
        sigma.free(at)
        time.sleep(0.6)
        minimize(window, False)
        to_front(sigma.window)
        time.sleep(0.9)
        at = sigma.click()
        sigma.wait('capture 1')
        sigma.key('r')
        sigma.wait('capture 0')
        sigma.free(at)
        at = sigma.click()
        sigma.wait('capture 1')
        move(20, times=5)
        sigma.key('x')
        time.sleep(0.4)
        assert sigma.process.poll() is None, sigma.lines[-5:]
        sigma.free(at)
        print('minimized, let go by the program, and after an error: cursor back')

        # Taken while the cursor is outside: it is put in the window, and that jump is no way
        # moved; so a press reaches the window. A program that does not read for 2 seconds
        # loses no way either, nor its order with the presses (the pipe and the queues).
        sigma.say(': WAY-NOW ( -- ) EVENTS REPORT ;')
        sigma.say('320 200 GFX-INIT DISPLAY-WINDOW SHOW 300 MS EVENTS REPORT TRUE MOUSE-CAPTURE TELL')
        area = sigma.place()
        out = (area.x + area.w + 60, area.y + area.h + 40)
        go(out)
        sigma.say('FALSE MOUSE-CAPTURE TELL EVENTS REPORT TRUE MOUSE-CAPTURE TELL')
        sigma.wait('capture 0')
        sigma.wait('capture 1')
        inside = cursor()
        assert area.x < inside[0] < area.x + area.w and area.y < inside[1] < area.y + area.h, inside
        move(1)
        sigma.say('WAY-NOW')
        jumped = [int(value) for value in sigma.wait(r'way (-?\d+) (-?\d+) mouse').groups()]
        assert abs(jumped[0]) <= 2 * pixels and jumped[1] == 0, jumped
        sigma.say('2000 MS WAY-NOW')
        time.sleep(0.2)
        for _ in range(20):
            move(7, 0, 10)
            button(DOWN)
            move(0, 7, 5)
            button(UP)
        total = [int(value) for value in sigma.wait(r'way (-?\d+) (-?\d+) mouse', 8).groups()]
        assert abs(total[0] - 1400 * pixels) <= point and abs(total[1] - 700 * pixels) <= point, (total, pixels)
        sigma.say('FALSE MOUSE-CAPTURE TELL')
        sigma.wait('capture 0')
        sigma.free(out, 0.4)
        print('taken from outside:', jumped, 'and unread for 2 seconds:', total, 'cursor back outside')

        # The window's process is killed: the system lets the mouse go, and Sigma knows.
        sigma.say('CHECK-CAPTURE')
        time.sleep(0.3)
        at = sigma.click()
        sigma.wait('capture 1')
        assert not visible()
        os.kill(sigma.window, signal.SIGKILL)
        time.sleep(0.4)
        before = cursor()
        move(6, 4)
        time.sleep(0.05)
        assert visible() and near(cursor(), (before[0] + 6, before[1] + 4)), (before, cursor(), visible())
        print('window killed: the cursor shows and moves; Sigma says', sigma.lines[sigma.seen:][:4])
        print('PASS')
    finally:
        if held:
            button(UP)
        sigma.process.kill()
        sigma.process.wait()
        warp(Point(*start))
        to_front(front)


if __name__ == '__main__':
    main()
