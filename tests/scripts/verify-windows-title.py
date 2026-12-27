"""WINDOW-TITLE in real windows on Windows: python tests/scripts/verify-windows-title.py <sigma.exe>

Reads the title bar's text of the program's own window, and of the Tk window when wish is
found, by GetWindowTextW, at each step the program makes. It does not take the keyboard or
the mouse. Takes a few seconds.
"""
import ctypes
import os
import shutil
import subprocess
import sys
import time
from ctypes import wintypes

user32 = ctypes.WinDLL('user32', use_last_error=True)
ENUM = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
user32.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
user32.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, wintypes.WPARAM, wintypes.LPARAM]
user32.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
DEFAULT = 'FORTH/Sigma graphics'
LONG = '\u3042' * 85  # 255 bytes of UTF-8


def text(call, handle):
    buffer = ctypes.create_unicode_buffer(600)
    call(handle, buffer, 600)
    return buffer.value


def windows(kind):
    found = []

    def visit(handle, _):
        if user32.IsWindowVisible(handle) and text(user32.GetClassNameW, handle) == kind:
            found.append(handle)
        return True
    user32.EnumWindows(ENUM(visit), 0)
    return found


def check(sigma, kind, start):
    before = set(windows(kind))
    process = subprocess.Popen([sigma], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    good = True

    def step(line, wanted, name):
        nonlocal good
        if line is None:  # What the close button sends.
            for handle in windows(kind):
                if handle not in before:
                    user32.PostMessageW(handle, 0x0010, 0, 0)
        else:
            process.stdin.write((line + '\n').encode('utf-8'))
            process.stdin.flush()
        deadline = time.monotonic() + 8
        seen = None
        while time.monotonic() < deadline:
            mine = [handle for handle in windows(kind) if handle not in before]
            seen = [text(user32.GetWindowTextW, handle) for handle in mine]
            if seen == wanted:
                break
            time.sleep(0.05)
        right = seen == wanted
        good = good and right
        print(f'{"ok  " if right else "FAIL"} {name}: {ascii(seen)[:90]}')
    try:
        step('REQUIRE-GRAPHICS ALSO GRAPHICS 160 100 GFX-INIT ' + start + ' SHOW', [DEFAULT], 'no title asked for')
        step('S" My Game" WINDOW-TITLE', ['My Game'], 'an open window')
        step('S" \u984c\u540d {[$x\\ 0x10" WINDOW-TITLE', ['\u984c\u540d {[$x\\ 0x10'], 'Japanese and signs')
        step('WINDOW-CLOSE', [], 'closed')
        step('SHOW', ['\u984c\u540d {[$x\\ 0x10'], 'opened again')
        step('WINDOW-CLOSE S" 007" WINDOW-TITLE', [], 'asked for while closed')
        step('SHOW', ['007'], 'opened with it')
        step(None, [], 'closed by the user')
        step('S" After" WINDOW-TITLE', [], 'asked for after that')
        time.sleep(0.3)
        step('SHOW', ['After'], 'opened with it')
        step('S" 007" WINDOW-TITLE', ['007'], 'an open window again')
        if kind == 'TkTopLevel':
            step('S" wm title . other" TCL-EVAL 2DROP SHOW', ['other'], 'given by a script, and SHOW')
            step('S" 007" WINDOW-TITLE', ['007'], 'the same title asked for again')
        step('S" ' + LONG + '" WINDOW-TITLE', [LONG], '255 bytes')
        step('S" " WINDOW-TITLE', [DEFAULT], 'empty: the default title')
    finally:
        try:
            output = process.communicate(b'BYE\n', timeout=10)[0].decode('utf-8', 'replace')
            if process.returncode != 0 or 'ERROR' in output:
                good = False
                print('FAIL the program ended with', process.returncode, ascii(output[-300:]))
        except subprocess.TimeoutExpired:
            process.kill()
            good = False
            print('FAIL the program did not end')
    return good


def main():
    sigma = os.path.abspath(sys.argv[1])
    print('own window')
    good = check(sigma, 'SigmaGraphicsWindow', 'DISPLAY-WINDOW')
    if shutil.which('wish') or shutil.which('wish86t') or shutil.which('wish90'):
        print('Tk window')
        good = check(sigma, 'TkTopLevel', 'DISPLAY-TK') and good
    else:
        print('Tk window: not checked, wish is not on PATH')
    print('PASS' if good else 'FAIL')
    return 0 if good else 1


if __name__ == '__main__':
    sys.exit(main())
