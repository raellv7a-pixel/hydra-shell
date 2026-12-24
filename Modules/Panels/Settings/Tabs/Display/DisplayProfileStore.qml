pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "DisplayProfiles.js" as Logic

// Own persistence for Display profiles and named resolution presets. It writes
// one JSON file under the shell config directory and never touches MonitorService
// state or global Settings defaults.
QtObject {
  id: root

  property var layouts: []
  property var resolutions: []
  property string lastSelectedOutput: ""
  property bool loaded: false
  property bool loadFailed: false

  readonly property string filePath: Quickshell.env("HYDRA_DISPLAY_PROFILES_FILE") || ((Settings.configDir || "") + "display-profiles.json")

  function layoutById(id) {
    var key = String(id === undefined || id === null ? "" : id);
    if (key === "")
      return null;
    for (var i = 0; i < root.layouts.length; ++i) {
      if (root.layouts[i] && root.layouts[i].id === key)
        return root.layouts[i];
    }
    return null;
  }

  function resolutionById(id) {
    var key = String(id === undefined || id === null ? "" : id);
    if (key === "")
      return null;
    for (var i = 0; i < root.resolutions.length; ++i) {
      if (root.resolutions[i] && root.resolutions[i].id === key)
        return root.resolutions[i];
    }
    return null;
  }

  function layoutNameExists(name, exceptId) {
    var key = String(name === undefined || name === null ? "" : name).trim().toLowerCase();
    if (key === "")
      return false;
    for (var i = 0; i < root.layouts.length; ++i) {
      var item = root.layouts[i];
      if (!item || item.id === exceptId)
        continue;
      if (String(item.name || "").trim().toLowerCase() === key)
        return true;
    }
    return false;
  }

  function resolutionNameExists(name, exceptId) {
    var key = String(name === undefined || name === null ? "" : name).trim().toLowerCase();
    if (key === "")
      return false;
    for (var i = 0; i < root.resolutions.length; ++i) {
      var item = root.resolutions[i];
      if (!item || item.id === exceptId)
        continue;
      if (String(item.name || "").trim().toLowerCase() === key)
        return true;
    }
    return false;
  }

  function addLayout(profile) {
    if (!root.loaded || !profile || !profile.id)
      return false;
    root.layouts = root.layouts.concat([JSON.parse(JSON.stringify(profile))]);
    root._persist();
    return true;
  }

  function removeLayout(id) {
    if (!root.loaded || !id)
      return false;
    var next = [];
    var removed = false;
    for (var i = 0; i < root.layouts.length; ++i) {
      if (root.layouts[i] && root.layouts[i].id === id) {
        removed = true;
        continue;
      }
      next.push(root.layouts[i]);
    }
    if (!removed)
      return false;
    root.layouts = next;
    root._persist();
    return true;
  }

  function addResolution(preset) {
    if (!root.loaded || !preset || !preset.id)
      return false;
    root.resolutions = root.resolutions.concat([JSON.parse(JSON.stringify(preset))]);
    root._persist();
    return true;
  }

  function removeResolution(id) {
    if (!root.loaded || !id)
      return false;
    var next = [];
    var removed = false;
    for (var i = 0; i < root.resolutions.length; ++i) {
      if (root.resolutions[i] && root.resolutions[i].id === id) {
        removed = true;
        continue;
      }
      next.push(root.resolutions[i]);
    }
    if (!removed)
      return false;
    root.resolutions = next;
    root._persist();
    return true;
  }

  function setLastSelectedOutput(name) {
    var text = String(name === undefined || name === null ? "" : name).trim();
    if (root.lastSelectedOutput === text)
      return;
    root.lastSelectedOutput = text;
    if (root.loaded)
      root._persist();
  }

  function _consume(raw) {
    var parsed = Logic.parseStore(raw === undefined || raw === null ? "" : raw);
    root.layouts = parsed.layouts;
    root.resolutions = parsed.resolutions;
    root.lastSelectedOutput = parsed.lastSelectedOutput;
    root.loadFailed = parsed.error === true;
    root.loaded = true;
  }

  function _persist() {
    if (!root.loaded)
      return false;
    Quickshell.execDetached(["mkdir", "-p", Settings.configDir]);
    adapter.version = Logic.STORE_VERSION;
    adapter.lastSelectedOutput = root.lastSelectedOutput;
    adapter.layouts = JSON.parse(JSON.stringify(root.layouts));
    adapter.resolutions = JSON.parse(JSON.stringify(root.resolutions));
    fileView.writeAdapter();
    return true;
  }

  property FileView fileView: FileView {
    id: fileView
    path: root.filePath
    watchChanges: false
    printErrors: false

    adapter: JsonAdapter {
      id: adapter
      property int version: 1
      property string lastSelectedOutput: ""
      property var layouts: []
      property var resolutions: []
    }

    onLoaded: root._consume(fileView.text())

    onLoadFailed: function (error) {
      root.loaded = true;
      root.loadFailed = false;
    }
  }
}
