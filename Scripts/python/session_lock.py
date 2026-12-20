"""Stream logind's LockedHint for this session only, without polling."""
import os
import sys

from gi.repository import Gio, GLib

LOGIN = "org.freedesktop.login1"


def publish(proxy, *_):
    value = proxy.get_cached_property("LockedHint")
    if not proxy.get_name_owner() or value is None or value.get_type_string() != "b":
        print("unknown", flush=True)
    else:
        print("locked" if value.get_boolean() else "unlocked", flush=True)


def watch():
    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
    # Signals carry the canonical object path, not the /session/self alias.
    # An empty ID asks logind for the caller's session, never another seat.
    session = os.environ.get("XDG_SESSION_ID", "")
    path, = bus.call_sync(LOGIN, "/org/freedesktop/login1", LOGIN + ".Manager",
                          "GetSession", GLib.Variant("(s)", (session,)), GLib.VariantType("(o)"),
                          Gio.DBusCallFlags.NO_AUTO_START, 3000).unpack()
    proxy = Gio.DBusProxy.new_sync(bus, Gio.DBusProxyFlags.DO_NOT_AUTO_START |
                                   Gio.DBusProxyFlags.GET_INVALIDATED_PROPERTIES,
                                   None, LOGIN, path, LOGIN + ".Session")
    def changed(source, properties, invalidated):
        if properties.lookup_value("LockedHint", None) is not None or "LockedHint" in invalidated:
            publish(source)

    proxy.connect("g-properties-changed", changed)
    proxy.connect("notify::g-name-owner", publish)
    loop = GLib.MainLoop()

    # A quiet logind may never emit another signal after the reader exits.
    def reader_gone(*_):
        loop.quit()
        return GLib.SOURCE_REMOVE

    GLib.io_add_watch(sys.stdout, GLib.PRIORITY_DEFAULT,
                      GLib.IO_HUP | GLib.IO_ERR | GLib.IO_NVAL, reader_gone)
    publish(proxy)
    loop.run()


if __name__ == "__main__":
    try:
        watch()
    except GLib.Error:
        # No system bus or logind session (e.g. a nested isolated compositor).
        sys.exit(1)
