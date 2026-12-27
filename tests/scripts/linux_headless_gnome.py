"""Private headless GNOME Shell with its own XWayland, for tests of the real compositor.

It has its own runtime folder, D-Bus, settings and virtual monitor: the user's desktop,
mouse and keyboard are not touched. Mutter's RemoteDesktop interface on that private bus
moves the private mouse. Needs gnome-shell, dbus-run-session, gcc, and Python's gi.
"""
import os
import re
import signal
import subprocess
import tempfile
import time
from pathlib import Path
SHIM = b"""
#define _GNU_SOURCE
#include <dlfcn.h>
#include <string.h>
void *xcb_connect(const char *name, int *screen) {
    void *(*real)(const char *, int *) = dlsym(RTLD_NEXT, "xcb_connect");
    Dl_info from;
    if (dladdr(__builtin_return_address(0), &from) && strstr(from.dli_fname, "pulse")) name = "none:none";
    return real(name, screen);
}
"""
class Gnome:
    def __init__(self, monitors=('1280x800',), log=None):
        self.dir = tempfile.TemporaryDirectory(prefix='sigma-gnome-')
        root = Path(self.dir.name)
        for n in ('run', 'config', 'cache', 'data', 'state', 'home'): (root/n).mkdir(mode=0o700)
        modes = root/'data/gnome-shell/modes'; modes.mkdir(parents=True)
        # No panel: its volume indicator opens X while Xwayland starts, and both wait for each other.
        (modes/'sigma.json').write_text('{"parentMode": "user", "hasOverview": false, "panel": {"left": [], "center": [], "right": []}}')
        self.env = {k: v for k, v in os.environ.items() if k not in ('DISPLAY','WAYLAND_DISPLAY','XAUTHORITY','DBUS_SESSION_BUS_ADDRESS','GNOME_SETUP_DISPLAY')}
        self.env.update(HOME=str(root/'home'), XDG_RUNTIME_DIR=str(root/'run'), XDG_CONFIG_HOME=str(root/'config'), XDG_CACHE_HOME=str(root/'cache'), XDG_DATA_HOME=str(root/'data'), XDG_STATE_HOME=str(root/'state'), GSETTINGS_BACKEND='memory', XDG_SESSION_TYPE='wayland', GIO_USE_VFS='local', NO_AT_BRIDGE='1')
        # PulseAudio in the shell reads its settings from X while Xwayland still starts, and
        # both then wait for each other: that step is left out.
        subprocess.run(['gcc','-shared','-fPIC','-o',str(root/'nox.so'),'-xc','-'], input=SHIM, check=True)
        self.log = root/'log'; self.con = None
        shell = ['dbus-run-session','--','sh','-c','echo BUS $DBUS_SESSION_BUS_ADDRESS; exec env LD_PRELOAD='+str(root/'nox.so')+' gnome-shell --headless --mode=sigma --wayland-display sigma-test '+' '.join('--virtual-monitor '+m for m in monitors)]
        self.p = subprocess.Popen(shell, env=self.env, stdout=open(self.log,'wb'), stderr=subprocess.STDOUT, start_new_session=True)
        self.bus = self.find(r'^BUS (\S+)')
        self.display = self.find(r'public X11 display (:\d+)')
        auth = list((root/'run').glob('.mutter-Xwaylandauth*'))
        self.client = dict(self.env, DISPLAY=self.display, XAUTHORITY=str(auth[0]) if auth else '', DBUS_SESSION_BUS_ADDRESS=self.bus, XMODIFIERS='@im=none')
        self.find(r'(GNOME Shell started)')
        try: self.connect()
        except BaseException: self.close(); raise
    def text(self): return self.log.read_text(errors='replace')
    def find(self, pat, t=30):
        end = time.time()+t
        while time.time() < end:
            m = re.search(pat, self.text(), re.M)
            if m: return m.group(1)
            if self.p.poll() is not None: break
            time.sleep(.005)
        raise RuntimeError('gnome: '+self.text()[-3000:])
    def connect(self):
        from gi.repository import Gio, GLib
        self.Gio, self.GLib = Gio, GLib
        self.con = Gio.DBusConnection.new_for_address_sync(self.bus, Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT|Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION, None, None)
        end = time.time()+8
        while True:
            try:
                r = self.con.call_sync('org.gnome.Mutter.RemoteDesktop','/org/gnome/Mutter/RemoteDesktop','org.gnome.Mutter.RemoteDesktop','CreateSession',None,None,0,2000,None); break
            except GLib.Error:
                if time.time() > end: raise
                time.sleep(.1)
        self.path = r.unpack()[0]
        self.call('Start', None)
    def call(self, m, v):
        return self.con.call_sync('org.gnome.Mutter.RemoteDesktop', self.path, 'org.gnome.Mutter.RemoteDesktop.Session', m, v, None, 0, 5000, None)
    def move(self, dx, dy=0, times=1, gap=.01):
        for _ in range(times):
            self.call('NotifyPointerMotionRelative', self.GLib.Variant('(dd)', (dx, dy))); time.sleep(gap)
    def button(self, down, code=0x110): self.call('NotifyPointerButton', self.GLib.Variant('(ib)', (code, down)))
    def wheel(self, steps): self.call('NotifyPointerAxisDiscrete', self.GLib.Variant('(ui)', (0, steps)))
    def key(self, code, down): self.call('NotifyKeyboardKeycode', self.GLib.Variant('(ub)', (code, down)))
    def at(self, x, y): self.move(-9000, -9000); self.move(x, y)
    def close(self):
        try: self.con and self.con.close_sync(None)
        except Exception: pass
        for s in (signal.SIGTERM, signal.SIGKILL):
            try: os.killpg(self.p.pid, s)
            except ProcessLookupError: break
            try: self.p.wait(5)
            except subprocess.TimeoutExpired: pass
        # The document portal leaves its (empty) FUSE mount in the runtime folder.
        for _ in range(50):
            if self.dir.name + '/' not in Path('/proc/self/mounts').read_text():
                break
            subprocess.run(['fusermount3', '-uz', self.dir.name + '/run/doc'], stderr=subprocess.DEVNULL)
            time.sleep(0.05)
        self.dir.cleanup()
