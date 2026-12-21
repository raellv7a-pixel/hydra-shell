pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../../Modules/Panels/Settings/Tabs/Umbriel/UmbrielAccessShared.js" as Shared
import qs.Commons

Singleton {
  id: root

  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_access.py"

  property var sandboxEngines: []
  property var globalsCatalog: []
  property bool sourcesLoaded: false
  property bool sourcesBusy: false
  property string sourcesError: ""

  property var shortcutApplications: []
  property bool shortcutsLoaded: false
  property bool shortcutsBusy: false
  property bool shortcutsMutating: false
  property string shortcutsError: ""
  property string shortcutsActionError: ""
  property string shortcutsMessage: ""

  property var capturePermissions: []
  property bool captureLoaded: false
  property bool captureBusy: false
  property bool captureMutating: false
  property string captureError: ""
  property string captureActionError: ""
  property string captureMessage: ""

  function friendly(text) {
    return Shared.errorText(text, function (key, params) {
      return I18n.tr(key, params || {});
    });
  }

  function refreshAllPermissions() {
    ensureSources();
    refreshShortcuts();
    refreshCapture();
  }

  function ensureSources() {
    if (sourcesLoaded || sourcesBusy)
      return;
    sourcesBusy = true;
    sourcesError = "";
    sourcesProcess.running = true;
  }

  function refreshShortcuts() {
    if (shortcutsBusy)
      return;
    shortcutsBusy = true;
    shortcutsError = "";
    shortcutsProcess.running = true;
  }

  function editShortcuts(application, entries) {
    if (shortcutsMutating || shortcutsBusy || !application || !entries || entries.length === 0)
      return;
    const command = ["python3", root.script, "shortcut-edit", String(application)];
    for (const entry of entries) {
      command.push(String(entry.id));
      command.push(entry.chord === undefined || entry.chord === null ? "" : String(entry.chord));
    }
    shortcutsActionError = "";
    shortcutsMessage = "";
    shortcutsMutating = true;
    shortcutAction.pendingKind = "edit";
    shortcutAction.pendingLabel = "";
    shortcutAction.command = command;
    shortcutAction.running = true;
  }

  function revokeShortcutApplication(application, label) {
    if (shortcutsMutating || shortcutsBusy || !application)
      return;
    shortcutsActionError = "";
    shortcutsMessage = "";
    shortcutsMutating = true;
    shortcutAction.pendingKind = "revoke-app";
    shortcutAction.pendingLabel = label || String(application);
    shortcutAction.command = ["python3", root.script, "shortcut-revoke", String(application)];
    shortcutAction.running = true;
  }

  function revokeAllShortcuts() {
    if (shortcutsMutating || shortcutsBusy)
      return;
    shortcutsActionError = "";
    shortcutsMessage = "";
    shortcutsMutating = true;
    shortcutAction.pendingKind = "revoke-all";
    shortcutAction.pendingLabel = "";
    shortcutAction.command = ["python3", root.script, "shortcut-revoke", "all"];
    shortcutAction.running = true;
  }

  function refreshCapture() {
    if (captureBusy)
      return;
    captureBusy = true;
    captureError = "";
    captureProcess.running = true;
  }

  function revokeCapture(target) {
    if (captureMutating || captureBusy || !target)
      return;
    captureActionError = "";
    captureMessage = "";
    captureMutating = true;
    captureAction.pendingTarget = String(target);
    captureAction.command = ["python3", root.script, "capture-revoke", String(target)];
    captureAction.running = true;
  }

  Process {
    id: sourcesProcess
    command: ["python3", root.script, "sources"]
    stdout: StdioCollector {
      id: sourcesOutput
    }
    stderr: StdioCollector {
      id: sourcesErrorOutput
    }
    onExited: code => {
      root.sourcesBusy = false;
      if (code !== 0) {
        root.sourcesError = root.friendly(sourcesErrorOutput.text) || I18n.tr("studioAccess.err-generic");
        return;
      }
      try {
        const data = JSON.parse(sourcesOutput.text);
        root.sandboxEngines = Array.isArray(data.sandbox_engines) ? data.sandbox_engines : [];
        root.globalsCatalog = Array.isArray(data.globals) ? data.globals : [];
        root.sourcesLoaded = true;
        root.sourcesError = "";
      } catch (error) {
        root.sourcesError = I18n.tr("studioAccess.err-invalid-response");
      }
    }
  }

  Process {
    id: shortcutsProcess
    command: ["python3", root.script, "shortcuts"]
    stdout: StdioCollector {
      id: shortcutsOutput
    }
    stderr: StdioCollector {
      id: shortcutsErrorOutput
    }
    onExited: code => {
      root.shortcutsBusy = false;
      if (code !== 0) {
        root.shortcutsError = root.friendly(shortcutsErrorOutput.text) || I18n.tr("studioAccess.err-generic");
        return;
      }
      try {
        const data = JSON.parse(shortcutsOutput.text);
        root.shortcutApplications = Array.isArray(data.applications) ? data.applications : [];
        root.shortcutsLoaded = true;
        root.shortcutsError = "";
      } catch (error) {
        root.shortcutsError = I18n.tr("studioAccess.err-invalid-response");
      }
    }
  }

  Process {
    id: shortcutAction
    property string pendingKind: ""
    property string pendingLabel: ""
    stderr: StdioCollector {
      id: shortcutActionErrorOutput
    }
    onExited: code => {
      root.shortcutsMutating = false;
      if (code !== 0) {
        root.shortcutsActionError = root.friendly(shortcutActionErrorOutput.text) || I18n.tr("studioAccess.err-generic");
        return;
      }
      root.shortcutsActionError = "";
      if (pendingKind === "edit") {
        root.shortcutsMessage = I18n.tr("studioAccess.perm-shortcuts-edit-requested");
      } else if (pendingKind === "revoke-app") {
        root.shortcutsMessage = I18n.tr("studioAccess.perm-shortcuts-revoked-app", {
                                          "application": pendingLabel
                                        });
        root.refreshShortcuts();
      } else if (pendingKind === "revoke-all") {
        root.shortcutsMessage = I18n.tr("studioAccess.perm-shortcuts-revoked-all");
        root.refreshShortcuts();
      }
      pendingKind = "";
      pendingLabel = "";
    }
  }

  Process {
    id: captureProcess
    command: ["python3", root.script, "capture-list"]
    stdout: StdioCollector {
      id: captureOutput
    }
    stderr: StdioCollector {
      id: captureErrorOutput
    }
    onExited: code => {
      root.captureBusy = false;
      if (code !== 0) {
        root.captureError = root.friendly(captureErrorOutput.text) || I18n.tr("studioAccess.err-generic");
        return;
      }
      try {
        const data = JSON.parse(captureOutput.text);
        root.capturePermissions = Array.isArray(data.permissions) ? data.permissions : [];
        root.captureLoaded = true;
        root.captureError = "";
      } catch (error) {
        root.captureError = I18n.tr("studioAccess.err-invalid-response");
      }
    }
  }

  Process {
    id: captureAction
    property string pendingTarget: ""
    stderr: StdioCollector {
      id: captureActionErrorOutput
    }
    onExited: code => {
      root.captureMutating = false;
      if (code !== 0) {
        root.captureActionError = root.friendly(captureActionErrorOutput.text) || I18n.tr("studioAccess.err-generic");
        return;
      }
      root.captureActionError = "";
      root.captureMessage = pendingTarget === "all" ? I18n.tr("studioAccess.perm-capture-revoked-all") : I18n.tr("studioAccess.perm-capture-revoked-one");
      pendingTarget = "";
      root.refreshCapture();
    }
  }
}
