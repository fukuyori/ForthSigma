"""1724: EDIT and G from the interactive prompt in a real editor on a pseudo terminal. Usage: edit.py SIGMA"""
import os, pty, re, select, signal, struct, sys, termios, time, fcntl
from pathlib import Path
sigma = str(Path(sys.argv[1]).resolve()); W = Path('.work/1724/w').resolve(); W.mkdir(exist_ok=True)
bad = 0
def ok(name, c, more=''):
    global bad; bad += not c; print('PASS' if c else 'FAIL', name, '' if c else more)
def session(label, editor, change, leave):
    src = W/'日本 語.fs'; src.write_text(': ONE 1 ;\n\n: TARGET ( -- n )\n  111 ;\n: LAST 3 ;\n', encoding='utf-8')
    pid, fd = pty.fork()
    if pid == 0:
        os.chdir(W); os.environ.update(EDITOR=editor, TERM='xterm-256color', LANG='C.UTF-8'); os.execv(sigma, [sigma])
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 30, 100, 0, 0)); seen = b''
    def read(t=1.2):
        nonlocal seen; got = b''; end = time.time()+t
        while time.time() < end:
            if select.select([fd], [], [], 0.1)[0]:
                try: d = os.read(fd, 65536)
                except OSError: break
                got += d; end = max(end, time.time()+0.4)
        seen += got; return got.decode('utf-8', 'replace')
    def send(s, t=1.2): os.write(fd, s.encode()); return read(t)
    read(2); modes = termios.tcgetattr(fd)
    send('S" 日本 語.fs" INCLUDED\r'); o = send('TARGET 1000 + .\r'); ok(f'{label}: before 1111', '1111' in o, o)
    screen = send('EDIT TARGET\r', 2.5); ok(f'{label}: the editor shows the file', '111 ;' in screen and 'LAST' in screen, screen[-400:])
    raw = termios.tcgetattr(fd)
    send(change, 1.5); o = send(leave, 2)
    ok(f'{label}: file changed at the line of TARGET', src.read_text(encoding='utf-8').splitlines()[2] == ': TARGET ( -- n ) 222 DROP', src.read_text(encoding='utf-8'))
    ok(f'{label}: terminal modes are back', termios.tcgetattr(fd) == modes, str((modes[:4], termios.tcgetattr(fd)[:4])))
    o = send('TARGET 1000 + .\r'); ok(f'{label}: the old definition stays', '1111' in o, o)
    # line editing still works: wrong digit, left arrow, backspace
    o = send('5 79 + .\x1b[D\x1b[D\x1b[D\x1b[D\x7f\r'); ok(f'{label}: arrows and Backspace at the prompt', re.search(r'\b12\b', re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', o)) is not None, repr(o))
    send('L TARGET\r'); s = send('G\r', 2.5); ok(f'{label}: G opens it again', '222 DROP' in s, s[-300:])
    send('\x1b:q!\r' if 'vi' in editor else '\x18', 1.5)
    o = send('.S 41 1+ .\r'); ok(f'{label}: prompt after G', '42' in o, o)
    # the editor ends with an error
    if 'vi' in editor:
        send('EDIT TARGET\r', 2.5); o = send('\x1b:cq\r', 2); ok(f'{label}: an editor error is reported', '!' in o, o); o = send('6 7 * .\r'); ok(f'{label}: prompt after the error', '42' in o, o)
        send('EDIT TARGET\r', 2.5); send('i\x03', 1); send('\x1b:q!\r', 2); o = send('6 8 * .\r'); ok(f'{label}: Ctrl+C in the editor does not end Sigma', '48' in o, o)
    t0 = time.time(); last = send('BYE\r', 0.2); p = st = 0
    while p == 0 and time.time() < t0+10: p, st = os.waitpid(pid, os.WNOHANG); time.sleep(0.02)
    print('  ended after', round(time.time()-t0, 2), repr(last[-120:]))
    if p == 0: os.kill(pid, signal.SIGKILL); os.waitpid(pid, 0)
    ok(f'{label}: BYE ends with 0', p == pid and st == 0, str((p, st))); (W/f'{label}.log').write_bytes(seen)
session('vim', '/usr/bin/vim -Nu NONE -n', 'A 222 DROP\x1b', ':wq\r')
session('nano', '/usr/bin/nano', '\x05 222 DROP', '\x0f\r\x18')
print('failed', bad); sys.exit(bool(bad))
