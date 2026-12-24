import QtQuick
import Quickshell
import Quickshell.Io

Scope {
  id: root

  // Keep the last observation on backend loss, but never suppress requests
  // based on stale state. Neither a request nor process exit is a transition.
  readonly property bool active: observer.locked
  readonly property bool confirmedLocked: observer.available && active
  readonly property bool available: observer.available
  signal transitioned(bool locked)

  function request(overrideCommand, sessionCommand) {
    if (confirmedLocked)
      return;
    const command = overrideCommand.trim() || sessionCommand;
    Quickshell.execDetached(command ? ["sh", "-c", command] : ["loginctl", "lock-session"]);
  }

  Process {
    id: observer
    property bool available: false
    property bool locked: false
    command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/Scripts/python/session_lock.py"]
    running: true
    stdout: SplitParser {
      onRead: line => {
        if (line !== "locked" && line !== "unlocked") {
          observer.available = false;
          return;
        }
        const locked = line === "locked";
        const changed = observer.available && observer.locked !== locked;
        observer.locked = locked;
        observer.available = true;
        if (changed)
          root.transitioned(locked);
      }
    }
    onExited: available = false
  }
}
