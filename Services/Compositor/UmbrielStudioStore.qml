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
  property bool busy: false
  property string error: ""

  signal openPage(string name)

  readonly property bool dirty: loaded && Studio.canonical(draft) !== Studio.canonical(committed)
  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_studio.py"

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
        if (value !== "" && (key === value || key.startsWith(value + "."))) {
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
    if (root.busy)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel) {
      root.loaded = false;
      return;
    }
    root.busy = true;
    root.error = "";
    readProcess.running = true;
  }

  function revert() {
    if (root.busy)
      return;
    root.draft = Studio.clone(root.committed);
    root.error = "";
  }

  function save() {
    if (!root.loaded || root.busy || !root.dirty)
      return;
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel)
      return;
    root.busy = true;
    root.error = "";
    writeProcess.command = ["python3", root.script, "save", JSON.stringify(root.draft), root.revision];
    writeProcess.running = true;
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

  function _pathConflicts(path, value) {
    const exact = root.owned || ({});
    const coexistList = ["window_rule", "layer_rule", "scratchpad", "workspace", "input.device", "security_context_rule"];
    const container = coexistList.indexOf(path) !== -1;
    if (Object.prototype.hasOwnProperty.call(exact, path))
      return true;
    if (root._ancestorOwned(path))
      return true;
    if (Studio.isPlainObject(value)) {
      const leaves = [];
      root._collectLeafPaths(value, path, leaves);
      for (const leaf of leaves) {
        if (Object.prototype.hasOwnProperty.call(exact, leaf) || root._ancestorOwned(leaf))
          return true;
      }
      return false;
    }
    return root._hasOwnedDescendant(path, container);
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
    if (!root.loaded || root.busy || key === "")
      return;
    if (value !== undefined) {
      const listOwner = root._listConflictOwner(key, value);
      if (listOwner !== "" || root._pathConflicts(key, value)) {
        const owner = listOwner !== "" ? listOwner : (root.ownerOf(key) || I18n.tr("studio.store.external-owner"));
        root.error = I18n.tr("studio.store.owned-field", { "path": key, "owner": owner });
        return;
      }
    }
    root.draft = Studio.updated(root.draft, key, value);
    root.error = "";
  }

  function accept(payload) {
    const data = payload || ({});
    root.draft = Studio.clone(data.draft || ({}));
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
    root.loaded = true;
    root.error = "";
  }

  Process {
    id: readProcess
    command: ["python3", root.script, "state"]
    stdout: StdioCollector { id: readOutput }
    stderr: StdioCollector { id: readError }
    onExited: code => {
      root.busy = false;
      if (code !== 0) {
        root.error = readError.text.trim() || I18n.tr("studio.store.load-failed", { "error": "?" });
        return;
      }
      try {
        root.accept(JSON.parse(readOutput.text));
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
      root.busy = false;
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
