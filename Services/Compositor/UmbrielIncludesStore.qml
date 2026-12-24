pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../../Modules/Panels/Settings/Tabs/Umbriel/UmbrielConfigListLogic.js" as ListLogic

Singleton {
  id: root

  property bool loaded: false
  property bool busy: false
  property bool editable: false
  property string error: ""
  property string message: ""
  property string unsupportedReason: ""
  property string revision: ""
  property string configDir: ""
  property string masterFile: ""
  property var committedRequired: []
  property var committedOptional: []
  property var pendingRequired: []
  property var pendingOptional: []
  property var previousLists: null
  property string runningMode: ""
  property bool refreshPending: false
  property bool studioSyncPending: false
  property bool syncingStudio: false

  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_includes.py"
  readonly property var committedRequiredPaths: root.pathList(root.committedRequired)
  readonly property var committedOptionalPaths: root.pathList(root.committedOptional)
  readonly property bool dirty: root.loaded
    && (JSON.stringify(root.pendingRequired) !== JSON.stringify(root.committedRequiredPaths)
        || JSON.stringify(root.pendingOptional) !== JSON.stringify(root.committedOptionalPaths))
  readonly property bool canApply: root.loaded && !root.busy && root.editable && root.dirty
    && root.revision !== ""
  readonly property bool canUndo: root.loaded && !root.busy && root.editable
    && root.previousLists !== null && !root.dirty
  readonly property bool canRevert: root.loaded && !root.busy && root.editable && root.dirty

  function pathList(entries) {
    const result = [];
    for (const entry of entries || []) {
      if (entry && typeof entry.path === "string")
        result.push(entry.path);
    }
    return result;
  }

  function hasPath(list, path) {
    const resolve = raw => ListLogic.resolvePath(raw, root.configDir, name => Quickshell.env(name));
    const target = resolve(path);
    return list.some(entry => entry === path || (target !== "" && resolve(entry) === target));
  }

  function looksManaged(raw) {
    return ListLogic.looksManaged(raw, root.configDir, name => Quickshell.env(name));
  }

  function committedEntry(path) {
    const lists = [root.committedRequired || [], root.committedOptional || []];
    for (const list of lists) {
      for (const entry of list) {
        if (entry && entry.path === path)
          return entry;
      }
    }
    return null;
  }

  function isProtected(path) {
    const entry = root.committedEntry(path);
    return entry ? entry.managed === true : root.looksManaged(path);
  }

  function clearFeedback() {
    root.error = "";
    root.message = "";
  }

  // Master writes outlive their cards. Refresh the other editor immediately,
  // then update Studio's ownership and revision without losing its draft.
  function masterWritten(writer) {
    const other = writer === root ? UmbrielAutostartStore : root;
    if (other.loaded || other.busy)
      other.refresh();
    root.studioSyncPending = true;
    Qt.callLater(root.syncStudio);
  }

  function syncStudio() {
    if (!root.studioSyncPending || UmbrielStudioStore.busy || UmbrielStudioStore.outputPending)
      return;
    root.studioSyncPending = false;
    root.syncingStudio = true;
    if (UmbrielStudioStore.dirty)
      UmbrielStudioStore.refreshKeepingDraft();
    else
      UmbrielStudioStore.refresh();
  }

  Connections {
    target: UmbrielStudioStore
    function onBusyChanged() {
      if (!UmbrielStudioStore.busy)
        Qt.callLater(root.finishStudioSync);
    }
    function onOutputPendingChanged() {
      if (!UmbrielStudioStore.outputPending)
        Qt.callLater(root.syncStudio);
    }
    function onRevisionChanged() {
      if (root.syncingStudio)
        return;
      if (root.loaded || root.busy)
        root.refresh();
      if (UmbrielAutostartStore.loaded || UmbrielAutostartStore.busy)
        UmbrielAutostartStore.refresh();
    }
  }

  function finishStudioSync() {
    root.syncingStudio = false;
    root.syncStudio();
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
      root.error = "";
      root.message = "";
      root.previousLists = null;
      return;
    }
    root.busy = true;
    root.error = "";
    root.message = "";
    readProcess.running = true;
  }

  function acceptState(data, keepDraft) {
    const required = root.pathList(data.required);
    const optional = root.pathList(data.optional);
    if (keepDraft && (!data.editable
        || JSON.stringify(required) !== JSON.stringify(root.committedRequiredPaths)
        || JSON.stringify(optional) !== JSON.stringify(root.committedOptionalPaths))) {
      root.revision = "";
      root.error = I18n.tr("panels.umbriel.master-editor.conflict");
      return;
    }
    root.committedRequired = data.required;
    root.committedOptional = data.optional;
    if (!keepDraft) {
      root.pendingRequired = required;
      root.pendingOptional = optional;
    }
    root.revision = String(data.revision || "");
    root.configDir = String(data.configDir || "");
    root.masterFile = String(data.masterFile || "");
    root.editable = data.editable === true;
    root.unsupportedReason = String(data.unsupportedReason || "");
    root.loaded = true;
  }

  function revert() {
    if (!root.canRevert)
      return;
    root.pendingRequired = root.committedRequiredPaths.slice();
    root.pendingOptional = root.committedOptionalPaths.slice();
    root.refresh();
  }

  function addPath(raw, required) {
    if (!root.loaded || root.busy || !root.editable)
      return false;
    const value = String(raw === undefined || raw === null ? "" : raw).trim();
    if (value === "") {
      root.error = I18n.tr("panels.umbriel.includes.error-empty");
      root.message = "";
      return false;
    }
    if (root.hasPath(root.pendingRequired, value) || root.hasPath(root.pendingOptional, value)) {
      root.error = I18n.tr("panels.umbriel.includes.error-duplicate");
      root.message = "";
      return false;
    }
    if (root.looksManaged(value)) {
      root.error = I18n.tr("panels.umbriel.includes.error-protected");
      root.message = "";
      return false;
    }
    root.clearFeedback();
    if (required)
      root.pendingRequired = root.pendingRequired.concat([value]);
    else
      root.pendingOptional = root.pendingOptional.concat([value]);
    return true;
  }

  function removePath(path, required) {
    if (!root.loaded || root.busy || !root.editable)
      return false;
    if (root.isProtected(path)) {
      root.error = I18n.tr("panels.umbriel.includes.error-protected");
      root.message = "";
      return false;
    }
    root.clearFeedback();
    if (required)
      root.pendingRequired = root.pendingRequired.filter(item => item !== path);
    else
      root.pendingOptional = root.pendingOptional.filter(item => item !== path);
    return true;
  }

  function movePath(path, fromRequired) {
    if (!root.loaded || root.busy || !root.editable)
      return false;
    if (root.isProtected(path)) {
      root.error = I18n.tr("panels.umbriel.includes.error-protected");
      root.message = "";
      return false;
    }
    const target = fromRequired ? root.pendingOptional : root.pendingRequired;
    if (root.hasPath(target, path)) {
      root.error = I18n.tr("panels.umbriel.includes.error-duplicate");
      root.message = "";
      return false;
    }
    root.clearFeedback();
    const source = fromRequired ? root.pendingRequired : root.pendingOptional;
    const filtered = source.filter(item => item !== path);
    if (fromRequired) {
      root.pendingRequired = filtered;
      root.pendingOptional = target.concat([path]);
    } else {
      root.pendingOptional = filtered;
      root.pendingRequired = target.concat([path]);
    }
    return true;
  }

  function apply() {
    if (!root.canApply || root.busy)
      return;
    root.startApply(root.pendingRequired.slice(), root.pendingOptional.slice(), "apply");
  }

  function applyPrevious() {
    if (!root.canUndo || !root.previousLists || root.busy)
      return;
    root.startApply(root.previousLists.required.slice(), root.previousLists.optional.slice(), "undo");
  }

  function startApply(required, optional, mode) {
    if (root.busy)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel)
      return;
    root.busy = true;
    root.error = "";
    root.message = "";
    root.runningMode = mode;
    writeProcess.command = ["python3", root.script, "apply", "-", root.revision];
    writeProcess.payload = JSON.stringify({ "required": required, "optional": optional });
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
        root.error = readError.text.trim() || I18n.tr("panels.umbriel.includes.load-failed");
        return;
      }
      try {
        const data = JSON.parse(readOutput.text);
        if (data.revision !== root.revision)
          root.previousLists = null;
        root.acceptState(data, root.dirty);
      } catch (e) {
        root.error = I18n.tr("panels.umbriel.includes.load-failed") + ": " + String(e);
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
        root.error = writeError.text.trim() || I18n.tr("panels.umbriel.includes.apply-failed");
        return;
      }
      try {
        root.masterWritten(root);
        const previous = {
          "required": root.committedRequiredPaths.slice(),
          "optional": root.committedOptionalPaths.slice()
        };
        root.acceptState(JSON.parse(writeOutput.text));
        root.previousLists = previous;
        root.error = "";
        root.message = mode === "undo"
          ? I18n.tr("panels.umbriel.includes.restored")
          : I18n.tr("panels.umbriel.includes.saved");
      } catch (e) {
        root.error = I18n.tr("panels.umbriel.includes.reload-failed", { "error": String(e) });
        root.refresh();
      }
    }
  }
}
