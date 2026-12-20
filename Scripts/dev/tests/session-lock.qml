import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services.Compositor

ShellRoot {
  id: root
  property string transitions: ""

  SessionLock {
    id: lock
    onTransitioned: locked => root.transitions += locked ? "L" : "U"
  }

  IpcHandler {
    target: "lockTest"
    function state(): string {
      return JSON.stringify([lock.available, lock.active, root.transitions]);
    }
    function request(command: string): void {
      lock.request(command, "echo session >> $HOME/requests");
    }
  }
}
