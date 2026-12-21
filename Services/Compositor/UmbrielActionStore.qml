pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Singleton {
  id: root
  property var catalog: []
  property string error: ""
  property bool requested: false
  function ensureLoaded() {
    if (requested) return;
    requested = true;
    actionsProcess.running = true;
  }
  Process {
    id: actionsProcess
    command: ["python3", Quickshell.shellDir + "/Scripts/python/umbriel_actions.py"]
    stdout: StdioCollector { id: actionOutput }
    stderr: StdioCollector { id: actionError }
    onExited: code => {
      if (code !== 0) {
        root.error = actionError.text.trim() || I18n.tr("panels.umbriel.store-actions-load-failed");
        return;
      }
      try { root.catalog = JSON.parse(actionOutput.text); }
      catch (e) { root.error = I18n.tr("panels.umbriel.store-actions-invalid", { "error": String(e) }); }
    }
  }
}
