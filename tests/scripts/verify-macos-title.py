#!/usr/bin/env python3
"""WINDOW-TITLE in real windows on macOS (tque 3977): python3 verify-macos-title.py SIGMA [WISH ...]

Reads the title of the program's own window, and of the Tk window when wish is found (or
of each WISH given), by the accessibility functions, at each step the program makes. It
does not take the keyboard or the mouse. Takes a few seconds. It gives up (exit code 2)
when the program that runs it may not use those functions (Privacy & Security,
Accessibility); it changes no setting.
"""
import ctypes
from ctypes import c_int32, c_uint32, c_void_p
import shutil
import subprocess
import sys
import time
from macos_display_test_support import stop_group

ax = ctypes.CDLL('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices')


def declare(name, result, *arguments):
    function = getattr(ax, name)
    function.restype, function.argtypes = result, arguments
    return function


release = declare('CFRelease', None, c_void_p)
array_count = declare('CFArrayGetCount', ctypes.c_long, c_void_p)
array_at = declare('CFArrayGetValueAtIndex', c_void_p, c_void_p, ctypes.c_long)
string = declare('CFStringCreateWithCString', c_void_p, c_void_p, ctypes.c_char_p, c_uint32)
characters = declare('CFStringGetCString', ctypes.c_bool, c_void_p, c_void_p, ctypes.c_long, c_uint32)
trusted = declare('AXIsProcessTrusted', ctypes.c_bool)
application = declare('AXUIElementCreateApplication', c_void_p, ctypes.c_int)
set_timeout = declare('AXUIElementSetMessagingTimeout', c_int32, c_void_p, ctypes.c_float)
copy_attribute = declare('AXUIElementCopyAttributeValue', c_int32, c_void_p, c_void_p, c_void_p)
perform = declare('AXUIElementPerformAction', c_int32, c_void_p, c_void_p)
UTF8 = 0x08000100
WINDOWS, TITLE, CLOSE, PRESS = (string(None, name, UTF8) for name in (b'AXWindows', b'AXTitle', b'AXCloseButton', b'AXPress'))
DEFAULT = 'FORTH/Sigma graphics'
SIGNS = '\u984c\u540d {[$x\\ 0x10'
LONG = '\u3042' * 85  # 255 bytes of UTF-8


def attribute(element, name):
    value = c_void_p()
    return value if copy_attribute(element, name, ctypes.byref(value)) == 0 and value.value else None


def titles(process, close=False):
    """The titles of the open windows of the processes Sigma started; `close` presses
    the close button of each."""
    # By the parent: wish has a process group of its own.
    children = subprocess.run(['pgrep', '-P', str(process.pid)], capture_output=True, text=True).stdout.split()
    found = []
    for pid in children:
        program = application(int(pid))
        set_timeout(program, 1.0)
        listed = attribute(program, WINDOWS)
        for index in range(array_count(listed) if listed else 0):
            window = array_at(listed, index)
            title = attribute(window, TITLE)
            buffer = ctypes.create_string_buffer(2000)
            if title:
                characters(title, buffer, len(buffer), UTF8)
                release(title)
            found.append(buffer.value.decode('utf-8'))
            button = attribute(window, CLOSE) if close else None
            if button:
                perform(button, PRESS)
                release(button)
        if listed:
            release(listed)
        release(program)
    return found


def check(sigma, start):
    process = subprocess.Popen([sigma], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, start_new_session=True)
    good = True

    def step(line, wanted, name):
        nonlocal good
        if line is None:
            titles(process, close=True)
        else:
            process.stdin.write((line + '\n').encode('utf-8'))
            process.stdin.flush()
        deadline = time.monotonic() + 8
        seen = None
        while time.monotonic() < deadline:
            seen = titles(process)
            if seen == wanted:
                break
            time.sleep(0.05)
        right = seen == wanted
        good = good and right
        print(f'{"ok  " if right else "FAIL"} {name}: {ascii(seen)[:90]}')
    try:
        step('REQUIRE-GRAPHICS ALSO GRAPHICS 160 100 GFX-INIT ' + start + ' SHOW', [DEFAULT], 'no title asked for')
        step('S" My Game" WINDOW-TITLE', ['My Game'], 'an open window')
        step('S" ' + SIGNS + '" WINDOW-TITLE', [SIGNS], 'Japanese and signs')
        step('WINDOW-CLOSE', [], 'closed')
        step('SHOW', [SIGNS], 'opened again')
        step('WINDOW-CLOSE', [], 'closed again')
        step('S" 007" WINDOW-TITLE', [], 'asked for while closed')
        step('SHOW', ['007'], 'opened with it')
        step('S" ' + LONG + '" WINDOW-TITLE', [LONG], '255 bytes')
        step('WINDOW-CLOSE', [], 'closed with 255 bytes')
        step('SHOW', [LONG], 'opened with 255 bytes')
        step('S" " WINDOW-TITLE', [DEFAULT], 'empty: the default title')
        step(None, [], 'closed by its close button')
        step('S" closed by user" WINDOW-TITLE', [], 'asked for after that')
        step('SHOW', ['closed by user'], 'opened after that')
        output = process.communicate(b'BYE\n', timeout=10)[0].decode('utf-8', 'replace')
        if process.returncode != 0 or 'ERROR' in output:
            good = False
            print('FAIL Sigma ended with', process.returncode, output[-500:])
    except (BrokenPipeError, subprocess.TimeoutExpired) as error:
        good = False
        print('FAIL', type(error).__name__)
    finally:
        stop_group(process)
    return good


def main():
    if not trusted():
        print('SKIPPED: this program may not use the accessibility functions')
        return 2
    sigma = shutil.which(sys.argv[1]) or sys.argv[1]
    print('own window')
    good = check(sigma, 'DISPLAY-WINDOW')
    for wish in sys.argv[2:] or filter(None, [shutil.which('wish')]):
        print('Tk window,', wish)
        good = check(sigma, f'S" {wish}" TCL-PROGRAM DISPLAY-TK') and good
    if len(sys.argv) < 3 and not shutil.which('wish'):
        print('Tk window: not checked, wish is not on PATH')
    print('PASS' if good else 'FAIL')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main())
