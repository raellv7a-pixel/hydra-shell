pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Singleton {
  id: root
  property var committed: ({})
  property var draft: ({})
  property var owners: []
  property var sectionOwners: ({})
  property string revision: ""
  property bool loaded: false
  property bool busy: false
  property string error: ""
  readonly property bool dirty: loaded && JSON.stringify(draft) !== JSON.stringify(committed)
  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_settings.py"

  function isOwned(units) {
    if (typeof units === "string")
      return (sectionOwners[units] || []).length > 0;
    for (const unit of units || []) {
      if ((sectionOwners[unit] || []).length > 0)
        return true;
    }
    return false;
  }

  function refresh() {
    if (busy) return;
    busy = true;
    error = "";
    readProcess.running = true;
  }
  function updateOverview(field, value) {
    if (!loaded || busy || isOwned("overview")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.overview[field] = value;
    draft = updated;
  }
  function updateOverviewSpread(field, value) {
    if (!loaded || busy || isOwned("overview")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    if (!updated.overview.spread)
      updated.overview.spread = {};
    updated.overview.spread[field] = value;
    draft = updated;
  }
  function updateWorkspaces(field, value) {
    if (!loaded || busy || isOwned("workspaces")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.workspaces[field] = value;
    draft = updated;
  }
  function updateInputFocus(field, value) {
    if (!loaded || busy || isOwned("input.focus")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.input.focus[field] = value;
    draft = updated;
  }
  function clearInputFocusField(field) {
    if (!loaded || busy || isOwned("input.focus")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    delete updated.input.focus[field];
    draft = updated;
  }
  function updateCorner(corner, field, value) {
    if (!loaded || busy || isOwned("hot_corners")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.hot_corners[corner][field] = value;
    draft = updated;
  }
  function updateSharingConfirmation(confirmed) {
    if (!loaded || busy || isOwned("screencast")) return;
    const updated = JSON.parse(JSON.stringify(draft));
    updated.screencast.disable_dynamic_confirmation = !confirmed;
    draft = updated;
  }
  function revert() {
    if (busy) return;
    draft = JSON.parse(JSON.stringify(committed));
    error = "";
  }
  function save() {
    if (!loaded || busy || !dirty) return;
    busy = true;
    error = "";
    writeProcess.command = ["python3", script, "save", JSON.stringify(draft), revision];
    writeProcess.running = true;
  }
  function accept(payload) {
    owners = payload.owners || [];
    sectionOwners = payload.sectionOwners || ({});
    revision = payload.revision || "";
    committed = payload.state;
    draft = JSON.parse(JSON.stringify(payload.state));
    loaded = true;
  }
  Process {
    id: readProcess
    command: ["python3", root.script, "state"]
    stdout: StdioCollector { id: readOutput }
    stderr: StdioCollector { id: readError }
    onExited: code => {
      root.busy = false;
      if (code !== 0) { root.error = readError.text.trim(); return; }
      try { root.accept(JSON.parse(readOutput.text)); }
      catch (e) { root.error = I18n.tr("panels.umbriel.store-load-failed", { "error": String(e) }); }
    }
  }
  Process {
    id: writeProcess
    stdout: StdioCollector { id: writeOutput }
    stderr: StdioCollector { id: writeError }
    onExited: code => {
      root.busy = false;
      if (code !== 0) { root.error = writeError.text.trim() || I18n.tr("panels.umbriel.store-validation-failed"); return; }
      try { root.accept(JSON.parse(writeOutput.text)); }
      catch (e) { root.error = I18n.tr("panels.umbriel.store-reload-failed", { "error": String(e) }); root.refresh(); }
    }
  }
}
