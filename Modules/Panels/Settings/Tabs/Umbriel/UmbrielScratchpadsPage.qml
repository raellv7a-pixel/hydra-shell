pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Studio.js" as Studio
import "UmbrielPadLogic.js" as PadLogic
import "ScratchpadShortcutBridge.js" as ShortcutBridge
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets

UmbrielStudioPage {
  id: root

  readonly property var draft: root.store.draft || ({})
  readonly property var pads: Array.isArray(root.draft.scratchpad) ? root.draft.scratchpad : []
  readonly property var rules: Array.isArray(root.draft.window_rule) ? root.draft.window_rule : []
  readonly property var keybinds: root.draft.keybinds && typeof root.draft.keybinds === "object" && !Array.isArray(root.draft.keybinds)
                                  ? root.draft.keybinds : ({})
  readonly property bool profileEditable: typeof ShortcutStudioStore !== "undefined"
                                          && ShortcutStudioStore.loaded === true
                                          && ShortcutStudioStore.editable === true
                                          && Array.isArray(ShortcutStudioStore.rows)
  readonly property var profileRows: root.profileEditable ? ShortcutStudioStore.rows : []
  readonly property bool profileBusy: root.profileEditable && ShortcutStudioStore.busy === true
  readonly property var diagnostics: PadLogic.analyzePads(root.profileEditable
    ? ({
        "scratchpad": root.pads,
        "window_rule": root.rules,
        "keybinds": ShortcutBridge.rowsToKeybinds(root.profileRows)
      })
    : root.draft)
  readonly property var emptyDiagnostics: ({
    "index": -1,
    "name": "",
    "duplicateName": false,
    "apps": [],
    "appIds": [],
    "duplicateApps": [],
    "externalRules": [],
    "externalKeybinds": [],
    "managedBindings": [],
    "conflictingApps": [],
    "hasWarnings": false
  })
  readonly property var liveWindows: {
    if (typeof CompositorService === "undefined" || !CompositorService.backend)
      return [];
    return CompositorService.backend.windows || [];
  }
  readonly property var desktopApps: (typeof DesktopEntries !== "undefined" ? Array.from(DesktopEntries.applications.values || []) : [])
  property string newPadText: ""
  readonly property var newPadCheck: {
    const text = String(root.newPadText || "").trim();
    if (text === "")
      return { "state": "empty", "message": "" };
    const result = PadLogic.validatePadName(text, root.pads, -1);
    if (!result.ok)
      return { "state": "invalid", "message": root.errorText(result.error) };
    if (PadLogic.padsConflict(root.store.ownedScratchpads, [{ "name": result.name }]) !== "")
      return { "state": "invalid", "message": root.errorText("owned-name") };
    return { "state": "valid", "message": "" };
  }
  readonly property int conflictCount: {
    let count = 0;
    for (const diag of root.diagnostics) {
      if (!diag)
        continue;
      if (diag.duplicateName)
        count++;
      count += Array.isArray(diag.duplicateApps) ? diag.duplicateApps.length : 0;
      count += Array.isArray(diag.conflictingApps) ? diag.conflictingApps.length : 0;
      count += Array.isArray(diag.externalRules) ? diag.externalRules.length : 0;
      count += Array.isArray(diag.externalKeybinds) ? diag.externalKeybinds.length : 0;
    }
    return count;
  }

  readonly property bool padsOwned: root.store.isOwned("scratchpad") || root.store.ownerOf("scratchpad") !== ""
  readonly property bool rulesOwned: root.store.isOwned("window_rule") || root.store.ownerOf("window_rule") !== ""
  readonly property bool bindsOwned: root.store.isOwned("keybinds") && !root.profileEditable
  readonly property bool liveAvailable: root.store.loaded && !root.store.busy && !root.store.dirty && root.store.error === ""

  property bool actionBusy: false
  property int actionPadIndex: -1
  property var opQueue: []
  property string opNoticeArea: ""
  property string opSuccessText: ""
  property string opFailureText: ""

  readonly property bool padsEditable: root.store.loaded && !root.store.busy && !root.padsOwned && !root.actionBusy
  readonly property bool rulesEditable: root.store.loaded && !root.store.busy && !root.rulesOwned && !root.actionBusy
  readonly property bool bindsEditable: root.store.loaded && !root.store.busy && !root.actionBusy
                                        && (root.profileEditable ? !root.profileBusy : !root.bindsOwned)

  property int expandedIndex: -1
  property bool createOpen: false
  property var notices: ({})
  property string pageNotice: ""
  property bool pageNoticeError: false

  property int recordingPadIndex: -1
  property string recordingKind: ""
  property string recordingPadName: ""
  property string recordingHint: ""
  readonly property bool recording: root.recordingPadIndex >= 0

  Component.onDestruction: {
    captureTimeout.stop();
    PanelService.isKeybindRecording = false;
  }

  // --- Config draft helpers ------------------------------------------------

  function rawDraftValue(path) {
    const draft = root.store.draft || ({});
    if (!Object.prototype.hasOwnProperty.call(draft, path))
      return undefined;
    const value = draft[path];
    return value === undefined ? undefined : Studio.clone(value);
  }

  function applyChanges(changes) {
    if (!root.store.loaded || root.store.busy)
      return { "ok": false, "error": root.store.error || root.errorText("generic") };
    const applied = [];
    for (let i = 0; i < changes.length; i++) {
      const change = changes[i];
      const oldValue = root.rawDraftValue(change.path);
      root.store.set(change.path, change.value);
      if (root.store.error !== "") {
        const failure = root.store.error;
        for (let j = applied.length - 1; j >= 0; j--)
          root.store.set(applied[j].path, applied[j].oldValue);
        return { "ok": false, "error": failure };
      }
      applied.push({ "path": change.path, "oldValue": oldValue });
    }
    return { "ok": true, "error": "" };
  }

  function padsValue(list) {
    return Array.isArray(list) && list.length > 0 ? list : undefined;
  }

  function rulesValue(list) {
    return Array.isArray(list) && list.length > 0 ? list : undefined;
  }

  function keybindsValue(map) {
    const empty = !map || typeof map !== "object" || Array.isArray(map) || Object.keys(map).length === 0;
    return empty ? undefined : map;
  }

  function writePads(list) {
    return root.applyChanges([{ "path": "scratchpad", "value": root.padsValue(list) }]);
  }

  function writeRules(list) {
    return root.applyChanges([{ "path": "window_rule", "value": root.rulesValue(list) }]);
  }

  function writeKeybinds(map) {
    return root.applyChanges([{ "path": "keybinds", "value": root.keybindsValue(map) }]);
  }

  function keybindOwnerLabel(path) {
    return root.store.ownerOf(path) || path;
  }

  function setNotice(index, area, text, isError) {
    const next = Object.assign({}, root.notices);
    const key = String(index) + ":" + area;
    if (!text)
      delete next[key];
    else
      next[key] = {
        "text": String(text),
        "error": !!isError
      };
    root.notices = next;
  }

  function noticeFor(index, area) {
    return root.notices[String(index) + ":" + area] || ({
      "text": "",
      "error": false
    });
  }

  function clearNotices() {
    root.notices = ({});
  }

  function errorText(code) {
    const keys = {
      "empty": "studioPads.error-name-empty",
      "reserved": "studioPads.error-name-reserved",
      "duplicate": "studioPads.error-name-duplicate",
      "control": "studioPads.error-name-control",
      "missing": "studioPads.error-missing-pad",
      "owned-pads": "studioPads.error-owned-pads",
      "owned-name": "studioPads.error-owned-name",
      "owned-rules": "studioPads.error-owned-rules",
      "owned-keybinds": "studioPads.error-owned-keybinds",
      "owned-shortcut": "studioPads.error-owned-shortcut",
      "invalid-chord": "studioPads.error-invalid-chord",
      "invalid-kind": "studioPads.error-invalid-chord",
      "invalid-app": "studioPads.error-invalid-app"
    };
    return I18n.tr(keys[code] || "studioPads.error-generic");
  }

  // --- Shortcuts Studio editable profile bridge ----------------------------

  function profilePadInUse(padName) {
    if (!root.profileEditable || !padName)
      return false;
    return ShortcutBridge.hasPadReference(root.profileRows, padName);
  }

  function profileInUseMessage(padName) {
    return StudioText.t(
      "Scratchpad \"" + padName + "\" is used by a shortcut in the editable profile. Review or remove that shortcut in Global Shortcuts before renaming or removing the scratchpad.",
      "O scratchpad \"" + padName + "\" é usado por um atalho do perfil editável. Revise ou remova esse atalho em Atalhos Globais antes de renomear ou remover o scratchpad."
    );
  }

  function profileShortcutLabel(kind, padName) {
    if (kind === "toggle")
      return StudioText.t("Show scratchpad: ", "Mostrar scratchpad: ") + padName;
    return StudioText.t("Move window to scratchpad: ", "Mover janela para scratchpad: ") + padName;
  }

  function profileConflictOwner(row, fallback) {
    if (row && typeof row.label === "string" && row.label.trim() !== "")
      return row.label;
    if (row && typeof row.action === "string" && row.action !== "")
      return root.describeAction(row.action);
    return String((row && row.chord) || fallback || "");
  }

  function assignProfileShortcut(index, kind, chord) {
    const area = "shortcut-" + kind;
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    if (!name || diag.duplicateName) {
      root.setNotice(index, area, I18n.tr("studioPads.error-duplicate-name-shortcut"), true);
      return;
    }
    const result = ShortcutBridge.assignShortcut(root.profileRows, name, kind, chord,
                                                 root.profileShortcutLabel(kind, name));
    if (!result.ok) {
      if (result.error === "conflict") {
        const conflict = result.conflict || ({});
        root.setNotice(index, area, I18n.tr("studioPads.shortcut-conflict", {
                                              "chord": String(chord || ""),
                                              "owner": root.profileConflictOwner(conflict, chord)
                                            }), true);
      } else {
        root.setNotice(index, area, I18n.tr("studioPads.error-invalid-chord"), true);
      }
      return;
    }
    ShortcutStudioStore.setRows(result.rows);
    const failure = String(ShortcutStudioStore.error || "");
    if (failure !== "") {
      root.setNotice(index, area, failure, true);
      return;
    }
    root.setNotice(index, area, I18n.tr("studioPads.shortcut-assigned", {
                                          "chord": result.chord
                                        }), false);
  }

  function clearProfileShortcut(index, kind) {
    const area = "shortcut-" + kind;
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    if (!name || diag.duplicateName) {
      root.setNotice(index, area, I18n.tr("studioPads.error-duplicate-name-shortcut"), true);
      return;
    }
    const result = ShortcutBridge.clearShortcut(root.profileRows, name, kind);
    if (result.removed <= 0) {
      root.setNotice(index, area, I18n.tr("studioPads.shortcut-none"), false);
      return;
    }
    ShortcutStudioStore.setRows(result.rows);
    const failure = String(ShortcutStudioStore.error || "");
    if (failure !== "") {
      root.setNotice(index, area, failure, true);
      return;
    }
    root.setNotice(index, area, I18n.tr("studioPads.shortcut-cleared"), false);
  }

  function openRules() {
    if (root.store && typeof root.store.openPage === "function")
      root.store.openPage("rules");
  }

  function toggleExpanded(index) {
    root.expandedIndex = root.expandedIndex === index ? -1 : index;
    if (root.expandedIndex >= 0)
      Qt.callLater(() => root.revealPad(root.expandedIndex, true));
  }

  function openCreate() {
    root.createOpen = true;
    Qt.callLater(() => {
                   if (newPadInput.inputItem)
                     newPadInput.inputItem.forceActiveFocus();
                 });
  }

  function cancelCreate() {
    root.createOpen = false;
    newPadInput.text = "";
  }

  function saveDraft() {
    if (!root.store.loaded || root.store.busy || !root.store.dirty)
      return;
    root.store.save();
  }

  function revealPad(index, force, attempts) {
    if (index < 0 || !root.scrollView || !root.scrollView.contentItem)
      return;
    const item = padRepeater.itemAt(index);
    if (!item && (attempts === undefined || attempts > 0)) {
      Qt.callLater(() => root.revealPad(index, force, attempts === undefined ? 1 : attempts - 1));
      return;
    }
    if (!item)
      return;
    const content = root.scrollView.contentItem;
    const top = item.mapToItem(content, 0, 0).y;
    const margin = Style.marginM;
    const current = content.contentY;
    const viewport = root.scrollView.height;
    if (force || top < current + margin || top > current + viewport - margin * 3)
      content.contentY = root.scrollView.clampScrollY(top - margin);
  }

  // --- Desktop entry labels ------------------------------------------------

  function desktopEntryFor(appId) {
    const id = String(appId || "");
    if (!id || typeof DesktopEntries === "undefined")
      return null;
    try {
      if (!root.desktopApps || root.desktopApps.length === 0)
        return null;
      if (DesktopEntries.heuristicLookup) {
        const found = DesktopEntries.heuristicLookup(id);
        if (found)
          return found;
      }
      if (DesktopEntries.byId) {
        const direct = DesktopEntries.byId(id) || DesktopEntries.byId(id + ".desktop");
        if (direct)
          return direct;
      }
    } catch (error) {
      return null;
    }
    return null;
  }

  function resolveDesktopId(appId, desktopId) {
    if (PadLogic.isSafeDesktopId(desktopId))
      return String(desktopId);
    const entry = root.desktopEntryFor(appId);
    if (entry && PadLogic.isSafeDesktopId(entry.id))
      return String(entry.id);
    return "";
  }

  function appLabel(appId) {
    const entry = root.desktopEntryFor(appId);
    if (entry && entry.name)
      return String(entry.name);
    return PadLogic.prettifyAppId(appId) || I18n.tr("studioPads.unknown-app");
  }

  function appLabelForDesktop(desktopId) {
    const entry = root.desktopEntryFor(desktopId);
    if (entry && entry.name)
      return String(entry.name);
    return PadLogic.prettifyAppId(desktopId) || I18n.tr("studioPads.unknown-app");
  }

  // --- Pad CRUD and fields -------------------------------------------------

  function createPadFromInput() {
    if (!root.padsEditable)
      return;
    const result = PadLogic.createPad(root.draft, newPadInput.text);
    if (!result.ok) {
      root.pageNotice = root.errorText(result.error);
      root.pageNoticeError = true;
      return;
    }
    if (PadLogic.padsConflict(root.store.ownedScratchpads, result.pads) !== "") {
      root.pageNotice = root.errorText("owned-name");
      root.pageNoticeError = true;
      return;
    }
    const written = root.writePads(result.pads);
    if (!written.ok) {
      root.pageNotice = written.error;
      root.pageNoticeError = true;
      return;
    }
    root.clearNotices();
    root.pageNotice = I18n.tr("studioPadGuide.created", {
                                "name": result.name
                              });
    root.pageNoticeError = false;
    root.createOpen = false;
    root.expandedIndex = result.pads.length - 1;
    newPadInput.text = "";
    root.revealPad(result.pads.length - 1, true, 2);
  }

  function renamePad(index, rawName) {
    if (!root.padsEditable)
      return { "ok": false, "error": "owned-pads" };
    const existingPad = root.pads[index] || ({});
    const oldPadName = String(existingPad.name ?? "");
    if (root.profileEditable && oldPadName !== "" && String(rawName ?? "").trim() !== oldPadName
        && root.profilePadInUse(oldPadName)) {
      return { "ok": false, "error": "profile-shortcut", "message": root.profileInUseMessage(oldPadName) };
    }
    const result = PadLogic.renamePad(root.draft, index, rawName);
    if (!result.ok)
      return result;
    if (!result.changed)
      return result;
    if (PadLogic.padsConflict(root.store.ownedScratchpads, result.pads) !== "")
      return { "ok": false, "error": "owned-name", "message": root.errorText("owned-name") };
    if (result.changedRules && (root.rulesOwned || root.store.ownerOf("window_rule") !== ""))
      return { "ok": false, "error": "owned-rules" };
    if (!root.profileEditable && result.changedKeybinds) {
      const dedicated = PadLogic.dedicatedBindingsForPad(root.keybinds, result.oldName);
      for (let i = 0; i < dedicated.length; i++) {
        if (PadLogic.ownedChordConflict(root.store.ownedKeybinds, dedicated[i].chord) !== "")
          return { "ok": false, "error": "owned-keybinds" };
      }
      if (PadLogic.keybindsConflict(root.store.ownedKeybinds, result.keybinds) !== "")
        return { "ok": false, "error": "owned-keybinds" };
    }

    const changes = [{ "path": "scratchpad", "value": root.padsValue(result.pads) }];
    if (result.changedRules)
      changes.push({ "path": "window_rule", "value": root.rulesValue(result.rules) });
    if (!root.profileEditable && result.changedKeybinds)
      changes.push({ "path": "keybinds", "value": root.keybindsValue(result.keybinds) });
    const applied = root.applyChanges(changes);
    if (!applied.ok)
      return { "ok": false, "error": "store", "message": applied.error };

    root.clearNotices();
    const pieces = [];
    if (result.updatedRules > 0)
      pieces.push(I18n.tr("studioPads.rename-rules-updated", {
                            "count": String(result.updatedRules)
                          }));
    if (!root.profileEditable && result.updatedKeybinds > 0)
      pieces.push(I18n.tr("studioPads.rename-shortcuts-updated", {
                            "count": String(result.updatedKeybinds)
                          }));
    let message = I18n.tr("studioPads.renamed", {
                            "old": result.oldName,
                            "name": result.name
                          });
    if (pieces.length > 0)
      message += " " + pieces.join(" ");
    const ambiguousKeybindsCount = root.profileEditable ? 0 : result.ambiguousKeybinds.length;
    const ambiguousCount = result.ambiguousRules.length + ambiguousKeybindsCount;
    if (ambiguousCount > 0)
      message += " " + I18n.tr("studioPads.ambiguous-left", {
                                 "rules": String(result.ambiguousRules.length),
                                 "shortcuts": String(ambiguousKeybindsCount)
                               });
    root.setNotice(index, "rename", message, ambiguousCount > 0);
    return result;
  }

  function deletePad(index) {
    if (!root.padsEditable) {
      root.pageNotice = root.errorText("owned-pads");
      root.pageNoticeError = true;
      return;
    }
    const existingPad = root.pads[index] || ({});
    const oldPadName = String(existingPad.name ?? "");
    if (root.profileEditable && oldPadName !== "" && root.profilePadInUse(oldPadName)) {
      root.pageNotice = root.profileInUseMessage(oldPadName);
      root.pageNoticeError = true;
      return;
    }
    const result = PadLogic.deletePad(root.draft, index);
    if (!result.ok) {
      root.pageNotice = root.errorText(result.error);
      root.pageNoticeError = true;
      return;
    }
    if (PadLogic.padsConflict(root.store.ownedScratchpads, result.pads) !== "") {
      root.pageNotice = root.errorText("owned-pads");
      root.pageNoticeError = true;
      return;
    }
    if (result.changedRules && (root.rulesOwned || root.store.ownerOf("window_rule") !== "")) {
      root.pageNotice = root.errorText("owned-rules");
      root.pageNoticeError = true;
      return;
    }
    if (!root.profileEditable && result.changedKeybinds) {
      const dedicated = PadLogic.dedicatedBindingsForPad(root.keybinds, result.oldName);
      for (let i = 0; i < dedicated.length; i++) {
        if (PadLogic.ownedChordConflict(root.store.ownedKeybinds, dedicated[i].chord) !== "") {
          root.pageNotice = root.errorText("owned-keybinds");
          root.pageNoticeError = true;
          return;
        }
      }
      if (PadLogic.keybindsConflict(root.store.ownedKeybinds, result.keybinds) !== "") {
        root.pageNotice = root.errorText("owned-keybinds");
        root.pageNoticeError = true;
        return;
      }
    }

    const changes = [{ "path": "scratchpad", "value": root.padsValue(result.pads) }];
    if (result.changedRules)
      changes.push({ "path": "window_rule", "value": root.rulesValue(result.rules) });
    if (!root.profileEditable && result.changedKeybinds)
      changes.push({ "path": "keybinds", "value": root.keybindsValue(result.keybinds) });
    const applied = root.applyChanges(changes);
    if (!applied.ok) {
      root.pageNotice = applied.error;
      root.pageNoticeError = true;
      return;
    }
    if (root.recording)
      root.cancelRecording();
    root.clearNotices();
    if (root.expandedIndex === index)
      root.expandedIndex = -1;
    else if (root.expandedIndex > index)
      root.expandedIndex = root.expandedIndex - 1;
    let message = I18n.tr("studioPads.deleted", {
                            "pad": result.oldName
                          });
    const removedKeybinds = root.profileEditable ? 0 : result.removedKeybinds;
    if (result.removedRules > 0 || removedKeybinds > 0)
      message += " " + I18n.tr("studioPads.delete-cleaned", {
                                 "rules": String(result.removedRules),
                                 "shortcuts": String(removedKeybinds)
                               });
    const ambiguousKeybindsCount = root.profileEditable ? 0 : result.ambiguousKeybinds.length;
    const ambiguousCount = result.ambiguousRules.length + ambiguousKeybindsCount;
    if (ambiguousCount > 0)
      message += " " + I18n.tr("studioPads.ambiguous-left", {
                                 "rules": String(result.ambiguousRules.length),
                                 "shortcuts": String(ambiguousKeybindsCount)
                               });
    root.pageNotice = message;
    root.pageNoticeError = ambiguousCount > 0;
  }

  function updatePadField(index, key, value) {
    if (!root.padsEditable)
      return { "ok": false, "error": root.errorText("owned-pads") };
    return root.writePads(PadLogic.updatePadField(root.pads, index, key, value));
  }

  function updateLayout(index, key, value) {
    if (!root.padsEditable || !key)
      return { "ok": false, "error": root.errorText("owned-pads") };
    const pad = root.pads[index];
    if (!pad)
      return { "ok": false, "error": root.errorText("missing") };
    const updatedLayout = Studio.updated(pad.layout || ({}), key, value);
    const nextPad = Object.assign({}, pad);
    if (updatedLayout && typeof updatedLayout === "object" && Object.keys(updatedLayout).length > 0)
      nextPad.layout = updatedLayout;
    else
      delete nextPad.layout;
    const next = root.pads.slice();
    next[index] = nextPad;
    return root.writePads(next);
  }

  function addPadApp(index, appId, desktopId, label) {
    if (!root.rulesEditable)
      return;
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    if (!name || diag.duplicateName) {
      root.setNotice(index, "apps", I18n.tr("studioPads.error-duplicate-name"), true);
      return;
    }
    const id = String(appId || "").trim();
    if (!id) {
      root.setNotice(index, "apps", I18n.tr("studioPads.error-pick-app"), true);
      return;
    }
    const result = PadLogic.addAppRule(root.rules, name, id);
    const labelText = root.appLabel(id);
    if (result.status === "added") {
      const written = root.writeRules(result.rules);
      if (!written.ok) {
        root.setNotice(index, "apps", written.error, true);
        return;
      }
      root.setNotice(index, "apps", I18n.tr("studioPadGuide.app-added", {
                                              "app": labelText
                                            }), false);
    } else if (result.status === "exists") {
      root.setNotice(index, "apps", I18n.tr("studioPads.app-exists", {
                                              "app": labelText
                                            }), false);
    } else if (result.status === "conflict") {
      root.setNotice(index, "apps", I18n.tr("studioPads.app-conflict", {
                                              "app": labelText,
                                              "pad": result.conflictPad || ""
                                            }), true);
    } else if (result.status === "external-exists") {
      root.setNotice(index, "apps", I18n.tr("studioPads.app-external-exists", {
                                              "app": labelText
                                            }), true);
    } else {
      root.setNotice(index, "apps", I18n.tr("studioPads.error-pick-app"), true);
    }
  }

  function removePadApp(index, appId) {
    if (!root.rulesEditable)
      return;
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    if (!name || diag.duplicateName) {
      root.setNotice(index, "apps", I18n.tr("studioPads.error-duplicate-name"), true);
      return;
    }
    const result = PadLogic.removeAppRule(root.rules, name, appId);
    if (result.removed > 0) {
      const written = root.writeRules(result.rules);
      if (!written.ok) {
        root.setNotice(index, "apps", written.error, true);
        return;
      }
      root.setNotice(index, "apps", I18n.tr("studioPadGuide.app-removed", {
                                              "app": root.appLabel(appId)
                                            }), false);
    } else if (result.externalRemaining > 0) {
      root.setNotice(index, "apps", I18n.tr("studioPads.app-external-only"), true);
    } else {
      root.setNotice(index, "apps", I18n.tr("studioPads.app-not-found"), false);
    }
  }

  function setSpawnEmpty(index, appId, desktopId) {
    if (!root.padsEditable)
      return;
    const id = root.resolveDesktopId(appId, desktopId);
    if (!id) {
      root.setNotice(index, "spawn", I18n.tr("studioPads.error-choose-installed-app"), true);
      return;
    }
    const command = PadLogic.spawnCommandForDesktop(id);
    if (!command) {
      root.setNotice(index, "spawn", I18n.tr("studioPads.error-choose-installed-app"), true);
      return;
    }
    const written = root.updatePadField(index, "spawn_when_empty", command);
    if (!written.ok) {
      root.setNotice(index, "spawn", written.error, true);
      return;
    }
    root.setNotice(index, "spawn", I18n.tr("studioPadGuide.spawn-set", {
                                             "app": root.appLabelForDesktop(id)
                                           }), false);
  }

  function clearSpawnEmpty(index) {
    if (!root.padsEditable)
      return;
    const written = root.updatePadField(index, "spawn_when_empty", undefined);
    if (!written.ok) {
      root.setNotice(index, "spawn", written.error, true);
      return;
    }
    root.setNotice(index, "spawn", I18n.tr("studioPadGuide.spawn-cleared"), false);
  }

  // --- Shortcut recording and conflict handling ---------------------------

  function describeAction(action) {
    if (!action)
      return I18n.tr("studioPads.action-unknown");
    const target = PadLogic.targetForAction(action);
    if (target) {
      const pad = target.pad || "default";
      if (target.command === "scratchpad-toggle")
        return I18n.tr("studioPads.action-toggle", {
                         "pad": pad
                       });
      if (target.command === "window-move-to-scratchpad")
        return I18n.tr("studioPads.action-move", {
                         "pad": pad
                       });
      if (target.command === "window-toggle-scratchpad")
        return I18n.tr("studioPads.action-toggle-window", {
                         "pad": pad
                       });
      if (target.command === "window-restore-from-scratchpad")
        return I18n.tr("studioPads.action-restore", {
                         "pad": pad
                       });
      if (target.command === "scratchpad-window-cycle")
        return I18n.tr("studioPads.action-cycle", {
                         "pad": pad
                       });
      if (target.command === "scratchpad-focus-next")
        return I18n.tr("studioPads.action-focus-next", {
                         "pad": pad
                       });
      return I18n.tr("studioPads.action-other", {
                       "pad": pad
                     });
    }
    return String(action);
  }

  function assignShortcut(index, kind, chord) {
    const area = "shortcut-" + kind;
    if (!root.bindsEditable) {
      root.setNotice(index, area, root.profileEditable
                                    ? StudioText.t("The shortcuts draft is busy. Try again in a moment.",
                                                   "O rascunho de atalhos está ocupado. Tente novamente em instantes.")
                                    : I18n.tr("studioPads.error-owned-keybinds"), true);
      return;
    }
    if (root.profileEditable) {
      root.assignProfileShortcut(index, kind, chord);
      return;
    }
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    if (!name || diag.duplicateName) {
      root.setNotice(index, area, I18n.tr("studioPads.error-duplicate-name-shortcut"), true);
      return;
    }
    const result = PadLogic.setPadShortcut(root.keybinds, name, kind, chord);
    if (!result.ok) {
      if (result.error === "conflict") {
        const conflict = result.conflict || ({});
        const owner = conflict.action ? root.describeAction(conflict.action) : (conflict.chord || chord);
        root.setNotice(index, area, I18n.tr("studioPads.shortcut-conflict", {
                                              "chord": conflict.chord || chord,
                                              "owner": owner
                                            }), true);
      } else {
        root.setNotice(index, area, I18n.tr("studioPads.error-invalid-chord"), true);
      }
      return;
    }
    const command = PadLogic.commandForKind(kind);
    const previous = PadLogic.dedicatedBindingsForPad(root.keybinds, name, command);
    for (let i = 0; i < previous.length; i++) {
      if (PadLogic.ownedChordConflict(root.store.ownedKeybinds, previous[i].chord) !== "") {
        root.setNotice(index, area, root.errorText("owned-shortcut"), true);
        return;
      }
    }
    const newConflict = PadLogic.ownedChordConflict(root.store.ownedKeybinds, result.chord);
    if (newConflict !== "") {
      root.setNotice(index, area, I18n.tr("studioPads.shortcut-conflict", {
                                            "chord": result.chord,
                                            "owner": root.keybindOwnerLabel(newConflict)
                                          }), true);
      return;
    }
    if (PadLogic.keybindsConflict(root.store.ownedKeybinds, result.keybinds) !== "") {
      root.setNotice(index, area, root.errorText("owned-keybinds"), true);
      return;
    }
    const written = root.writeKeybinds(result.keybinds);
    if (!written.ok) {
      root.setNotice(index, area, written.error, true);
      return;
    }
    root.setNotice(index, area, I18n.tr("studioPads.shortcut-assigned", {
                                          "chord": result.chord
                                        }), false);
  }

  function clearShortcut(index, kind) {
    const area = "shortcut-" + kind;
    if (!root.bindsEditable) {
      root.setNotice(index, area, root.profileEditable
                                    ? StudioText.t("The shortcuts draft is busy. Try again in a moment.",
                                                   "O rascunho de atalhos está ocupado. Tente novamente em instantes.")
                                    : I18n.tr("studioPads.error-owned-keybinds"), true);
      return;
    }
    if (root.profileEditable) {
      root.clearProfileShortcut(index, kind);
      return;
    }
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    if (!name || diag.duplicateName) {
      root.setNotice(index, area, I18n.tr("studioPads.error-duplicate-name-shortcut"), true);
      return;
    }
    const result = PadLogic.clearPadShortcut(root.keybinds, name, kind);
    if (result.removed > 0) {
      const command = PadLogic.commandForKind(kind);
      const dedicated = PadLogic.dedicatedBindingsForPad(root.keybinds, name, command);
      for (let i = 0; i < dedicated.length; i++) {
        if (PadLogic.ownedChordConflict(root.store.ownedKeybinds, dedicated[i].chord) !== "") {
          root.setNotice(index, area, root.errorText("owned-shortcut"), true);
          return;
        }
      }
      const written = root.writeKeybinds(result.keybinds);
      if (!written.ok) {
        root.setNotice(index, area, written.error || root.errorText("owned-shortcut"), true);
        return;
      }
      let message = I18n.tr("studioPads.shortcut-cleared");
      if (result.remainingExternal > 0)
        message += " " + I18n.tr("studioPads.shortcut-external-remains");
      root.setNotice(index, area, message, false);
    } else if (result.remainingExternal > 0) {
      root.setNotice(index, area, I18n.tr("studioPads.shortcut-external-only"), false);
    } else {
      root.setNotice(index, area, I18n.tr("studioPads.shortcut-none"), false);
    }
  }

  function startRecording(index, kind) {
    if (root.recording || !root.bindsEditable)
      return;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    if (!name || diag.duplicateName) {
      root.setNotice(index, "shortcut-" + kind, I18n.tr("studioPads.error-duplicate-name-shortcut"), true);
      return;
    }
    root.recordingPadIndex = index;
    root.recordingKind = kind;
    root.recordingPadName = name;
    root.recordingHint = I18n.tr("studioPads.recording-hint");
    PanelService.isKeybindRecording = true;
    captureTimeout.restart();
  }

  function stopRecording(chord) {
    captureTimeout.stop();
    const index = root.recordingPadIndex;
    const kind = root.recordingKind;
    root.recordingPadIndex = -1;
    root.recordingKind = "";
    root.recordingPadName = "";
    root.recordingHint = "";
    PanelService.isKeybindRecording = false;
    if (!chord || index < 0 || kind === "")
      return;
    root.assignShortcut(index, kind, chord);
  }

  function cancelRecording() {
    root.stopRecording("");
  }

  function keyNameFromEvent(event) {
    const key = event.key;
    if (key >= Qt.Key_A && key <= Qt.Key_Z)
      return String.fromCharCode(key);
    if (key >= Qt.Key_0 && key <= Qt.Key_9)
      return String.fromCharCode(key);
    if (key >= Qt.Key_F1 && key <= Qt.Key_F24)
      return "F" + (key - Qt.Key_F1 + 1);
    switch (key) {
    case Qt.Key_Escape:
      return "Escape";
    case Qt.Key_Tab:
      return "Tab";
    case Qt.Key_Return:
    case Qt.Key_Enter:
      return "Return";
    case Qt.Key_Space:
      return "Space";
    case Qt.Key_Backspace:
      return "BackSpace";
    case Qt.Key_Delete:
      return "Delete";
    case Qt.Key_Insert:
      return "Insert";
    case Qt.Key_Home:
      return "Home";
    case Qt.Key_End:
      return "End";
    case Qt.Key_PageUp:
      return "Prior";
    case Qt.Key_PageDown:
      return "Next";
    case Qt.Key_Left:
      return "Left";
    case Qt.Key_Right:
      return "Right";
    case Qt.Key_Up:
      return "Up";
    case Qt.Key_Down:
      return "Down";
    case Qt.Key_Print:
      return "Print";
    case Qt.Key_Menu:
      return "Menu";
    case Qt.Key_Minus:
      return "Minus";
    case Qt.Key_Equal:
      return "Equal";
    case Qt.Key_BracketLeft:
      return "BracketLeft";
    case Qt.Key_BracketRight:
      return "BracketRight";
    case Qt.Key_Backslash:
      return "Backslash";
    case Qt.Key_Semicolon:
      return "Semicolon";
    case Qt.Key_Apostrophe:
      return "Apostrophe";
    case Qt.Key_QuoteLeft:
      return "Grave";
    case Qt.Key_Slash:
      return "Slash";
    case Qt.Key_Comma:
      return "Comma";
    case Qt.Key_Period:
      return "Period";
    default:
      return "";
    }
  }

  function chordFromEvent(event) {
    const key = root.keyNameFromEvent(event);
    if (!key)
      return "";
    const mods = [];
    if (event.modifiers & Qt.MetaModifier)
      mods.push("Mod");
    if (event.modifiers & Qt.ControlModifier)
      mods.push("Ctrl");
    if (event.modifiers & Qt.AltModifier)
      mods.push("Alt");
    if (event.modifiers & Qt.ShiftModifier)
      mods.push("Shift");
    return PadLogic.normalizeChord(mods.concat([key]).join("+"));
  }

  // --- Live IPC actions ----------------------------------------------------

  function canRunLive(index) {
    if (root.actionBusy || !root.liveAvailable)
      return false;
    const pad = root.pads[index] || ({});
    const name = String(pad.name ?? "");
    const diag = root.diagnostics[index] || root.emptyDiagnostics;
    return name !== "" && !diag.duplicateName;
  }

  function runNextOperation() {
    if (!root.actionBusy)
      return;
    if (!Array.isArray(root.opQueue) || root.opQueue.length === 0) {
      const index = root.actionPadIndex;
      const area = root.opNoticeArea;
      const success = root.opSuccessText;
      root.actionBusy = false;
      root.actionPadIndex = -1;
      root.opQueue = [];
      root.setNotice(index, area, success, false);
      return;
    }
    const queue = root.opQueue.slice();
    const command = queue.shift();
    root.opQueue = queue;
    opRunner.command = command;
    opRunner.running = true;
  }

  function runOperations(commands, padIndex, noticeArea, successText, failureText) {
    if (root.actionBusy || !Array.isArray(commands) || commands.length === 0)
      return;
    root.actionPadIndex = padIndex;
    root.opQueue = commands.map(part => part.map(String));
    root.opNoticeArea = noticeArea;
    root.opSuccessText = successText;
    root.opFailureText = failureText;
    root.actionBusy = true;
    root.runNextOperation();
  }

  function togglePad(index) {
    if (!root.canRunLive(index))
      return;
    const name = String((root.pads[index] || ({})).name ?? "");
    if (!name)
      return;
    root.runOperations([["umbriel", "msg", "scratchpad-toggle", name]], index, "live",
                        I18n.tr("studioPads.live-toggle-done"), I18n.tr("studioPads.live-toggle-failed"));
  }

  function launchPadApp(index, appId) {
    if (!root.canRunLive(index))
      return;
    let desktopId = root.resolveDesktopId(appId, "");
    if (!desktopId && PadLogic.isSafeDesktopId(appId))
      desktopId = String(appId);
    const label = root.appLabel(appId);
    if (!desktopId) {
      root.setNotice(index, "apps", I18n.tr("studioPads.app-launch-unavailable", {
                                              "app": label
                                            }), true);
      return;
    }
    root.runOperations([["gtk-launch", desktopId]], index, "apps",
                        I18n.tr("studioPads.app-launched", {
                                  "app": label
                                }),
                        I18n.tr("studioPads.app-launch-failed", {
                                  "app": label
                                }));
  }

  function addWindowToPad(index, windowId) {
    if (!root.canRunLive(index))
      return;
    const id = String(windowId || "");
    const name = String((root.pads[index] || ({})).name ?? "");
    if (!id || !name) {
      root.setNotice(index, "windows", I18n.tr("studioPads.error-pick-window"), true);
      return;
    }
    const current = root.liveWindows.find(window => window && String(window.id) === id);
    if (current && current.scratchpad === name) {
      root.setNotice(index, "windows", I18n.tr("studioPads.window-already-in-pad"), false);
      return;
    }
    if (current && current.scratchpad && current.scratchpad !== name) {
      root.setNotice(index, "windows", I18n.tr("studioPads.window-other-pad", {
                                                  "pad": current.scratchpad
                                                }), true);
      return;
    }
    root.runOperations([
                         ["umbriel", "msg", "window-focus", id],
                         ["umbriel", "msg", "window-move-to-scratchpad", name]
                       ], index, "windows",
                       I18n.tr("studioPads.window-added"), I18n.tr("studioPads.window-add-failed"));
  }

  function removeWindowFromPad(index, windowId) {
    if (!root.canRunLive(index))
      return;
    const id = String(windowId || "");
    const name = String((root.pads[index] || ({})).name ?? "");
    if (!id || !name)
      return;
    root.runOperations([
                         ["umbriel", "msg", "window-focus", id],
                         ["umbriel", "msg", "window-restore-from-scratchpad", name]
                       ], index, "windows",
                       I18n.tr("studioPads.window-removed"), I18n.tr("studioPads.window-remove-failed"));
  }

  // --- Visible content -----------------------------------------------------

  NText {
    visible: root.pads.length === 0
    Layout.fillWidth: true
    text: I18n.tr("studioPadGuide.intro")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: root.padsOwned
    Layout.fillWidth: true
    text: I18n.tr("studioPads.pads-owned-note")
    pointSize: Style.fontSizeS
    color: HydraColor.mError
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: root.profileEditable
    Layout.fillWidth: true
    text: StudioText.t("Shortcut changes stay in the Shortcuts Studio draft; review them in Global Shortcuts.",
                       "Alterações de atalhos ficam no rascunho do Shortcuts Studio; revise em Atalhos Globais.")
    pointSize: Style.fontSizeS
    color: HydraColor.mTertiary
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: root.pageNotice !== ""
    Layout.fillWidth: true
    text: root.pageNotice
    pointSize: Style.fontSizeS
    color: root.pageNoticeError ? HydraColor.mError : HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NSettingsSection {
    visible: root.pads.length === 0 || root.createOpen
    title: I18n.tr("studioPadGuide.create-title")
    description: I18n.tr("studioPadGuide.create-description")
    icon: "add"

    NTextInput {
      id: newPadInput
      Layout.fillWidth: true
      label: I18n.tr("studioPads.name-label")
      placeholderText: I18n.tr("studioPads.name-placeholder")
      enabled: root.padsEditable
      onTextChanged: root.newPadText = text
      onAccepted: root.createPadFromInput()
    }

    NText {
      Layout.fillWidth: true
      visible: root.newPadCheck.state === "invalid"
      text: root.newPadCheck.message
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        text: I18n.tr("studioPadGuide.create-action")
        icon: "add"
        enabled: root.padsEditable && root.newPadCheck.state === "valid"
        onClicked: root.createPadFromInput()
      }

      NButton {
        visible: root.pads.length > 0
        text: I18n.tr("studioPads.cancel")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.cancelCreate()
      }
    }
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.pads.length > 0 && !root.createOpen

    NButton {
      text: I18n.tr("studioPadGuide.create-another")
      icon: "add"
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      enabled: root.padsEditable
      onClicked: root.openCreate()
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.pads.length > 0
    text: root.conflictCount > 0
      ? I18n.tr("panels.umbriel.studioReview.pad.page-summary", {
                  "pads": String(root.pads.length),
                  "conflicts": String(root.conflictCount)
                })
      : I18n.tr("panels.umbriel.studioReview.pad.page-summary-clean", {
                  "pads": String(root.pads.length)
                })
    pointSize: Style.fontSizeS
    color: root.conflictCount > 0 ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    id: padRepeater
    model: root.pads.length
    delegate: UmbrielPadCard {
      required property int index

      controller: root
      pad: root.pads[index] || ({})
      padIndex: index
      diagnostics: root.diagnostics[index] || root.emptyDiagnostics
      liveWindows: root.liveWindows
      expanded: root.expandedIndex === index
      padsEditable: root.padsEditable
      rulesEditable: root.rulesEditable
      bindsEditable: root.bindsEditable
      liveAvailable: root.liveAvailable
      liveReady: root.liveAvailable && !root.actionBusy &&
                 !((root.diagnostics[index] || root.emptyDiagnostics).duplicateName) &&
                 String((root.pads[index] || ({})).name ?? "") !== ""
      liveBusy: root.actionBusy && root.actionPadIndex === index
    }
  }

  // --- Non-visual components ----------------------------------------------

  Connections {
    target: root.store
    function onDirtyChanged() {
      if (!root.store.dirty) {
        root.clearNotices();
        root.pageNotice = "";
        root.pageNoticeError = false;
      }
    }
  }

  ShortcutInhibitor {
    id: inhibitor
    window: root.QsWindow ? root.QsWindow.window : null
    enabled: root.recording
    onActiveChanged: {
      if (active && root.recording)
        capture.forceActiveFocus();
    }
    onCancelled: root.cancelRecording()
  }

  Timer {
    id: captureTimeout
    interval: 15000
    onTriggered: {
      const index = root.recordingPadIndex;
      const kind = root.recordingKind;
      root.stopRecording("");
      if (index >= 0 && kind !== "")
        root.setNotice(index, "shortcut-" + kind, I18n.tr("studioPads.recording-timeout"), true);
    }
  }

  Process {
    id: opRunner
    stdout: StdioCollector {}
    stderr: StdioCollector {
      id: opError
    }
    onExited: code => {
      if (code !== 0) {
        const index = root.actionPadIndex;
        const area = root.opNoticeArea;
        const fallback = root.opFailureText;
        const detail = opError.text.trim();
        root.opQueue = [];
        root.actionBusy = false;
        root.actionPadIndex = -1;
        root.setNotice(index, area, detail !== "" ? fallback + " " + detail : fallback, true);
        return;
      }
      Qt.callLater(root.runNextOperation);
    }
  }

  Popup {
    id: recorderPopup
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(Math.round(520 * Style.uiScaleRatio), Overlay.overlay.width - Style.marginXL * 2) : 520
    height: Overlay.overlay ? Math.min(Math.round(320 * Style.uiScaleRatio), Overlay.overlay.height - Style.marginXL * 2) : 320
    modal: true
    focus: true
    closePolicy: Popup.NoAutoClose
    visible: root.recording
    onOpened: capture.forceActiveFocus()

    background: NMaterialSurface {
      color: HydraColor.mSurface
      radius: Style.radiusL
      border.color: HydraColor.mPrimary
      border.width: 1
    }

    Item {
      id: capture
      anchors.fill: parent
      focus: true

      Keys.onPressed: event => {
        event.accepted = true;
        if (event.key === Qt.Key_Escape) {
          root.cancelRecording();
          return;
        }
        if (!inhibitor.active)
          return;
        const chord = root.chordFromEvent(event);
        if (!chord) {
          root.recordingHint = I18n.tr("studioPads.recording-wait-key");
          return;
        }
        if (!PadLogic.chordUsesPrimaryModifier(chord)) {
          root.recordingHint = I18n.tr("studioPads.recording-needs-modifier");
          return;
        }
        root.stopRecording(chord);
      }

      ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - Style.marginXL * 2
        spacing: Style.marginL

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioPads.recording-title", {
                          "pad": root.recordingPadName
                        })
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: inhibitor.active ? root.recordingHint : I18n.tr("studioPads.recording-waiting")
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioPads.recording-footer")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          text: I18n.tr("studioPads.cancel")
          outlined: true
          onClicked: root.cancelRecording()
        }
      }
    }
  }
}
