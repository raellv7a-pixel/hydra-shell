import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import "UmbrielAppearance.js" as Appearance

// Live reader for the rendered Umbriel theme template output and the committed
// Hydra theme fragment. It never writes; the appearance sync helper does.
Item {
  id: root

  property string cachePath: Settings.cacheDir + "umbriel-theme.toml"
  property string themePath: ""
  property bool cacheFilePresent: false
  property bool themeFilePresent: false
  property string cacheText: ""
  property string themeText: ""
  property var discoveredPresets: []
  property string discoveredBorder: ""
  property string discoveryError: ""
  property bool discoveryReady: false
  property bool refreshPending: false
  property string helperScript: Quickshell.shellDir + "/Scripts/python/umbriel_appearance.py"

  visible: false
  width: 0
  height: 0

  readonly property var activeTemplates: {
    const templates = Settings.data && Settings.data.templates ? Settings.data.templates.activeTemplates : [];
    return templates || [];
  }
  readonly property bool templateSourceEnabled: {
    const list = root.activeTemplates;
    for (let index = 0; index < list.length; ++index) {
      const entry = list[index];
      if (entry && entry.id === "umbriel" && entry.enabled)
        return true;
    }
    return false;
  }
  readonly property var cacheInfo: Appearance.parseTemplateColors(root.cacheText)
  readonly property var themeInfo: Appearance.parseTemplateColors(root.themeText)
  readonly property var cacheBorder: root.cacheInfo.border
  readonly property var themeBorder: root.themeInfo.border
  readonly property var border: {
    const result = {};
    for (const key of ["focused", "unfocused", "outer"]) {
      const themeValue = root.themeBorder[key];
      const cacheValue = root.cacheBorder[key];
      if (root.templateSourceEnabled && cacheValue)
        result[key] = cacheValue;
      else if (themeValue)
        result[key] = themeValue;
    }
    return result;
  }
  readonly property var paletteColors: {
    const result = {};
    for (const key of ["accent_primary", "accent_secondary", "warning", "error"]) {
      const themeValue = root.themeInfo.palette[key];
      const cacheValue = root.cacheInfo.palette[key];
      if (root.templateSourceEnabled && cacheValue)
        result[key] = cacheValue;
      else if (themeValue)
        result[key] = themeValue;
    }
    return result;
  }
  readonly property bool cacheAvailable: root.cacheFilePresent && root.cacheInfo.hasBorder
  readonly property bool sourceReady: root.templateSourceEnabled && root.cacheAvailable

  onThemePathChanged: {
    root.themeText = "";
    root.themeFilePresent = false;
  }

  // FileView cannot always watch a missing file (or a missing hydra/ directory).
  // Retry only absent sources while the template is enabled.
  Timer {
    interval: 2000
    repeat: true
    running: root.templateSourceEnabled && (!root.cacheFilePresent ||
      (root.themePath !== "" && !root.themeFilePresent))
    onTriggered: {
      if (!root.cacheFilePresent) cacheView.reload();
      if (!root.themeFilePresent && root.themePath !== "") themeView.reload();
    }
  }

  FileView {
    id: cacheView
    path: root.cachePath
    printErrors: false
    watchChanges: true
    onLoaded: {
      root.cacheText = text();
      root.cacheFilePresent = true;
    }
    onLoadFailed: {
      root.cacheText = "";
      root.cacheFilePresent = false;
    }
    onFileChanged: reload()
  }

  FileView {
    id: themeView
    path: root.themePath
    printErrors: false
    watchChanges: root.themePath !== ""
    onPathChanged: if (path) reload()
    onLoaded: {
      root.themeText = text();
      root.themeFilePresent = true;
    }
    onLoadFailed: {
      root.themeText = "";
      root.themeFilePresent = false;
    }
    onFileChanged: reload()
  }

  Connections {
    target: UmbrielStudioStore
    function onRevisionChanged() {
      root.discoveryReady = false;
      if (discoverProcess.running)
        root.refreshPending = true;
      else
        discoverProcess.running = true;
    }
  }

  Process {
    id: discoverProcess
    command: ["python3", root.helperScript, "discover"]
    running: true
    stdout: StdioCollector {
      id: discoverOutput
    }
    stderr: StdioCollector {
      id: discoverError
    }
    onExited: code => {
      if (root.refreshPending) {
        root.refreshPending = false;
        discoverProcess.running = true;
        return;
      }
      try {
        if (code !== 0)
          throw new Error(discoverError.text.trim() || String(code));
        const data = JSON.parse(discoverOutput.text);
        if (typeof data.border !== "string" || !Array.isArray(data.presets))
          throw new Error("Invalid Umbriel discovery response");
        root.discoveredBorder = data.border;
        root.discoveredPresets = data.presets;
        root.discoveryError = "";
        root.discoveryReady = true;
      } catch (error) {
        root.discoveryReady = false;
        root.discoveryError = I18n.tr("panels.umbriel.gradientPalette.discoveryError", { "error": String(error) });
        Logger.w("UmbrielTemplateColors", root.discoveryError);
      }
    }
  }
}
