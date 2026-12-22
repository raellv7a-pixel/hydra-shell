pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.System
import qs.Services.Theming
import qs.Services.UI

Singleton {
  id: root

  // Suppresses the onDarkModeChanged auto-regenerate reaction while smart mode
  // itself is writing the resolved darkMode — that write is already followed by
  // a generation call further down the same code path, so reacting to it too
  // would spawn a redundant, duplicate generation pass.
  property bool _applyingSmartDecision: false
  property bool recipeUpdateInProgress: false

  // Guards async poster extraction/preview against a newer wallpaper choice.
  property int _themeSeq: 0
  readonly property string posterScript: Quickshell.shellDir + "/Scripts/bash/wallpaper-poster.sh"
  property var _posterCache: ({})
  property var _posterPending: ({})

  Connections {
    target: WallpaperService

    // Only confirmed applications regenerate the shell theme. A rejected or
    // superseded X-Wallpaper request preserves the previous selection/theme.
    function onWallpaperConfirmed(screenName, path) {
      if (root.recipeUpdateInProgress)
        return;
      var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
      if (effectiveMonitor === "" || effectiveMonitor === undefined) {
        effectiveMonitor = Screen.name;
      }

      if (screenName !== effectiveMonitor)
        return;

      var wp = WallpaperService.getWallpaper(effectiveMonitor);
      if (!wp) {
        root._continueAfterWallpaperChanged();
        return;
      }

      var seq = ++root._themeSeq;
      root.resolveThemeImage(wp, function (imagePath) {
        if (seq !== root._themeSeq)
          return;
        // Smart mode: decide dark/light from the new wallpaper's luminance before
        // regenerating, regardless of whether colors come from the wallpaper or a
        // predefined scheme — schedulingMode is "how to decide the mode", which is
        // orthogonal to "where colors come from" (same as "manual"/"location").
        if (Settings.data.colorSchemes.schedulingMode === "wallpaper") {
          TemplateProcessor.previewWallpaperPalette(imagePath, TemplateProcessor.getRecipe(), function (result) {
            if (seq !== root._themeSeq)
              return;
            if (result && result.recommendedMode) {
              root._applyingSmartDecision = true;
              Settings.data.colorSchemes.darkMode = (result.recommendedMode === "dark");
              root._applyingSmartDecision = false;
            }
            root._continueAfterWallpaperChanged();
          });
          return;
        }
        root._continueAfterWallpaperChanged();
      });
    }
  }

  function _continueAfterWallpaperChanged() {
    if (Settings.data.colorSchemes.useWallpaperColors) {
      generateFromWallpaper();
    } else if (ColorSchemeService.lastPredefinedSchemeData) {
      // Regenerate templates only; skip applyScheme so colors.json and scheme reload stay untouched
      // when outputs are unchanged (see template processor skip-identical writes).
      generateFromPredefinedScheme(ColorSchemeService.lastPredefinedSchemeData);
    } else {
      ColorSchemeService.applyScheme(Settings.data.colorSchemes.predefinedScheme);
    }
  }

  Connections {
    target: Settings.data.colorSchemes
    function onDarkModeChanged() {
      if (root._applyingSmartDecision || root.recipeUpdateInProgress)
        return;
      Logger.d("AppThemeService", "Detected dark mode change");
      generate();
    }
    function onMonitorForColorsChanged() {
      if (Settings.data.colorSchemes.useWallpaperColors) {
        Logger.d("AppThemeService", "Monitor for colors changed to:", Settings.data.colorSchemes.monitorForColors);
        generateFromWallpaper();
      }
    }
    function onGenerationMethodChanged() {
      if (root.recipeUpdateInProgress)
        return;
      Logger.d("AppThemeService", "Generation method changed to:", Settings.data.colorSchemes.generationMethod);
      generate();
    }
    function onSurfaceStyleChanged() {
      if (root.recipeUpdateInProgress)
        return;
      if (Settings.data.colorSchemes.useWallpaperColors)
        generateFromWallpaper();
    }
    function onSeedIndexChanged() {
      if (!root.recipeUpdateInProgress && Settings.data.colorSchemes.useWallpaperColors)
        generateFromWallpaper();
    }
    function onMaterialSpecChanged() {
      if (!root.recipeUpdateInProgress && Settings.data.colorSchemes.useWallpaperColors)
        generateFromWallpaper();
    }
  }

  // PUBLIC FUNCTIONS
  function init() {
    Logger.i("AppThemeService", "Service started");

    // Recover users who already enabled the papirusFolders template before
    // the one-time sudo grant existed (or on a machine where it never ran) —
    // don't make them re-toggle the setting to get it working.
    const activeTemplates = Settings.data.templates.activeTemplates || [];
    for (let i = 0; i < activeTemplates.length; i++) {
      if (activeTemplates[i].id === "papirusFolders" && activeTemplates[i].enabled) {
        PapirusFoldersSetupService.ensureConfigured();
        break;
      }
    }
  }

  function generate() {
    if (root.recipeUpdateInProgress)
      return;
    if (Settings.data.colorSchemes.useWallpaperColors) {
      generateFromWallpaper();
    } else {
      // applyScheme will trigger template generation via schemeReader.onLoaded
      ColorSchemeService.applyScheme(Settings.data.colorSchemes.predefinedScheme);
    }
  }

  function generateFromWallpaper() {
    if (root.recipeUpdateInProgress)
      return;
    var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
    if (effectiveMonitor === "" || effectiveMonitor === undefined) {
      effectiveMonitor = Screen.name;
    }

    // While an X-Wallpaper request is in flight its selection is not confirmed
    // yet; the confirmed application will trigger generation on success and a
    // rejection keeps the current theme untouched.
    if (WallpaperService.isDeckPending(effectiveMonitor))
      return;
    const wp = WallpaperService.getWallpaper(effectiveMonitor);
    if (!wp) {
      Logger.e("AppThemeService", "No wallpaper found for monitor:", effectiveMonitor);
      return;
    }
    const mode = Settings.data.colorSchemes.darkMode ? "dark" : "light";
    const seq = ++root._themeSeq;
    // WallpaperService keeps the original path for favorites, preview and IPC;
    // theme extraction receives a valid representative image instead.
    root.resolveThemeImage(wp, function (imagePath) {
      if (seq !== root._themeSeq)
        return;
      TemplateProcessor.processWallpaperColors(imagePath, mode);
    });
  }

  function generateFromPredefinedScheme(schemeData) {
    Logger.i("AppThemeService", "Generating templates from predefined color scheme");
    const mode = Settings.data.colorSchemes.darkMode ? "dark" : "light";
    var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
    if (effectiveMonitor === "" || effectiveMonitor === undefined) {
      effectiveMonitor = Screen.name;
    }
    const wallpaperPath = WallpaperService.getWallpaper(effectiveMonitor) || "";
    const seq = ++root._themeSeq;
    root.resolveThemeImage(wallpaperPath, function (imagePath) {
      if (seq !== root._themeSeq)
        return;
      TemplateProcessor.processPredefinedScheme(schemeData, mode, imagePath);
    });
  }

  // -------------------------------------------------------------------
  // Representative image for video wallpapers (poster cache)
  // -------------------------------------------------------------------
  function _stripFileUrl(path) {
    if (!path || typeof path !== "string")
      return "";
    if (path.startsWith("file://")) {
      try {
        return decodeURIComponent(path.substring(7));
      } catch (e) {
        return path.substring(7);
      }
    }
    return path;
  }

  function _isVideoWallpaper(path) {
    var source = root._stripFileUrl(path).toLowerCase();
    return /\.(mp4|webm|mkv|mov)$/.test(source);
  }

  function resolveThemeImage(path, callback) {
    if (typeof callback !== "function")
      return;
    var original = (path === undefined || path === null) ? "" : String(path);
    if (!original || !root._isVideoWallpaper(original)) {
      callback(original);
      return;
    }
    if (root._posterCache[original]) {
      callback(root._posterCache[original]);
      return;
    }
    if (root._posterPending[original]) {
      root._posterPending[original].push(callback);
      return;
    }
    root._posterPending[original] = [callback];
    var proc = posterProcessComponent.createObject(root, {
                                                     "requestPath": original
                                                   });
    if (!proc) {
      delete root._posterPending[original];
      callback(original);
      return;
    }
    proc.running = true;
  }

  Component {
    id: posterProcessComponent

    Process {
      id: posterProcess

      property string requestPath: ""

      readonly property string sourcePath: root._stripFileUrl(requestPath)
      command: ["bash", root.posterScript, sourcePath, Settings.cacheDir + "wallpaper-posters"]
      stdout: StdioCollector {}
      stderr: StdioCollector {}

      onExited: function (exitCode) {
        var outputPath = posterProcess.stdout.text.trim();
        var resolved = (exitCode === 0 && outputPath.length > 0) ? outputPath : "";
        if (resolved === "")
          Logger.w("AppThemeService", "Poster extraction failed for", sourcePath, posterProcess.stderr.text);
        var key = posterProcess.requestPath;
        var callbacks = root._posterPending[key] || [];
        delete root._posterPending[key];
        if (resolved !== "")
          root._posterCache[key] = resolved;
        var fallback = resolved !== "" ? resolved : key;
        var finished = posterProcess;
        Qt.callLater(function () {
          finished.destroy();
        });
        for (var i = 0; i < callbacks.length; i++) {
          try {
            callbacks[i](fallback);
          } catch (e) {
            Logger.w("AppThemeService", "Theme image callback failed:", e);
          }
        }
      }
    }
  }
}
