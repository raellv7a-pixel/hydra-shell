pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets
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
      return catalog.map(item => Object.assign({
                                                 release: "",
                                                 submap: "",
                                                 compact: false
                                               }, item));
    const values = [];
    for (const item of catalog)
      values.push(Object.assign({
                                  release: "",
                                  submap: "",
                                  compact: false
                                }, item, draft.overrides[item.id] || {}));
    for (let i = 0; i < draft.custom.length; i++)
      values.push(Object.assign({
                                  release: "",
                                  submap: "",
                                  compact: false
                                }, draft.custom[i], {
                                  id: "custom." + i,
                                  category: "Personalizados"
                                }));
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

  function studioManagesProfile() {
    if (typeof ShortcutStudioStore === "undefined" || !ShortcutStudioStore || !ShortcutStudioStore.loaded)
      return false;
    const profiles = ShortcutStudioStore.profiles || [];
    return profiles.length > 0
      || String(ShortcutStudioStore.active || "") !== ""
      || String(ShortcutStudioStore.profileName || "") !== ""
      || String(ShortcutStudioStore.pending || "") !== "";
  }

  function legacyWriteAllowed() {
    if (!loaded || busy || externallyOwned || isPreserveMode() || isFirstRunPending())
      return false;
    if (studioManagesProfile() || owners.length > 0)
      return false;
    const integration = Settings.data && Settings.data.general ? Settings.data.general.umbrielKeybindIntegration : "";
    return integration === "recommended";
  }

  function init() {
    if (!Settings.isLoaded || loaded || busy)
      return;
    provisionAfterRead = false;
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

  function normalizeOptionalField(field, value, currentChord) {
    const text = typeof value === "string" ? value.trim() : null;
    if (field === "submap") {
      if (text === null || !Chords.isValidSubmap(text)) {
        error = I18n.tr("panels.umbriel.keybind-release-submap.binding-submap-invalid");
        return null;
      }
      return text;
    }
    if (field === "release") {
      if (text === null || !Chords.isValidRelease(text)) {
        error = I18n.tr("panels.umbriel.keybind-release-submap.release-invalid");
        return null;
      }
      if (!Chords.releaseAllowedForChord(text, currentChord)) {
        error = I18n.tr("panels.umbriel.keybind-release-submap.release-wheel");
        return null;
      }
      return text;
    }
    return value;
  }

  function compactBlockers(row) {
    const blockers = [];
    if (!row)
      return blockers;
    if (String(row.release || "") !== "")
      blockers.push("release");
    if (String(row.submap || "") !== "")
      blockers.push("submap");
    if (row.repeat !== true)
      blockers.push("repeat");
    if (row.allow_when_locked === true)
      blockers.push("allow_when_locked");
    if (row.allow_when_inhibited === true)
      blockers.push("allow_when_inhibited");
    if (Number(row.cooldown_ms || 0) !== 0)
      blockers.push("cooldown_ms");
    return blockers;
  }

  function compactBlockerLabel(field) {
    const labels = ({
      "release": "panels.umbriel.keybind-form.option-release",
      "submap": "panels.umbriel.keybind-form.option-submap",
      "repeat": "panels.umbriel.keybind-form.option-repeat",
      "allow_when_locked": "panels.umbriel.keybind-form.option-locked",
      "allow_when_inhibited": "panels.umbriel.keybind-form.option-inhibited",
      "cooldown_ms": "panels.umbriel.keybind-form.option-cooldown"
    });
    return labels[field] ? I18n.tr(labels[field]) : String(field);
  }

  function compactBlockerText(row) {
    return compactBlockers(row).map(field => compactBlockerLabel(field)).join(", ");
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
    if (!original || !["chord", "type", "action", "release", "submap", "repeat", "allow_when_locked", "allow_when_inhibited", "cooldown_ms", "compact"].includes(field))
      return;
    const current = root.rows.find(item => item.id === id) || original;
    if (field === "release" || field === "submap") {
      const normalized = normalizeOptionalField(field, value, current.chord);
      if (normalized === null)
        return;
      value = normalized;
    } else if (field === "compact") {
      value = value === true;
      if (value && compactBlockers(current).length > 0) {
        error = I18n.tr("panels.umbriel.keybind-form.incompatible-error", {
                          "options": compactBlockerText(current)
                        });
        return;
      }
    } else if (field === "chord" && current.release && !Chords.releaseAllowedForChord(current.release, value)) {
      error = I18n.tr("panels.umbriel.keybind-release-submap.release-wheel");
      return;
    }
    const updated = JSON.parse(JSON.stringify(draft));
    const override = updated.overrides[id] || {};
    const originalValue = field === "compact" ? original.compact === true : (original[field] === undefined ? "" : original[field]);
    if (value === originalValue)
      delete override[field];
    else
      override[field] = value;
    const effective = Object.assign({}, original, { compact: false }, override);
    if (field !== "compact" && effective.compact === true && compactBlockers(effective).length > 0)
      delete override.compact;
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
                          release: "",
                          submap: "",
                          repeat: false,
                          allow_when_locked: false,
                          allow_when_inhibited: false,
                          cooldown_ms: 0
                        });
    draft = updated;
    error = "";
  }

  function editCustom(index, field, value) {
    if (externallyOwned)
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    const custom = updated.custom[index];
    if (!custom)
      return;
    if (field === "release" || field === "submap") {
      const normalized = normalizeOptionalField(field, value, custom.chord);
      if (normalized === null)
        return;
      value = normalized;
    } else if (field === "compact") {
      value = value === true;
      if (value && compactBlockers(custom).length > 0) {
        error = I18n.tr("panels.umbriel.keybind-form.incompatible-error", {
                          "options": compactBlockerText(custom)
                        });
        return;
      }
    } else if (field === "chord" && custom.release && !Chords.releaseAllowedForChord(custom.release, value)) {
      error = I18n.tr("panels.umbriel.keybind-release-submap.release-wheel");
      return;
    }
    if (field === "compact") {
      if (value)
        custom.compact = true;
      else
        delete custom.compact;
    } else {
      custom[field] = value;
      if (custom.compact === true && compactBlockers(custom).length > 0)
        delete custom.compact;
    }
    draft = updated;
    error = "";
  }

  function removeCustom(index) {
    if (externallyOwned)
      return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.custom.splice(index, 1);
    draft = updated;
    error = "";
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
    if (!legacyWriteAllowed()) {
      error = StudioText.t("Legacy shortcut saving is unavailable. Review and apply shortcuts in Settings → Global Shortcuts.",
                           "A gravação legada de atalhos não está disponível. Revise e aplique os atalhos em Configurações → Atalhos Globais.");
      saveFailed(error);
      return;
    }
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
    if (!legacyWriteAllowed()) {
      error = StudioText.t("Recommended shortcuts are prepared as a draft. Review and apply them in Settings → Global Shortcuts.",
                           "Os atalhos recomendados são preparados como rascunho. Revise e aplique em Configurações → Atalhos Globais.");
      saveFailed(error);
      return;
    }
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
    if (busy || !legacyWriteAllowed()) {
      pendingEdgeApps = apps;
      return;
    }
    const serialized = JSON.stringify(apps);
    if (serialized === syncingEdgeApps && !error)
      return;
    busy = true;
    error = "";
    syncingEdgeApps = serialized;
    syncProcess.command = ["python3", script, "autosync", serialized];
    syncProcess.running = true;
  }

  function flushPendingEdgeSync() {
    if (busy || pendingEdgeApps === null || !legacyWriteAllowed())
      return;
    const apps = pendingEdgeApps;
    pendingEdgeApps = null;
    syncEdgeScratchpads(apps);
  }
  Connections {
    target: (typeof Settings !== "undefined" && Settings.data && Settings.data.edgeShelf) ? Settings.data.edgeShelf : null
    function onPinnedAppsChanged() {
      if (typeof CompositorService !== "undefined" && CompositorService.isUmbriel && Settings.isLoaded) {
        if (root.isFirstRunPending() || root.isPreserveMode() || root.studioManagesProfile())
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
      root.provisionAfterRead = false;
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
