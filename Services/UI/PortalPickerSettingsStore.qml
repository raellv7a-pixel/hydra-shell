pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root
  property bool loaded: false
  property bool busy: false
  property bool enabled: false
  property bool externallyChanged: false
  property string chooser: ""
  property string revision: ""
  property string error: ""
  property string currentAction: ""
  property string reloadError: ""
  function refresh() { if (!busy) run("state", false); }
  function setEnabled(value) { if (loaded && !externallyChanged && !busy) run(value ? "enable" : "disable", false); }
  function run(action, keepError) {
    if (busy) return;
    if (!keepError) { error = ""; reloadError = ""; }
    currentAction = action;
    busy = true;
    operation.command = ["python3", Quickshell.shellDir + "/Scripts/python/portal_picker_config.py", action, revision];
    operation.running = true;
  }
  Process {
    id: operation
    stdout: StdioCollector { id: result }
    stderr: StdioCollector { id: failure }
    onExited: code => {
      root.busy = false;
      const action = root.currentAction;
      if (code !== 0) {
        const message = failure.text.trim() || "Falha ao atualizar o seletor do portal.";
        if (action !== "state") {
          root.error = message;
          root.reloadError = message;
          root.run("state", true);
        } else {
          root.error = root.reloadError || message;
          root.reloadError = "";
        }
        return;
      }
      try {
        const state = JSON.parse(result.text);
        if (!state || typeof state !== "object") throw new Error("resposta inválida");
        root.enabled = state.enabled === true;
        root.externallyChanged = state.externallyChanged === true;
        root.chooser = typeof state.chooser === "string" ? state.chooser : "";
        root.revision = typeof state.revision === "string" ? state.revision : "";
        root.loaded = true;
        root.error = action === "state" && root.reloadError !== "" ? root.reloadError : "";
        root.reloadError = "";
      } catch (exception) {
        const message = "Falha ao ler configuração do portal: " + exception;
        if (action !== "state") {
          root.error = message;
          root.reloadError = message;
          root.run("state", true);
        } else {
          root.error = root.reloadError || message;
          root.reloadError = "";
        }
      }
    }
  }
}
