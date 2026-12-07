"""Start the emulator from the command line in a virtual display and play with real key events.

Linux only; needs Xvfb, libX11 and libXtst. No sound is heard: the audio device is hidden.
Usage, from the repository root:
  python3 emu/arduboy/tools/check-play.py SIGMA emu/arduboy/arduboy.fs
  python3 emu/arduboy/tools/check-play.py SAVED-EXECUTABLE
"""
import ctypes, os, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path

command = [os.path.abspath(sys.argv[1])] + sys.argv[2:]
if 'CHECK_PLAY_INNER' not in os.environ:
    os.environ['CHECK_PLAY_INNER'] = '1'
    sys.exit(subprocess.run(['xvfb-run', '-a', '-s', '-screen 0 800x600x24', sys.executable, __file__] + sys.argv[1:]).returncode)

work = Path(tempfile.mkdtemp(prefix='arduboy-play-'))
env = dict(os.environ, PULSE_SERVER='unix:/nonexistent', ALSA_CONFIG_PATH='/nonexistent', XDG_RUNTIME_DIR=str(work))
env.pop('WAYLAND_DISPLAY', None)


def hex_file(name, words):
    data = [b for w in words for b in (w & 255, w >> 8)]
    lines = []
    for at in range(0, len(data), 16):
        row = data[at:at + 16]
        record = [len(row), at >> 8, at & 255, 0] + row
        lines.append(':' + ''.join('%02X' % b for b in record + [-sum(record) & 255]))
    (work / name).write_text('\n'.join(lines + [':00000001FF', '']))
    return work / name


# Each press of A (PE6 low) adds one to EEPROM byte 5. The pull-up is enabled first.
game = hex_file('ゲーム 1.hex', [
    0xE400, 0xB90E,          # ldi r16,0x40 / out PORTE,r16
    0xE005, 0xBD01,          # ldi r16,5 / out EEARL,r16
    0x9966, 0xCFFE,          # wait: sbic PINE,6 / rjmp wait
    0x9AF8, 0xB500,          # sbi EECR,EERE / in r16,EEDR
    0x9503, 0xBD00,          # inc r16 / out EEDR,r16
    0x9AFA, 0x9AF9,          # sbi EECR,EEMPE / sbi EECR,EEPE
    0x9B66, 0xCFFE,          # held: sbis PINE,6 / rjmp held
    0x99F9, 0xCFFE,          # busy: sbic EECR,EEPE / rjmp busy
    0xCFF3])                 # rjmp wait
broken = hex_file('broken.hex', [0xFFFF])
# Writes 0x5A to EEPROM byte 5, waits for it, then runs into an unsupported opcode.
late = hex_file('late.hex', [0xE005, 0xBD01, 0xE50A, 0xBD00, 0x9AFA, 0x9AF9, 0x99F9, 0xCFFE, 0xFFFF])
failures = 0


def check(name, good, detail=''):
    global failures
    failures += not good
    print('PASS' if good else 'FAIL', name, '' if good else detail, flush=True)


def run(*args):
    p = subprocess.run(command + [str(a) for a in args], capture_output=True, text=True, env=env, timeout=60)
    return p.returncode, p.stdout + p.stderr


X, T = ctypes.CDLL('libX11.so.6'), ctypes.CDLL('libXtst.so.6')
P, U = ctypes.c_void_p, ctypes.c_ulong
X.XOpenDisplay.restype = P
X.XDefaultRootWindow.restype = X.XStringToKeysym.restype = U
X.XInternAtom.restype = U
X.XInternAtom.argtypes = [P, ctypes.c_char_p, ctypes.c_int]
X.XDefaultRootWindow.argtypes = X.XFlush.argtypes = X.XSync.argtypes = [P]
X.XSync.argtypes = [P, ctypes.c_int]
X.XKeysymToKeycode.argtypes = [P, U]
X.XSetInputFocus.argtypes = [P, U, ctypes.c_int, U]
X.XQueryTree.argtypes = [P, U, P, P, P, P]
X.XSendEvent.argtypes = [P, U, ctypes.c_int, ctypes.c_long, P]
T.XTestFakeKeyEvent.argtypes = [P, ctypes.c_uint, ctypes.c_int, U]
display = X.XOpenDisplay(None)
# A window may close between looking and sending: not an error of this script.
ignore = ctypes.CFUNCTYPE(ctypes.c_int, P, P)(lambda display, event: 0)
X.XSetErrorHandler(ignore)


def windows():
    root, parent, count, children = U(), U(), ctypes.c_uint(), ctypes.POINTER(U)()
    X.XQueryTree(display, X.XDefaultRootWindow(display), ctypes.byref(root), ctypes.byref(parent), ctypes.byref(children), ctypes.byref(count))
    return [children[i] for i in range(count.value)]


def key(name, seconds=0.3):
    code = X.XKeysymToKeycode(display, X.XStringToKeysym(name.encode()))
    for down in (1, 0):
        T.XTestFakeKeyEvent(display, code, down, 0)
        X.XFlush(display)
        time.sleep(seconds)


class ClientMessage(ctypes.Structure):
    _fields_ = [('type', ctypes.c_int), ('serial', U), ('send', ctypes.c_int), ('display', P), ('window', U),
                ('message', U), ('format', ctypes.c_int), ('data', ctypes.c_long * 5), ('pad', ctypes.c_long * 12)]


def play(rom, actions):
    before = set(windows())
    p = subprocess.Popen(command + [str(rom)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
    window = None
    for _ in range(100):
        time.sleep(0.1)
        new = [w for w in windows() if w not in before]
        if new or p.poll() is not None:
            # A short-lived window may come first; take the one that stays.
            time.sleep(0.7)
            new = [w for w in windows() if w not in before]
            window = new[-1] if new and p.poll() is None else None
            break
    if window:
        X.XSetInputFocus(display, window, 1, 0)
        X.XFlush(display)
        time.sleep(0.3)
        for action in actions:
            if action == 'CLOSE':
                m = ClientMessage(type=33, window=window, message=X.XInternAtom(display, b'WM_PROTOCOLS', 0), format=32)
                m.data[0] = X.XInternAtom(display, b'WM_DELETE_WINDOW', 0)
                X.XSendEvent(display, window, 0, 0, ctypes.byref(m))
                X.XFlush(display)
            else:
                key(action)
    try:
        out = p.communicate(timeout=15)[0]
    except subprocess.TimeoutExpired:
        p.kill()
        return None, 'did not end: ' + p.communicate()[0], window
    return p.returncode, out, window


def errors(text):
    return text.count('ARDUBOY error')


for name, args in (('two files', [game, game]), ('unknown option', ['--foo'])) + ((('no argument', []),) if len(command) == 1 else ()):
    code, out = run(*args)
    check('usage: ' + name, code == 1 and errors(out) == 1 and 'Usage' in out, (code, out))
code, out = run(work / 'absent.hex')
check('missing file', code == 1 and errors(out) == 1 and 'file not found' in out, (code, out))

save = work / 'ゲーム 1.eep'
code, out, window = play(game, ['Escape'])
check('Esc without a change writes no save', code == 0 and window and not save.exists() and not errors(out), (code, out))
code, out, window = play(game, ['z', 'Z', 'Escape'])
check('A pressed twice, saved at Esc', code == 0 and save.exists() and save.read_bytes() == b'\xff' * 5 + b'\x01' + b'\xff' * 1018, (code, out))
code, out, window = play(game, ['z', 'F5', 'z', 'CLOSE'])
check('next start continues, F5 keeps the data, closing the window saves', code == 0 and save.read_bytes()[5] == 3, (code, out, save.read_bytes()[5]))
check('no temporary files', sorted(f.name for f in work.iterdir() if 'eep' in f.name) == [save.name], list(work.iterdir()))
package = work / 'パッケージ 2.arduboy'
with zipfile.ZipFile(package, 'w', zipfile.ZIP_DEFLATED) as z:
    z.write(broken, 'mini.hex')
    z.write(game, 'game.hex')
    z.writestr('info.json', '{"binaries": [{"device": "ArduboyMini", "filename": "mini.hex"}, {"device": "Arduboy", "filename": "game.hex"}]}')
files = set(work.iterdir())
code, out, window = play(package, ['z', 'Escape'])
check('.arduboy package: plays, saved beside it, nothing unpacked', code == 0 and not errors(out) and {f.name for f in set(work.iterdir()) - files} == {'パッケージ 2.eep'} and (work / 'パッケージ 2.eep').read_bytes()[5] == 0, (code, out, list(work.iterdir())))
code, out, window = play(broken, [])
check('program error: one diagnostic, status 1', code == 1 and errors(out) == 1 and 'unsupported opcode' in out, (code, out))
old = bytes(range(256)) * 4
(work / 'late.eep').write_bytes(old)
code, out, window = play(late, [])
check('program error after an EEPROM write: old save kept, warning', code == 1 and errors(out) == 1 and 'was not saved' in out and (work / 'late.eep').read_bytes() == old, (code, out))
if len(command) > 1:
    code, out = run('-e', '.( library) BYE')
    check('-e only loads the words', code == 0 and out.strip() == 'library', (code, out))
save.write_bytes(b'abc')
code, out, window = play(game, [])
check('bad save file: no window, file untouched', code == 1 and not window and errors(out) == 1 and save.read_bytes() == b'abc', (code, out))
shutil.rmtree(work)
print('failed', failures)
sys.exit(failures != 0)
