"""Drive a Sigma program in a private Xvfb with real key events; sound goes to a file, not to a device."""
import ctypes as C, os, pty, select, signal, sys, termios, time
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]; sys.path.insert(0, str(ROOT/'tests/scripts'))
from linux_x11_test_support import OwnedXvfb
X = C.CDLL('libX11.so.6'); T = C.CDLL('libXtst.so.6'); U = C.c_ulong; P = C.c_void_p
for f, r, a in (('XOpenDisplay', P, [C.c_char_p]), ('XDefaultRootWindow', U, [P]), ('XKeysymToKeycode', C.c_ubyte, [P, U]), ('XStringToKeysym', U, [C.c_char_p]), ('XFlush', C.c_int, [P]), ('XSync', C.c_int, [P, C.c_int]),
                ('XQueryTree', C.c_int, [P, U, C.POINTER(U), C.POINTER(U), C.POINTER(C.POINTER(U)), C.POINTER(C.c_uint)]), ('XFetchName', C.c_int, [P, U, C.POINTER(C.c_char_p)]), ('XInternAtom', U, [P, C.c_char_p, C.c_int]),
                ('XGetGeometry', C.c_int, [P, U, C.POINTER(U)] + [C.POINTER(C.c_int)]*2 + [C.POINTER(C.c_uint)]*4), ('XGetImage', P, [P, U, C.c_int, C.c_int, C.c_uint, C.c_uint, U, C.c_int]), ('XSendEvent', C.c_int, [P, U, C.c_int, C.c_long, P]), ('XSetInputFocus', C.c_int, [P, U, C.c_int, U]), ('XResizeWindow', C.c_int, [P, U, C.c_uint, C.c_uint])):
    g = getattr(X, f); g.restype = r; g.argtypes = a
T.XTestFakeKeyEvent.argtypes = [P, C.c_uint, C.c_int, U]
@C.CFUNCTYPE(C.c_int, P, P)
def quiet(d, e): return 0
X.XSetErrorHandler(quiet)
class Screen:
    def __init__(self): self.server = OwnedXvfb(); self.server.__enter__(); self.d = X.XOpenDisplay(f':{self.server.number}'.encode()); self.root = X.XDefaultRootWindow(self.d)
    def close(self): self.server.close()
    def windows(self):
        r, p, k, n = U(), U(), C.POINTER(U)(), C.c_uint(); X.XQueryTree(self.d, self.root, r, p, k, n); out = []
        for i in range(n.value):
            name = C.c_char_p()
            if X.XFetchName(self.d, k[i], name) and name.value: out.append((k[i], name.value.decode(errors='replace')))
        return out
    def wait(self, timeout=15):
        end = time.time()+timeout
        while time.time() < end:
            w = self.windows()
            if w: time.sleep(.3); X.XSetInputFocus(self.d, w[0][0], 1, 0); X.XSync(self.d, 0); return w[0][0]
            time.sleep(.02)
        raise TimeoutError('no window')
    def size(self, w):
        v = [U()]+[C.c_int(), C.c_int()]+[C.c_uint() for _ in range(4)]; X.XGetGeometry(self.d, w, *v); return v[3].value, v[4].value
    def shot(self, w):  # 32-bit rows
        a, b = self.size(w); im = X.XGetImage(self.d, w, 0, 0, a, b, 0xffffffff, 2)
        if not im: return None
        data = C.cast(im+16, C.POINTER(P))[0]; out = C.string_at(data, a*b*4); X.XFree(C.c_void_p(data)); X.XFree(C.c_void_p(im)); return a, b, out
    def key(self, name, down): T.XTestFakeKeyEvent(self.d, X.XKeysymToKeycode(self.d, X.XStringToKeysym(name.encode())), down, 0); X.XFlush(self.d)
    def tap(self, name, t=.08): self.key(name, 1); time.sleep(t); self.key(name, 0); time.sleep(.05)
    def ask_close(self, w):
        ev = (C.c_long*24)(); ev[0] = 33; ev[4] = w; ev[5] = X.XInternAtom(self.d, b'WM_PROTOCOLS', 0); ev[6] = 32; ev[7] = X.XInternAtom(self.d, b'WM_DELETE_WINDOW', 0)
        X.XSendEvent(self.d, w, 0, 0, ev); X.XFlush(self.d)
class Program:
    """On a pseudo terminal. pcm: file that receives the sound."""
    def __init__(self, screen, args, pcm, cwd=ROOT, env={}):
        Path(pcm).unlink(missing_ok=True)
        e = screen.server.environment(**{'LD_LIBRARY_PATH': str(ROOT/'.work/1721/fake'), 'SIGMA_PCM': str(pcm), 'TERM': 'xterm', **env}); self.out = b''; self.start = time.time()
        self.master, slave = pty.openpty(); self.modes = termios.tcgetattr(slave); self.slave = slave; self.pid = os.fork()
        if self.pid == 0:
            os.setsid(); import fcntl; fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
            for f in (0, 1, 2): os.dup2(slave, f)
            os.chdir(cwd); os.closerange(3, 200); os.execve(args[0], args, e)
    def read(self):
        while select.select([self.master], [], [], 0)[0]: self.out += os.read(self.master, 65536)
        return self.out.decode(errors='replace')
    def type(self, b): os.write(self.master, b)
    def end(self, timeout=10):  # (status, seconds, terminal restored)
        t = time.time()
        while time.time() < t+timeout:
            self.read(); p, s = os.waitpid(self.pid, os.WNOHANG)
            if p: self.read(); return os.waitstatus_to_exitcode(s), round(time.time()-t, 2), termios.tcgetattr(self.slave) == self.modes
            time.sleep(.01)
        os.kill(self.pid, signal.SIGKILL); os.waitpid(self.pid, 0); return 'still running', timeout, False
