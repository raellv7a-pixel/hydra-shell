pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "../../Modules/Panels/Settings/Tabs/Umbriel/Chords.js" as Chords

Singleton {
  id: root

  property var catalog: []
  property var ipc: ({})
  property var committed: ({ "version": 2, "overrides": {}, "custom": [] })
  property var draft: ({ "version": 2, "overrides": {}, "custom": [] })
  property var owners: []
  readonly property bool externallyOwned: owners.length > 0
  property var savingState: null
  property bool savingRecommended: false
  property bool provisionAfterRead: false
  property bool preserveLocalOnRead: false
  property bool loaded: false
  property bool busy: false
  property string error: ""
  property var pendingEdgeApps: null
  property string syncingEdgeApps: ""
  signal committedState
  signal saveFailed(string message)
  readonly property bool dirty: canonical(draft) !== canonical(committed)
  readonly property var catalogById: {
    const values = ({});
    for (const item of catalog)
      values[item.id] = item;
    return values;
  }
  readonly property var defaultChords: {
    const values = ({});
    for (const item of catalog)
      values[item.id] = item.chord;
    return values;
  }
  readonly property var rows: {
    if (externallyOwned)
      return catalog.map(item => Object.assign({}, item));
    const values = [];
    for (const item of catalog)
      values.push(Object.assign({}, item, draft.overrides[item.id] || {}));
    for (let i = 0; i < draft.custom.length; i++)
    values.push(Object.assign({
                                id: "custom." + i,
                                category: "Personalizados"
                              }, draft.custom[i]));
    return Chords.adoptSwitcherDefaults(values, draft.overrides);
  }
  readonly property var conflicts: Chords.conflicts(rows)
  readonly property bool hasConflicts: Object.keys(conflicts).length > 0

  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_keybinds.py"
  function canonical(state) {
    function sorted(value) {
      if (Array.isArray(value)) return value.map(sorted);
      if (value !== null && typeof value === "object") {
        const object = {};
        for (const key of Object.keys(value).sort()) object[key] = sorted(value[key]);
        return object;
      }
      return value;
    }
    return JSON.stringify(sorted(state));
  }


  function isFirstRunPending() {
    return Settings.shouldOpenSetupWizard || (Settings.data && Settings.data.onboardingVersion < Settings.currentOnboardingVersion);
  }

  function isPreserveMode() {
    return (Settings.data && Settings.data.general && Settings.data.general.umbrielKeybindIntegration === "preserve");
  }

  function init() {
    if (!Settings.isLoaded || loaded || busy)
      return;
    provisionAfterRead = !isFirstRunPending() && !isPreserveMode();
    refresh();
  }

  function refresh() {
    if (busy)
      return;
    busy = true;
    error = "";
    loadProcess.running = true;
  }

  function refreshForOnboarding() {
    if (busy)
      return;
    preserveLocalOnRead = loaded && dirty;
    provisionAfterRead = false;
    refresh();
  }

  function rebind(id, value) {
    if (externallyOwned)
      return;
    const normalized = Chords.normalize(value);
    if (!normalized) {
      error = I18n.tr("panels.umbriel.keybind-invalid-chord-value", {
                        "value": value
                      });
      return;
    }
    editBind(id, "chord", normalized);
  }

  function editBind(id, field, value) {
    if (externallyOwned)
      return;
    if (id.startsWith("custom.")) {
      editCustom(Number(id.slice(7)), field, value);
      return;
    }
    const original = catalog.find(item => item.id === id);
    if (!original || !["chord", "type", "action", "repeat", "allow_when_locked", "allow_when_inhibited", "cooldown_ms"].includes(field))
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    const override = updated.overrides[id] || {};
    if (value === original[field])
      delete override[field];
    else
      override[field] = value;
    if (Object.keys(override).length)
      updated.overrides[id] = override;
    else
      delete updated.overrides[id];
    draft = updated;
    error = "";
  }

  function restoreBind(id) {
    if (externallyOwned || id.startsWith("custom."))
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    delete updated.overrides[id];
    draft = updated;
    error = "";
  }

  function addCustom() {
    if (externallyOwned)
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.custom.push({
                          label: I18n.tr("panels.umbriel.keybind-custom-default-label"),
                          chord: "",
                          type: "command",
                          action: "",
                          repeat: false,
                          allow_when_locked: false,
                          allow_when_inhibited: false,
                          cooldown_ms: 0
                        });
    draft = updated;
  }

  function editCustom(index, field, value) {
    if (externallyOwned)
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    if (!updated.custom[index])
      return;
    updated.custom[index][field] = value;
    draft = updated;
    error = "";
  }

  function removeCustom(index) {
    if (externallyOwned)
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.custom.splice(index, 1);
    draft = updated;
  }

  function revert() {
    draft = JSON.parse(JSON.stringify(committed));
    error = "";
  }
  function restoreDefaults() {
    if (externallyOwned)
      return;
    draft = { version: 2, overrides: {}, custom: [] };
    error = "";
  }

  function save() {
    if (!loaded || busy || !dirty || hasConflicts || externallyOwned)
      return;
    savingState = JSON.parse(JSON.stringify(draft));
    savingRecommended = false;
    busy = true;
    error = "";
    saveProcess.command = ["python3", script, "save", JSON.stringify(savingState), JSON.stringify(committed)];
    saveProcess.running = true;
  }

  function commitRecommended() {
    if (!loaded || busy || externallyOwned)
      return;
    savingState = JSON.parse(JSON.stringify(committed));
    savingRecommended = true;
    busy = true;
    error = "";
    saveProcess.command = ["python3", script, "save", JSON.stringify(savingState), JSON.stringify(committed)];
    saveProcess.running = true;
  }

  function syncEdgeScratchpads(pinnedApps) {
    const apps = Array.from(pinnedApps || []);
    if (isFirstRunPending() || isPreserveMode() || externallyOwned) {
      pendingEdgeApps = apps;
      return;
    }
    if (busy) {
      pendingEdgeApps = apps;
      return;
    }
    const serialized = JSON.stringify(apps);
    if (serialized === syncingEdgeApps && !error)
      return;
    busy = true;
    error = "";
    syncingEdgeApps = serialized;
    syncProcess.command = ["python3", script, "sync", serialized];
    syncProcess.running = true;
  }

  function flushPendingEdgeSync() {
    if (busy || pendingEdgeApps === null || isFirstRunPending() || isPreserveMode() || externallyOwned)
      return;
    const apps = pendingEdgeApps;
    pendingEdgeApps = null;
    syncEdgeScratchpads(apps);
  }
  Connections {
    target: (typeof Settings !== "undefined" && Settings.data && Settings.data.edgeShelf) ? Settings.data.edgeShelf : null
    function onPinnedAppsChanged() {
      if (typeof CompositorService !== "undefined" && CompositorService.isUmbriel && Settings.isLoaded) {
        if (root.isFirstRunPending() || root.isPreserveMode())
          return;
        root.syncEdgeScratchpads(Settings.data.edgeShelf.pinnedApps);
      }
    }
  }

  Component.onCompleted: init()
  Connections {
    target: Settings
    function onSettingsLoaded() { root.init(); }
  }

  Process {
    id: provision
    stderr: StdioCollector {
      id: provisionError
    }
    onExited: code => {
      root.busy = false;
      if (code !== 0)
      root.error = provisionError.text.trim() || "Falha ao instalar atalhos Umbriel";
      else
      root.refresh();
      root.flushPendingEdgeSync();
    }
  }

  Process {
    id: loadProcess
    command: ["python3", root.script, "state"]
    stdout: StdioCollector {
      id: loadOutput
    }
    stderr: StdioCollector {
      id: loadError
    }
    onExited: code => {
      root.busy = false;
      if (code !== 0) {
        root.provisionAfterRead = false;
        root.preserveLocalOnRead = false;
        root.error = loadError.text.trim() || "Falha ao carregar atalhos";
        root.flushPendingEdgeSync();
        return;
      }
      try {
        const data = JSON.parse(loadOutput.text);
        root.catalog = data.catalog || [];
        root.ipc = data.ipc || {};
        root.owners = data.owners || [];
        if (!root.preserveLocalOnRead) {
          root.committed = data.state || { version: 2, overrides: {}, custom: [] };
          root.draft = JSON.parse(JSON.stringify(root.committed));
        }
        root.loaded = true;
      } catch (e) {
        root.provisionAfterRead = false;
        root.error = I18n.tr("panels.umbriel.store-read-failed", {
                             "error": String(e)
                           });
      }
      root.preserveLocalOnRead = false;
      const shouldProvision = root.provisionAfterRead && !root.externallyOwned && !root.isFirstRunPending() && !root.isPreserveMode();
      root.provisionAfterRead = false;
      if (shouldProvision && root.loaded && !root.error) {
        root.busy = true;
        provision.command = ["python3", root.script, "provision"];
        provision.running = true;
      }
      root.flushPendingEdgeSync();
    }
  }

  Process {
    id: saveProcess
    stdout: StdioCollector {
      id: saveOutput
    }
    stderr: StdioCollector {
      id: saveError
    }
    onExited: code => {
      root.busy = false;
      if (code !== 0) {
        root.savingState = null;
        root.savingRecommended = false;
        root.error = saveError.text.trim() || I18n.tr("panels.umbriel.store-validation-failed");
        root.saveFailed(root.error);
        root.flushPendingEdgeSync();
        return;
      }
      root.committed = root.savingState;
      if (!root.savingRecommended)
        root.draft = JSON.parse(JSON.stringify(root.savingState));
      root.savingRecommended = false;
      root.savingState = null;
      root.error = "";
      root.committedState();
      root.flushPendingEdgeSync();
    }
  }

  Process {
    id: syncProcess
    stderr: StdioCollector {
      id: syncError
    }
    onExited: code => {
      root.busy = false;
      if (code !== 0) {
        root.error = syncError.text.trim() || "Falha ao sincronizar scratchpads Edge";
      } else {
        root.error = "";
      }
      root.flushPendingEdgeSync();
    }
  }
}
