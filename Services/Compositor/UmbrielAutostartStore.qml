pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../../Modules/Panels/Settings/Tabs/Umbriel/UmbrielGeneralLogic.js" as Logic

// Safe editor for the Hydra-provisioned [general].autostart list in the
// master Umbriel config.toml. Only that array is written by umbriel_autostart.py;
// every other setting and comment is preserved.
Singleton {
  id: root

  property bool loaded: false
  property bool busy: false
  property bool editable: false
  property bool provisioned: false
  property string error: ""
  property string message: ""
  property string unsupportedReason: ""
  property string revision: ""
  property string configDir: ""
  property string masterFile: ""
  property var committedCommands: []
  property var pendingCommands: []
  property var protectedCommands: []
  property var previousCommands: null
  property string runningMode: ""
  property bool refreshPending: false

  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_autostart.py"
  readonly property bool dirty: root.loaded
    && JSON.stringify(root.pendingCommands) !== JSON.stringify(root.committedCommands)
  readonly property bool canApply: root.loaded && !root.busy && root.editable && root.provisioned
    && root.dirty && root.revision !== ""
  readonly property bool canUndo: root.loaded && !root.busy && root.editable && root.provisioned
    && root.previousCommands !== null && !root.dirty
  readonly property bool canRevert: root.loaded && !root.busy && root.editable && root.provisioned && root.dirty

  function stringList(values) {
    const out = [];
    for (const value of values || [])
      out.push(String(value));
    return out;
  }

  function isProtected(value) {
    const text = String(value === undefined || value === null ? "" : value);
    return (root.protectedCommands || []).indexOf(text) !== -1;
  }

  function isHydraEntry(value) {
    return String(value === undefined || value === null ? "" : value).indexOf("qs -c hydra-shell") !== -1;
  }

  function hasCommand(list, value) {
    return (list || []).indexOf(value) !== -1;
  }

  function clearFeedback() {
    root.error = "";
    root.message = "";
  }

  function setError(text) {
    root.error = text;
    root.message = "";
  }

  function errorMessage(reason) {
    if (reason === "control")
      return I18n.tr("panels.umbriel.general.error-control");
    if (reason === "duplicate")
      return I18n.tr("panels.umbriel.general.error-duplicate");
    if (reason === "too-long")
      return I18n.tr("panels.umbriel.autostart-validation.too-long");
    if (reason === "too-many")
      return I18n.tr("panels.umbriel.autostart-validation.too-many");
    return I18n.tr("panels.umbriel.general.error-empty");
  }

  onBusyChanged: {
    if (!root.busy && root.refreshPending)
      Qt.callLater(root.refresh);
  }

  function refresh() {
    root.refreshPending = root.busy;
    if (root.busy)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel) {
      root.loaded = false;
      root.provisioned = false;
      root.editable = false;
      root.error = "";
      root.message = "";
      root.previousCommands = null;
      return;
    }
    root.busy = true;
    root.error = "";
    root.message = "";
    readProcess.running = true;
  }

  function acceptState(data, keepDraft) {
    if (keepDraft && (!data.editable
        || JSON.stringify(data.commands) !== JSON.stringify(root.committedCommands))) {
      root.revision = "";
      root.error = I18n.tr("panels.umbriel.master-editor.conflict");
      return;
    }
    root.committedCommands = root.stringList(data.commands);
    if (!keepDraft)
      root.pendingCommands = root.committedCommands.slice();
    root.protectedCommands = root.stringList(data.protected);
    root.provisioned = data.provisioned === true;
    root.editable = data.editable === true;
    root.unsupportedReason = String(data.unsupportedReason || "");
    root.revision = String(data.revision || "");
    root.configDir = String(data.configDir || "");
    root.masterFile = String(data.masterFile || "");
    root.loaded = true;
  }

  function addCommand(raw) {
    if (!root.loaded || root.busy || !root.editable || !root.provisioned)
      return false;
    if (!Logic.canAddAutostartCommand(root.pendingCommands.length)) {
      root.setError(root.errorMessage("too-many"));
      return false;
    }
    const result = Logic.validateAutostartCommand(raw);
    if (!result.ok) {
      root.setError(root.errorMessage(result.reason));
      return false;
    }
    if (root.isHydraEntry(result.value)) {
      root.setError(I18n.tr("panels.umbriel.autostart.protected-error"));
      return false;
    }
    if (root.hasCommand(root.pendingCommands, result.value)) {
      root.setError(I18n.tr("panels.umbriel.general.error-duplicate"));
      return false;
    }
    root.clearFeedback();
    root.pendingCommands = root.pendingCommands.concat([result.value]);
    return true;
  }

  function updateCommand(index, raw) {
    if (!root.loaded || root.busy || !root.editable || !root.provisioned)
      return false;
    const list = root.pendingCommands.slice();
    if (index < 0 || index >= list.length)
      return false;
    if (root.isProtected(list[index])) {
      root.setError(I18n.tr("panels.umbriel.autostart.protected-error"));
      return false;
    }
    const result = Logic.validateAutostartCommand(raw);
    if (!result.ok) {
      root.setError(root.errorMessage(result.reason));
      return false;
    }
    if (root.isHydraEntry(result.value)) {
      root.setError(I18n.tr("panels.umbriel.autostart.protected-error"));
      return false;
    }
    const others = list.filter((_, position) => position !== index);
    if (root.hasCommand(others, result.value)) {
      root.setError(I18n.tr("panels.umbriel.general.error-duplicate"));
      return false;
    }
    if (String(list[index]) === result.value) {
      root.clearFeedback();
      return true;
    }
    list[index] = result.value;
    root.clearFeedback();
    root.pendingCommands = list;
    return true;
  }

  function removeCommand(index) {
    if (!root.loaded || root.busy || !root.editable || !root.provisioned)
      return false;
    const list = root.pendingCommands.slice();
    if (index < 0 || index >= list.length)
      return false;
    if (root.isProtected(list[index])) {
      root.setError(I18n.tr("panels.umbriel.autostart.protected-error"));
      return false;
    }
    list.splice(index, 1);
    root.clearFeedback();
    root.pendingCommands = list;
    return true;
  }

  function revert() {
    if (!root.canRevert)
      return;
    root.pendingCommands = root.committedCommands.slice();
    root.refresh();
  }

  function apply() {
    if (!root.canApply || root.busy)
      return;
    root.startApply(root.pendingCommands.slice(), "apply");
  }

  function applyPrevious() {
    if (!root.canUndo || !root.previousCommands || root.busy)
      return;
    root.startApply(root.previousCommands.slice(), "undo");
  }

  function startApply(commands, mode) {
    if (root.busy)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel)
      return;
    root.busy = true;
    root.error = "";
    root.message = "";
    root.runningMode = mode;
    writeProcess.command = ["python3", root.script, "apply", "-", root.revision];
    writeProcess.payload = JSON.stringify({ "commands": commands });
    writeProcess.running = true;
  }

  Process {
    id: readProcess
    command: ["python3", root.script, "state"]
    stdout: StdioCollector { id: readOutput }
    stderr: StdioCollector { id: readError }
    onExited: code => {
      root.busy = false;
      if (code !== 0) {
        root.error = readError.text.trim() || I18n.tr("panels.umbriel.autostart.load-failed");
        return;
      }
      try {
        const data = JSON.parse(readOutput.text);
        if (data.revision !== root.revision)
          root.previousCommands = null;
        root.acceptState(data, root.dirty);
      } catch (e) {
        root.error = I18n.tr("panels.umbriel.autostart.load-failed") + ": " + String(e);
      }
    }
  }

  Process {
    id: writeProcess
    property string payload
    stdinEnabled: true
    onStarted: {
      writeProcess.write(payload + "\n");
      payload = "";
    }
    stdout: StdioCollector { id: writeOutput }
    stderr: StdioCollector { id: writeError }
    onExited: code => {
      const mode = root.runningMode;
      root.busy = false;
      root.runningMode = "";
      if (code !== 0) {
        root.error = writeError.text.trim() || I18n.tr("panels.umbriel.autostart.apply-failed");
        return;
      }
      try {
        UmbrielIncludesStore.masterWritten(root);
        const previous = root.committedCommands.slice();
        root.acceptState(JSON.parse(writeOutput.text));
        root.previousCommands = previous;
        root.error = "";
        root.message = mode === "undo"
          ? I18n.tr("panels.umbriel.autostart.restored")
          : I18n.tr("panels.umbriel.autostart.saved");
      } catch (e) {
        root.error = I18n.tr("panels.umbriel.autostart.reload-failed", { "error": String(e) });
        root.refresh();
      }
    }
  }
}
