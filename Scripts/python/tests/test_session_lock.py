"""Offscreen lock requests and observations; neither bus reaches the host."""
import json
import select
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

try:
    from gi.repository import Gio, GLib
except ImportError:
    Gio = None

ROOT = Path(__file__).resolve().parents[3]
LOGIN = "org.freedesktop.login1"
SESSION = "/org/freedesktop/login1/session/test"


@unittest.skipUnless(Gio and shutil.which("qs") and shutil.which("dbus-daemon"), "Requires Gio, qs and dbus-daemon")
class SessionLockTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        (self.home / "Scripts").symlink_to(ROOT / "Scripts", target_is_directory=True)
        # Import only the production lock component: panels require a Wayland backend.
        module = self.home / "Services/Compositor"
        module.mkdir(parents=True)
        shutil.copyfile(ROOT / "Services/Compositor/SessionLock.qml", module / "SessionLock.qml")
        self.shell = self.home / "shell.qml"
        shutil.copyfile(ROOT / "Scripts/dev/tests/session-lock.qml", self.shell)
        daemon = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1"], stdout=subprocess.PIPE, text=True)
        self.addCleanup(self.stop, daemon)
        address = daemon.stdout.readline().strip()
        self.env = dict(HOME=str(self.home), PATH="/usr/bin", XDG_RUNTIME_DIR=str(self.home),
                        XDG_SESSION_ID="test", QT_QPA_PLATFORM="offscreen", DBUS_SESSION_BUS_ADDRESS=address,
                        DBUS_SYSTEM_BUS_ADDRESS=address)
        self.qs = [shutil.which("qs"), "-p", str(self.shell)]

    @staticmethod
    def stop(process):
        process.terminate()
        process.communicate(timeout=3)

    def start(self):
        self.log = tempfile.TemporaryFile(mode="w+")
        self.addCleanup(self.log.close)
        self.process = subprocess.Popen(self.qs, env=self.env, stdout=self.log, stderr=subprocess.STDOUT)
        self.addCleanup(self.stop, self.process)

    def call(self, *args):
        return subprocess.run([self.qs[0], "ipc", *self.qs[1:], "call", "lockTest", *args],
                              env=self.env, capture_output=True, timeout=2, text=True).stdout.strip()

    def until(self, predicate):
        deadline = time.monotonic() + 4
        while time.monotonic() < deadline and self.process.poll() is None:
            while GLib.MainContext.default().iteration(False):
                pass
            if predicate():
                return
            time.sleep(0.03)
        self.log.seek(0)
        self.fail(self.log.read())

    def state(self, available, active, transitions):
        self.until(lambda: self.call("state") == json.dumps([available, active, transitions], separators=(",", ":")))

    def test_no_backend_idle_override_and_session_fallback(self):
        self.start()
        self.state(False, False, "")
        requests = self.home / "requests"
        self.call("request", "echo idle >> $HOME/requests")
        self.until(lambda: requests.exists() and requests.read_text() == "idle\n")
        self.call("request", " ")
        self.until(lambda: requests.read_text() == "idle\nsession\n")
        self.state(False, False, "")

    def test_initial_snapshot_external_transitions_and_owner_loss(self):
        bus = Gio.DBusConnection.new_for_address_sync(self.env["DBUS_SYSTEM_BUS_ADDRESS"],
            Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION)
        self.addCleanup(bus.close_sync)
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                      GLib.Variant("(su)", (LOGIN, 0)), None, Gio.DBusCallFlags.NONE, 1000)
        info = Gio.DBusNodeInfo.new_for_xml(f'''<node>
          <interface name="{LOGIN}.Manager"><method name="GetSession"><arg type="s" direction="in"/>
            <arg type="o" direction="out"/></method></interface>
          <interface name="{LOGIN}.Session"><property name="LockedHint" type="b" access="read"/></interface></node>''')

        def resolve(connection, sender, path, iface, method, params, invocation):
            self.assertEqual(params.unpack(), ("test",))
            invocation.return_value(GLib.Variant("(o)", (SESSION,)))

        bus.register_object("/org/freedesktop/login1", info.interfaces[0], resolve)
        bus.register_object(SESSION, info.interfaces[1], None, lambda *_: GLib.Variant("b", True))

        def emit(path, locked):
            changes = {"LockedHint": GLib.Variant("b", locked)}
            bus.emit_signal(None, path, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                            GLib.Variant("(sa{sv}as)", (LOGIN + ".Session", changes, [])))

        self.start()
        self.state(True, True, "")

        # Closing the output pipe must stop an idle observer without a D-Bus event.
        watcher = subprocess.Popen(["/usr/bin/python3", "-I", str(ROOT / "Scripts/python/session_lock.py")],
                                   env=self.env, stdout=subprocess.PIPE, text=True)
        self.addCleanup(self.stop, watcher)
        self.until(lambda: select.select([watcher.stdout], [], [], 0)[0])
        self.assertEqual(watcher.stdout.readline(), "locked\n")
        watcher.stdout.close()
        self.assertEqual(watcher.wait(timeout=2), 0)
        self.call("request", "echo forbidden >> $HOME/requests")
        emit(SESSION + "2", False)
        emit(SESSION, True)
        emit(SESSION, False)
        emit(SESSION, False)
        emit(SESSION, True)
        self.state(True, True, "UL")
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ReleaseName",
                      GLib.Variant("(s)", (LOGIN,)), None, Gio.DBusCallFlags.NONE, 1000)
        self.state(False, True, "UL")
        self.assertFalse((self.home / "requests").exists())
