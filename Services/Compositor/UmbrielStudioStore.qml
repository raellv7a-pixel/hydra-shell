pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../../Modules/Panels/Settings/Tabs/Umbriel/Studio.js" as Studio

Singleton {
  id: root

  property var draft: ({})
  property var committed: ({})
  property var options: []
  property string schemaVersion: ""
  property var owned: ({})
  property var ownedPaths: ({})
  property var ownedWorkspaceNames: ({})
  property var ownedWorkspaceIndexes: ({})
  property var ownedKeybinds: ({})
  property var ownedScratchpads: ({})
  property var ownedDevices: ({})
  property var files: []
  property int ownedCount: 0
  property string configDir: ""
  property string masterFile: ""
  property string ownedFile: ""
  property string revision: ""
  property bool loaded: false
  property bool _busy: false
  readonly property bool busy: root._busy || root.transactionBusy
  property string error: ""
  property var outputTransaction: null
  property string transactionError: ""
  property int confirmationRemainingSeconds: 0
  property bool transactionBusy: false
  property bool _preserveDraftOnTransaction: false
  property bool _preserveDraftOnRefresh: false
  property bool _refreshAfterRecover: false
  property string _transactionCommand: ""
  property string _verifyCommand: ""
  property bool _verifyKeepDraft: false
  property string _verifyMessage: ""
  property double _rollbackRetryAt: 0

  signal openPage(string name)

  readonly property bool dirty: loaded && Studio.canonical(draft) !== Studio.canonical(committed)
  readonly property bool outputPending: root.outputTransaction !== null
    && root.outputTransaction !== undefined
    && root.outputTransaction.active !== false
  readonly property bool outputConfirming: root.outputPending
    && String(root.outputTransaction.state || "") === "confirming"
  readonly property bool outputRollbackFailed: root.outputPending
    && String(root.outputTransaction.state || "") === "rollback_failed"
  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_studio.py"
  readonly property var outputLayoutFields: ["enabled", "mode", "position", "scale", "transform"]

  Component.onCompleted: {
    if (typeof CompositorService !== "undefined" && CompositorService.isUmbriel) {
      root._busy = true;
      recoverProcess.running = true;
    }
  }

  function isOwned(path) {
    if (path === undefined || path === null)
      return false;
    // Prefixes are for page notices; a sibling field remains editable.
    return Object.prototype.hasOwnProperty.call(root.owned, String(path));
  }

  function ownerOf(path) {
    const key = String(path === undefined || path === null ? "" : path);
    if (Object.prototype.hasOwnProperty.call(root.owned, key))
      return root.owned[key];
    const paths = root.ownedPaths || ({});
    return Object.prototype.hasOwnProperty.call(paths, key) ? paths[key] : "";
  }

  function ownersFor(prefixes) {
    const result = [];
    const paths = root.ownedPaths || ({});
    const list = Array.isArray(prefixes) ? prefixes : [prefixes];
    for (const key of Object.keys(paths)) {
      let matches = false;
      for (const prefix of list) {
        const value = String(prefix === undefined || prefix === null ? "" : prefix);
        if (value !== "" && key === value) {
          matches = true;
          break;
        }
        if (value !== "" && value.indexOf("environment.") !== 0
            && key.startsWith(value + ".")) {
          matches = true;
          break;
        }
      }
      if (!matches)
        continue;
      const owner = paths[key];
      if (owner && result.indexOf(owner) === -1)
        result.push(owner);
    }
    return result.sort();
  }

  function refresh() {
    if (root.transactionBusy)
      return;
    if (root._busy) {
      if (recoverProcess.running)
        root._refreshAfterRecover = true;
      return;
    }
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel) {
      root.loaded = false;
      return;
    }
    root._busy = true;
    root.error = "";
    readProcess.running = true;
  }

  function refreshKeepingDraft() {
    if (!root.loaded || root._busy || root.transactionBusy)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel)
      return;
    root._preserveDraftOnRefresh = true;
    root._busy = true;
    root.error = "";
    readProcess.running = true;
  }

  function revert() {
    if (root._busy || root.transactionBusy)
      return;
    root.draft = Studio.clone(root.committed);
    root.error = "";
  }

  function save() {
    if (!root.loaded || root._busy || root.transactionBusy || root.outputPending || !root.dirty)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel)
      return;
    root._busy = true;
    root.error = "";
    writeProcess.command = ["python3", root.script, "save", JSON.stringify(root.draft), root.revision];
    writeProcess.running = true;
  }

  function _outputDeadlineReached() {
    const expiresAt = Number(root.outputTransaction && root.outputTransaction.expiresAt
                             ? root.outputTransaction.expiresAt : 0);
    return expiresAt <= 0 || expiresAt <= Date.now() / 1000;
  }

  function tickOutputConfirmation() {
    if (!root.outputConfirming || root.transactionBusy)
      return;
    const expiresAt = Number(root.outputTransaction && root.outputTransaction.expiresAt
                             ? root.outputTransaction.expiresAt : 0);
    const remaining = expiresAt > 0 ? Math.max(0, Math.ceil(expiresAt - Date.now() / 1000)) : 0;
    root.confirmationRemainingSeconds = remaining;
    if (remaining <= 0) {
      if (root._busy)
        return;
      const now = Date.now();
      if (now < root._rollbackRetryAt)
        return;
      root._rollbackRetryAt = now + 2000;
      root.rollbackOutputChanges();
    }
  }

  function confirmOutputChanges() {
    if (!root.outputConfirming || root.transactionBusy || root._busy)
      return;
    root._beginTransactionCommand("confirm-output");
  }

  function rollbackOutputChanges() {
    if (!root.outputPending || root.transactionBusy || root._busy)
      return;
    root._beginTransactionCommand("rollback-output");
  }

  function _beginTransactionCommand(command) {
    if (root._busy || root.transactionBusy)
      return;
    root._preserveDraftOnTransaction = root.dirty;
    root._transactionCommand = command;
    root._rollbackRetryAt = 0;
    root.transactionBusy = true;
    root.transactionError = "";
    transactionProcess.command = ["python3", root.script, command];
    transactionProcess.running = true;
  }

  function _verifyTransactionFailure(command, keepDraft, message) {
    const text = String(message || "") || I18n.tr("studio.store.validation-failed");
    root.transactionError = text;
    root._verifyCommand = command;
    root._verifyKeepDraft = keepDraft === true;
    root._verifyMessage = text;
    root.transactionBusy = true;
    verifyProcess.command = ["python3", root.script, "state"];
    verifyProcess.running = true;
  }

  function _applyTransactionPayload(payload, command, keepDraft) {
    const data = payload || ({});
    let preserved = null;
    if (keepDraft === true) {
      preserved = Studio.clone(root.draft || ({}));
      if (command === "rollback-output") {
        const source = Studio.isPlainObject(data.draft) ? data.draft : {};
        if (Object.prototype.hasOwnProperty.call(source, "output"))
          preserved["output"] = Studio.clone(source["output"]);
        else
          delete preserved["output"];
      }
    }
    root.accept(data, preserved !== null, preserved);
  }

  function _ancestorOwned(path) {
    const exact = root.owned || ({});
    let current = path;
    while (current.indexOf(".") > 0) {
      current = current.slice(0, current.lastIndexOf("."));
      if (Object.prototype.hasOwnProperty.call(exact, current))
        return true;
    }
    return false;
  }

  function _hasOwnedDescendant(path, allowCoexist) {
    if (allowCoexist)
      return false;
    const exact = root.owned || ({});
    const prefix = path + ".";
    for (const key of Object.keys(exact)) {
      if (key.startsWith(prefix))
        return true;
    }
    return false;
  }

  function _collectLeafPaths(value, prefix, out) {
    if (Studio.isPlainObject(value)) {
      for (const key of Object.keys(value)) {
        const next = prefix === "" ? key : prefix + "." + key;
        if (Studio.isPlainObject(value[key]))
          root._collectLeafPaths(value[key], next, out);
        else
          out.push(next);
      }
      return;
    }
    out.push(prefix);
  }

  function _ownedLeafAtOrAbove(path) {
    const exact = root.owned || ({});
    let current = String(path === undefined || path === null ? "" : path);
    if (current.indexOf("environment.") === 0) {
      // Environment variable names may contain dots; only the exact key is owned.
      return Object.prototype.hasOwnProperty.call(exact, current) ? current : "";
    }
    while (current !== "") {
      if (Object.prototype.hasOwnProperty.call(exact, current))
        return current;
      const dot = current.lastIndexOf(".");
      if (dot < 0)
        break;
      current = current.slice(0, dot);
    }
    return "";
  }

  function _conflictingLeaf(path, value) {
    const direct = root._ownedLeafAtOrAbove(path);
    if (direct !== "" || path.startsWith("environment."))
      return direct;
    if (Studio.isPlainObject(value)) {
      const leaves = [];
      root._collectLeafPaths(value, path, leaves);
      for (const leaf of leaves) {
        const ownedLeaf = root._ownedLeafAtOrAbove(leaf);
        if (ownedLeaf !== "")
          return ownedLeaf;
      }
      return "";
    }
    const coexistList = ["window_rule", "layer_rule", "scratchpad", "workspace", "input.device", "security_context_rule"];
    const container = coexistList.indexOf(path) !== -1;
    if (!container && root._hasOwnedDescendant(path, false)) {
      const exact = root.owned || ({});
      const prefix = path + ".";
      for (const key of Object.keys(exact)) {
        if (key.startsWith(prefix))
          return key;
      }
      return path;
    }
    return "";
  }

  function _pathConflicts(path, value) {
    return root._conflictingLeaf(path, value) !== "";
  }

  function _outputLayoutConflict(path, value) {
    if (path !== "output" || !Studio.isPlainObject(value))
      return "";
    for (const name of Object.keys(value)) {
      const monitor = value[name];
      if (!Studio.isPlainObject(monitor))
        continue;
      for (const field of root.outputLayoutFields) {
        if (Object.prototype.hasOwnProperty.call(monitor, field))
          return "output." + name + "." + field;
      }
    }
    return "";
  }

  function _updateEnvironmentPath(key, value) {
    const name = key.slice("environment.".length);
    if (name === "")
      return false;
    const current = Studio.isPlainObject(root.draft.environment)
      ? Studio.clone(root.draft.environment) : ({});
    if (value === undefined)
      delete current[name];
    else
      Studio.put(current, name, Studio.clone(value));
    root.draft = Studio.updated(root.draft, "environment", Object.keys(current).length > 0 ? current : undefined);
    return true;
  }

  // Monitor names can contain dots and even end in a schema key.
  // Never infer the name by splitting a serialized path.
  function setOutput(name, suffix, value) {
    if (!root.loaded || root.busy || !name || (!suffix && value !== undefined))
      return false;
    if (value !== undefined) {
      const path = "output." + name + "." + suffix;
      if (root.outputLayoutFields.includes(suffix) || root.isOwned(path)) {
        const owner = root.ownerOf(path) || I18n.tr("panels.display.monitor-layout-group");
        root.error = I18n.tr("studio.store.owned-field", { "path": path, "owner": owner });
        return false;
      }
    }
    const outputs = root.draft.output || {};
    const existing = Object.prototype.hasOwnProperty.call(outputs, name) ? outputs[name] : {};
    const next = suffix ? Studio.updated(existing, suffix, value) : {};
    const draft = Object.assign({}, root.draft);
    const updated = Object.assign(Object.create(null), outputs);
    if (Object.keys(next).length)
      updated[name] = next;
    else
      delete updated[name];
    if (Object.keys(updated).length)
      draft.output = updated;
    else
      delete draft.output;
    root.draft = draft;
    root.error = "";
    return true;
  }

  function _reservedScratchpadName(name) {
    return name === "hydra-default" || name.startsWith("hydra-edge-");
  }

  function _listConflictOwner(path, value) {
    if (!Array.isArray(value)) {
      if (path === "keybinds" && Studio.isPlainObject(value)) {
        const ownedMap = root.ownedKeybinds || ({});
        for (const chord of Object.keys(value)) {
          if (Object.prototype.hasOwnProperty.call(ownedMap, chord))
            return ownedMap[chord] || I18n.tr("studio.store.external-owner");
        }
      } else if (path.indexOf("keybinds.") === 0) {
        const chord = path.slice("keybinds.".length);
        const ownedMap = root.ownedKeybinds || ({});
        if (Object.prototype.hasOwnProperty.call(ownedMap, chord))
          return ownedMap[chord] || I18n.tr("studio.store.external-owner");
      }
      return "";
    }
    if (path === "scratchpad") {
      const ownedMap = root.ownedScratchpads || ({});
      for (const item of value) {
        const name = item && typeof item.name === "string" ? item.name : "";
        if (name === "")
          continue;
        if (root._reservedScratchpadName(name))
          return "Hydra Edge Shelf";
        if (Object.prototype.hasOwnProperty.call(ownedMap, name))
          return ownedMap[name] || I18n.tr("studio.store.external-owner");
      }
    } else if (path === "workspace") {
      const names = root.ownedWorkspaceNames || ({});
      const indexes = root.ownedWorkspaceIndexes || ({});
      for (const item of value) {
        if (!item)
          continue;
        if (typeof item.name === "string" && names[item.name])
          return names[item.name];
        if (typeof item.index === "number") {
          const token = String(item.index) + "@" + (typeof item.output === "string" ? item.output : "");
          if (indexes[token])
            return indexes[token];
        }
      }
    } else if (path === "input.device") {
      const ownedMap = root.ownedDevices || ({});
      for (const item of value) {
        const name = item && typeof item.name === "string" ? item.name : "";
        if (name === "")
          continue;
        if (Object.prototype.hasOwnProperty.call(ownedMap, name))
          return ownedMap[name] || I18n.tr("studio.store.external-owner");
      }
    }
    return "";
  }

  function set(path, value) {
    const key = String(path === undefined || path === null ? "" : path);
    if (!root.loaded || root._busy || root.transactionBusy || key === "")
      return;
    if (value !== undefined) {
      const listOwner = root._listConflictOwner(key, value);
      if (listOwner !== "") {
        root.error = I18n.tr("studio.store.owned-field", { "path": key, "owner": listOwner });
        return;
      }
      const layoutPath = root._outputLayoutConflict(key, value);
      if (layoutPath !== "") {
        const owner = root.ownerOf(layoutPath) || I18n.tr("panels.display.monitor-layout-group");
        root.error = I18n.tr("studio.store.owned-field", { "path": layoutPath, "owner": owner });
        return;
      }
      const conflictPath = root._conflictingLeaf(key, value);
      if (conflictPath !== "") {
        const owner = root.ownerOf(conflictPath) || I18n.tr("studio.store.external-owner");
        root.error = I18n.tr("studio.store.owned-field", { "path": conflictPath, "owner": owner });
        return;
      }
    }
    if (key.indexOf("environment.") === 0) {
      if (!root._updateEnvironmentPath(key, value))
        return;
    } else {
      root.draft = Studio.updated(root.draft, key, value);
    }
    root.error = "";
  }

  function accept(payload, keepDraft, preservedDraft) {
    const data = payload || ({});
    if (keepDraft === true) {
      if (preservedDraft !== undefined && preservedDraft !== null)
        root.draft = Studio.clone(preservedDraft);
    } else {
      root.draft = Studio.clone(data.draft || ({}));
    }
    root.committed = Studio.clone(data.committed || data.draft || ({}));
    root.options = data.options || [];
    root.schemaVersion = data.schemaVersion || "";
    root.owned = data.owned || ({});
    root.ownedPaths = data.ownedPaths || data.owned || ({});
    root.ownedWorkspaceNames = data.ownedWorkspaceNames || ({});
    root.ownedWorkspaceIndexes = data.ownedWorkspaceIndexes || ({});
    root.ownedKeybinds = data.ownedKeybinds || ({});
    root.ownedScratchpads = data.ownedScratchpads || ({});
    root.ownedDevices = data.ownedDevices || ({});
    root.files = data.files || [];
    root.ownedCount = data.ownedCount || 0;
    root.configDir = data.configDir || "";
    root.masterFile = data.masterFile || "";
    root.ownedFile = data.ownedFile || "";
    root.revision = data.revision || "";
    root.outputTransaction = data.outputTransaction || null;
    root.transactionError = root.outputTransaction && root.outputTransaction.error
      ? String(root.outputTransaction.error) : "";
    root.confirmationRemainingSeconds = root.outputConfirming
      ? Math.max(0, Number(root.outputTransaction.remainingSeconds || 0)) : 0;
    root._rollbackRetryAt = 0;
    root.loaded = true;
    root.error = "";
    if (root.outputConfirming)
      root.tickOutputConfirmation();
  }

  Timer {
    id: confirmationTimer
    interval: 250
    repeat: true
    running: root.outputConfirming && !root.transactionBusy
    onTriggered: root.tickOutputConfirmation()
  }

  Process {
    id: recoverProcess
    command: ["python3", root.script, "recover"]
    stdout: StdioCollector { id: recoverOutput }
    stderr: StdioCollector { id: recoverError }
    onExited: code => {
      root._busy = false;
      if (code === 0) {
        try {
          const payload = JSON.parse(recoverOutput.text || "{}");
          if (payload && payload.state)
            root.accept(payload.state);
        } catch (e) {
          root.error = I18n.tr("studio.store.load-failed", { "error": String(e) });
        }
      } else {
        root.error = recoverError.text.trim() || I18n.tr("studio.store.load-failed", { "error": "?" });
      }
      const refreshPending = root._refreshAfterRecover;
      root._refreshAfterRecover = false;
      if (refreshPending || (!root.loaded && !root.error))
        root.refresh();
    }
  }

  Process {
    id: transactionProcess
    stdout: StdioCollector { id: transactionOutput }
    stderr: StdioCollector { id: transactionErrorOutput }
    onExited: code => {
      const keepDraft = root._preserveDraftOnTransaction;
      const command = root._transactionCommand;
      root._preserveDraftOnTransaction = false;
      root._transactionCommand = "";
      if (code !== 0) {
        root._verifyTransactionFailure(command, keepDraft, transactionErrorOutput.text.trim());
        return;
      }
      try {
        const payload = JSON.parse(transactionOutput.text || "{}");
        root._applyTransactionPayload(payload, command, keepDraft);
      } catch (e) {
        root._verifyTransactionFailure(command, keepDraft,
                                       I18n.tr("studio.store.reload-failed", { "error": String(e) }));
        return;
      }
      root.transactionBusy = false;
      if (root.outputConfirming)
        root.tickOutputConfirmation();
    }
  }

  Process {
    id: verifyProcess
    stdout: StdioCollector { id: verifyOutput }
    stderr: StdioCollector { id: verifyError }
    onExited: code => {
      const command = root._verifyCommand;
      const keepDraft = root._verifyKeepDraft;
      const message = root._verifyMessage;
      root._verifyCommand = "";
      root._verifyKeepDraft = false;
      root._verifyMessage = "";
      var payload = null;
      if (code === 0) {
        try {
          payload = JSON.parse(verifyOutput.text || "{}");
        } catch (e) {
          payload = null;
        }
      }
      if (payload) {
        try {
          root._applyTransactionPayload(payload, command, keepDraft);
          if (root.outputConfirming && message !== "")
            root.transactionError = message;
        } catch (e) {
          root.transactionError = message || I18n.tr("studio.store.reload-failed", { "error": String(e) });
        }
      } else {
        root.transactionError = message || verifyError.text.trim()
          || I18n.tr("studio.store.load-failed", { "error": "?" });
      }
      if (root.outputConfirming && root._outputDeadlineReached())
        root._rollbackRetryAt = Date.now() + 2000;
      root.transactionBusy = false;
      if (root.outputConfirming)
        root.tickOutputConfirmation();
    }
  }

  Process {
    id: readProcess
    command: ["python3", root.script, "state"]
    stdout: StdioCollector { id: readOutput }
    stderr: StdioCollector { id: readError }
    onExited: code => {
      const keepDraft = root._preserveDraftOnRefresh;
      root._preserveDraftOnRefresh = false;
      root._busy = false;
      if (code !== 0) {
        root.error = readError.text.trim() || I18n.tr("studio.store.load-failed", { "error": "?" });
        return;
      }
      try {
        root.accept(JSON.parse(readOutput.text), keepDraft);
      } catch (e) {
        root.error = I18n.tr("studio.store.load-failed", { "error": String(e) });
      }
    }
  }

  Process {
    id: writeProcess
    stdout: StdioCollector { id: writeOutput }
    stderr: StdioCollector { id: writeError }
    onExited: code => {
      root._busy = false;
      if (code !== 0) {
        root.error = writeError.text.trim() || I18n.tr("studio.store.validation-failed");
        return;
      }
      try {
        root.accept(JSON.parse(writeOutput.text));
      } catch (e) {
        root.error = I18n.tr("studio.store.reload-failed", { "error": String(e) });
        root.refresh();
      }
    }
  }
}
