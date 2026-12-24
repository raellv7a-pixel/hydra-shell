pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Power
import qs.Services.Theming
import qs.Services.UI

Singleton {
  id: root

  readonly property ListModel fillModeModel: ListModel {}
  readonly property string defaultDirectory: Settings.preprocessPath(Settings.data.wallpaper.directory)
  readonly property string solidColorPrefix: "solid://"

  // All available wallpaper transitions
  readonly property ListModel transitionsModel: ListModel {}

  // All transition keys but filter out "none" and "random" so we are left with the real transitions
  readonly property var allTransitions: Array.from({
                                                     "length": transitionsModel.count
                                                   }, (_, i) => transitionsModel.get(i).key).filter(key => key !== "random" && key != "none")

  property var wallpaperLists: ({})
  property int scanningCount: 0

  // Cache for current wallpapers - can be updated directly since we use signals for notifications
  property var currentWallpapers: ({})

  // Track current alphabetical index for each screen
  property var alphabeticalIndices: ({})

  // Track used wallpapers for random mode (persisted across reboots)
  property var usedRandomWallpapers: ({})

  property bool isInitialized: false
  property string wallpaperCacheFile: ""

  readonly property bool scanning: (scanningCount > 0)
  readonly property string hydraDefaultWallpaper: Quickshell.shellDir + "/Assets/Wallpaper/hydra.png"
  property string defaultWallpaper: hydraDefaultWallpaper

  // Signals for reactive UI updates
  signal wallpaperChanged(string screenName, string path)
  // Emitted after a selection is confirmed on its effective renderer (native
  // or via X-Wallpaper). Theme generation follows this, never an unconfirmed
  // Deck request.
  signal wallpaperConfirmed(string screenName, string path)
  signal wallpaperApplyFailed(string screenName, string path, string error)
  // Emitted when a wallpaper changes
  signal wallpaperProcessingComplete(string screenName, string path, string cachedPath)
  // Emitted when wallpaper processing (resize/cache) is complete. cachedPath is the resized version.
  signal wallpaperDirectoryChanged(string screenName, string directory)
  // Emitted when a monitor's directory changes
  signal wallpaperListChanged(string screenName, int count)

  // Emitted when available wallpapers list changes

  // Browse mode: track current browse path per screen (separate from root directory)
  property var currentBrowsePaths: ({})

  // Wallpaper panel: which appearance slot (light/dark) new selections apply to — like picking a monitor tab
  property string wallpaperSelectionAppearance: "light"

  // Bumped when favorites are added/removed so grid delegates can refresh star state
  property int favoritesRevision: 0

  // Transient X-Wallpaper selector preview, owned by the open selector and
  // painted by Background.qml on previewScreenName. Never persisted, themed
  // or handed to Deck; empty whenever no selector is showing a candidate.
  property string previewScreenName: ""
  property string previewPath: ""

  // After favoriting, refresh snapshot once theme colors finish transitioning
  property var pendingFavoriteSchemeRefresh: null

  // Signal emitted when browse path changes for a screen
  signal browsePathChanged(string screenName, string path)

  Timer {
    id: favoriteSchemeDebounceTimer
    interval: 450
    repeat: false
    property string pendingPath: ""
    property string pendingSlot: ""
    onTriggered: {
      const path = pendingPath;
      const slot = pendingSlot;
      pendingPath = "";
      pendingSlot = "";
      if (path && root.isFavorite(path)) {
        root.updateFavoriteColorScheme(path, slot);
      }
    }
  }

  function scheduleFavoriteSchemeSnapshot(path, slot) {
    Qt.callLater(function () {
      if (root.isFavorite(path)) {
        root.updateFavoriteColorScheme(path, slot);
      }
    });
    favoriteSchemeDebounceTimer.pendingPath = path;
    favoriteSchemeDebounceTimer.pendingSlot = slot;
    favoriteSchemeDebounceTimer.restart();
    if (HydraColor.isTransitioning) {
      root.pendingFavoriteSchemeRefresh = {
        "path": path,
        "slot": slot
      };
    }
  }

  Connections {
    target: Settings.data.wallpaper
    function onDirectoryChanged() {
      root.usedRandomWallpapers = {};
      root.refreshWallpapersList();
      // Emit directory change signals for monitors using the default directory
      if (!Settings.data.wallpaper.enableMultiMonitorDirectories) {
        // All monitors use the main directory
        for (var i = 0; i < Quickshell.screens.length; i++) {
          root.wallpaperDirectoryChanged(Quickshell.screens[i].name, root.defaultDirectory);
        }
      } else {
        // Only monitors without custom directories are affected
        for (var i = 0; i < Quickshell.screens.length; i++) {
          var screenName = Quickshell.screens[i].name;
          var monitor = root.getMonitorConfig(screenName);
          if (!monitor || !monitor.directory) {
            root.wallpaperDirectoryChanged(screenName, root.defaultDirectory);
          }
        }
      }
    }
    function onEnableMultiMonitorDirectoriesChanged() {
      root.usedRandomWallpapers = {};
      root.refreshWallpapersList();
      // Notify all monitors about potential directory changes
      for (var i = 0; i < Quickshell.screens.length; i++) {
        var screenName = Quickshell.screens[i].name;
        root.wallpaperDirectoryChanged(screenName, root.getMonitorDirectory(screenName));
      }
    }
    function onAutomationEnabledChanged() {
      root.toggleRandomWallpaper();
    }
    function onRandomIntervalSecChanged() {
      root.restartRandomWallpaperTimer();
    }
    function onWallpaperChangeModeChanged() {
      // Reset alphabetical indices when mode changes
      root.alphabeticalIndices = {};
      if (Settings.data.wallpaper.automationEnabled) {
        root.restartRandomWallpaperTimer();
        root.setNextWallpaper();
      }
    }
    function onViewModeChanged() {
      // Reset browse paths to root when mode changes
      root.currentBrowsePaths = {};
      root.refreshWallpapersList();
    }
    function onShowHiddenFilesChanged() {
      root.refreshWallpapersList();
    }
    function onUseSolidColorChanged() {
      root._syncDeckSuspension();
      if (Settings.data.wallpaper.useSolidColor) {
        // Release Deck ownership so the native solid layer becomes visible,
        // while the paused Deck surface stops any running player.
        root._releaseDeckTargets(root._activeScreenNames());
        var solidPath = root.createSolidColorPath(Settings.data.wallpaper.solidColor.toString());
        for (var i = 0; i < Quickshell.screens.length; i++) {
          var screenName = Quickshell.screens[i].name;
          root.wallpaperChanged(screenName, solidPath);
          root.wallpaperConfirmed(screenName, solidPath);
        }
      } else if (XWallpaperService.available && !root._wallpaperDisabledByPolicy()) {
        // Restore Deck ownership for local selections without asking the
        // native layer to start a competing video player first.
        for (var j = 0; j < Quickshell.screens.length; j++) {
          var screen = Quickshell.screens[j];
          var wp = root.getWallpaper(screen.name) || root.defaultWallpaper;
          if (!root._isLocalWallpaperPath(wp)) {
            root.wallpaperChanged(screen.name, wp);
            root.wallpaperConfirmed(screen.name, wp);
          }
        }
        root._queueDeckSync();
      } else {
        for (var k = 0; k < Quickshell.screens.length; k++) {
          var name = Quickshell.screens[k].name;
          var path = root.getWallpaper(name) || root.defaultWallpaper;
          root.wallpaperChanged(name, path);
          root.wallpaperConfirmed(name, path);
        }
      }
    }
    function onSolidColorChanged() {
      if (Settings.data.wallpaper.useSolidColor) {
        root._syncDeckSuspension();
        root._releaseDeckTargets(root._activeScreenNames());
        var solidPath = root.createSolidColorPath(Settings.data.wallpaper.solidColor.toString());
        for (var i = 0; i < Quickshell.screens.length; i++) {
          var screenName = Quickshell.screens[i].name;
          root.wallpaperChanged(screenName, solidPath);
          root.wallpaperConfirmed(screenName, solidPath);
        }
      }
    }
    function onSortOrderChanged() {
      root.refreshWallpapersList();
    }
    function onLinkLightAndDarkWallpapersChanged() {
      if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
        root.wallpaperSelectionAppearance = Settings.data.colorSchemes.darkMode ? "dark" : "light";
        root._syncWallpaperSlotsWhenLinking();
      }
      root._notifyAllWallpapersChanged();
    }
  }

  Connections {
    target: Settings.data.colorSchemes
    function onDarkModeChanged() {
      if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
        root.wallpaperSelectionAppearance = Settings.data.colorSchemes.darkMode ? "dark" : "light";
      }
      // Restore scheme from favorite for this light/dark slot before wallpaper refresh
      root.reapplyFavoriteThemeForActiveWallpaper();
      root._notifyAllWallpapersChanged();
    }
  }

  Connections {
    target: WallhavenService
    function onWallpaperDownloaded() {
      root.refreshWallpapersList();
    }
  }

  Connections {
    target: XWallpaperService
    function onAvailableChanged() {
      if (XWallpaperService.available) {
        root._syncDeckSuspension();
        if (!root._wallpaperDisabledByPolicy() && !Settings.data.wallpaper.useSolidColor)
          root._queueDeckSync();
      } else {
        root._onDeckUnavailable();
      }
    }
  }

  Connections {
    target: Quickshell
    function onScreensChanged() {
      for (let i = 0; i < Quickshell.screens.length; i++) {
        root.ensureWallpapersList(Quickshell.screens[i].name);
      }
    }
  }

  Connections {
    target: Settings.data.wallpaper
    function onEnabledChanged() {
      root._onWallpaperPolicyChanged();
    }
  }

  Connections {
    target: Settings.data.hydraPerformance
    function onDisableWallpaperChanged() {
      root._onWallpaperPolicyChanged();
    }
  }

  Connections {
    target: PowerProfileService
    function onHydraPerformanceModeChanged() {
      root._onWallpaperPolicyChanged();
    }
  }

  // -------------------------------------------------
  function init() {
    Logger.i("Wallpaper", "Service started");

    XWallpaperService.init();
    translateModels();
    Qt.callLater(root._dedupeWallpaperFavoritesByPath);

    // Initialize cache file path
    Qt.callLater(() => {
                   if (typeof Settings !== 'undefined' && Settings.cacheDir) {
                     wallpaperCacheFile = Settings.cacheDir + "wallpapers.json";
                     wallpaperCacheView.path = wallpaperCacheFile;
                   }
                 });

    // Note: isInitialized will be set to true in wallpaperCacheView.onLoaded
    Logger.d("Wallpaper", "Triggering initial wallpaper scan");
    Qt.callLater(refreshWallpapersList);
  }

  // Cache restore updates currentWallpapers without _setWallpaper, so wallpaperChanged does not fire.
  function _scheduleThemeSyncFromCachedWallpaper() {
    Qt.callLater(function () {
      root.reapplyFavoriteThemeForActiveWallpaper();
      if (Settings.data.colorSchemes.useWallpaperColors) {
        AppThemeService.generate();
      }
    });
  }

  // -------------------------------------------------
  function translateModels() {
    // Wait for i18n to be ready by retrying every time
    if (!I18n.isLoaded) {
      Qt.callLater(translateModels);
      return;
    }

    // Populate fillModeModel with translated names
    fillModeModel.append({
                           "key": "center",
                           "name": I18n.tr("positions.center"),
                           "uniform": 0.0
                         });
    fillModeModel.append({
                           "key": "crop",
                           "name": I18n.tr("wallpaper.fill-modes.crop"),
                           "uniform": 1.0
                         });
    fillModeModel.append({
                           "key": "fit",
                           "name": I18n.tr("wallpaper.fill-modes.fit"),
                           "uniform": 2.0
                         });
    fillModeModel.append({
                           "key": "stretch",
                           "name": I18n.tr("wallpaper.fill-modes.stretch"),
                           "uniform": 3.0
                         });
    fillModeModel.append({
                           "key": "repeat",
                           "name": I18n.tr("wallpaper.fill-modes.repeat"),
                           "uniform": 4.0
                         });

    // Populate transitionsModel with translated names
    transitionsModel.append({
                              "key": "none",
                              "name": I18n.tr("common.none")
                            });
    transitionsModel.append({
                              "key": "random",
                              "name": I18n.tr("common.random")
                            });
    transitionsModel.append({
                              "key": "fade",
                              "name": I18n.tr("wallpaper.transitions.fade")
                            });
    transitionsModel.append({
                              "key": "disc",
                              "name": I18n.tr("wallpaper.transitions.disc")
                            });
    transitionsModel.append({
                              "key": "stripes",
                              "name": I18n.tr("wallpaper.transitions.stripes")
                            });
    transitionsModel.append({
                              "key": "wipe",
                              "name": I18n.tr("wallpaper.transitions.wipe")
                            });
    transitionsModel.append({
                              "key": "pixelate",
                              "name": I18n.tr("wallpaper.transitions.pixelate")
                            });
    transitionsModel.append({
                              "key": "honeycomb",
                              "name": I18n.tr("wallpaper.transitions.honeycomb")
                            });
  }

  // -------------------------------------------------------------------
  function getFillModeUniform() {
    for (var i = 0; i < fillModeModel.count; i++) {
      const mode = fillModeModel.get(i);
      if (mode.key === Settings.data.wallpaper.fillMode) {
        return mode.uniform;
      }
    }
    // Fallback to crop
    return 1.0;
  }

  // -------------------------------------------------------------------
  // Solid color helpers
  // -------------------------------------------------------------------
  function isSolidColorPath(path) {
    return path && typeof path === "string" && path.startsWith(solidColorPrefix);
  }

  function getSolidColor(path) {
    if (!isSolidColorPath(path)) {
      return null;
    }
    return path.substring(solidColorPrefix.length);
  }

  function createSolidColorPath(colorString) {
    return solidColorPrefix + colorString;
  }

  function setSolidColor(colorString) {
    Settings.data.wallpaper.solidColor = colorString;
    Settings.data.wallpaper.useSolidColor = true;
  }

  // -------------------------------------------------------------------
  // Per-screen wallpaper: persisted as { light, dark } (legacy string loads are normalized)
  // -------------------------------------------------------------------
  function _isSplitWallpaperEntry(entry) {
    if (!entry || typeof entry !== "object") {
      return false;
    }
    return entry.light !== undefined || entry.dark !== undefined;
  }

  function _pathsFromEntry(entry) {
    if (!entry) {
      return {
        light: "",
        dark: ""
      };
    }
    if (typeof entry === "string") {
      return {
        light: entry,
        dark: entry
      };
    }
    return {
      light: entry.light || "",
      dark: entry.dark || ""
    };
  }

  function _cloneWallpaperEntry(entry) {
    if (typeof entry === "string") {
      return {
        light: entry,
        dark: entry
      };
    }
    var p = _pathsFromEntry(entry);
    return {
      light: p.light,
      dark: p.dark
    };
  }

  function _entriesEqual(a, b) {
    if (a === b) {
      return true;
    }
    if (typeof a === "string" && typeof b === "string") {
      return a === b;
    }
    if (typeof a === "string" || typeof b === "string") {
      return false;
    }
    if (!_isSplitWallpaperEntry(a) || !_isSplitWallpaperEntry(b)) {
      return false;
    }
    var pa = _pathsFromEntry(a);
    var pb = _pathsFromEntry(b);
    return pa.light === pb.light && pa.dark === pb.dark;
  }

  function _entryToEffectivePath(entry) {
    if (!entry) {
      return "";
    }
    if (typeof entry === "string") {
      return entry;
    }
    var p = _pathsFromEntry(entry);
    if (Settings.data.colorSchemes.darkMode) {
      return p.dark || p.light || "";
    }
    return p.light || p.dark || "";
  }

  function _normalizeAppearanceSlot(slot) {
    return slot === "dark" ? "dark" : "light";
  }

  function _defaultAppearanceSlotForChange(slot) {
    if (slot === "light" || slot === "dark") {
      return slot;
    }
    return Settings.data.colorSchemes.darkMode ? "dark" : "light";
  }

  function getWallpaperPathForSlot(screenName, appearanceSlot) {
    if (Settings.data.wallpaper.useSolidColor) {
      return createSolidColorPath(Settings.data.wallpaper.solidColor.toString());
    }
    var slot = _normalizeAppearanceSlot(appearanceSlot);
    var entry = currentWallpapers[screenName];
    if (!entry) {
      return "";
    }
    var p = _pathsFromEntry(entry);
    if (slot === "dark") {
      return p.dark || p.light || "";
    }
    return p.light || p.dark || "";
  }

  function getWallpapersEffectiveMap() {
    var out = {};
    for (var i = 0; i < Quickshell.screens.length; i++) {
      var n = Quickshell.screens[i].name;
      out[n] = getWallpaper(n);
    }
    return out;
  }

  function _ensureObjectWallpaperEntries() {
    var names = {};
    Object.keys(currentWallpapers).forEach(function (k) {
      names[k] = true;
    });
    for (var i = 0; i < Quickshell.screens.length; i++) {
      names[Quickshell.screens[i].name] = true;
    }
    const linked = Settings.data.wallpaper.linkLightAndDarkWallpapers;
    Object.keys(names).forEach(function (name) {
      const entry = currentWallpapers[name];
      if (!entry) {
        return;
      }
      if (typeof entry === "string") {
        // Legacy single-path entry: both slots start from it.
        currentWallpapers[name] = {
          light: entry,
          dark: entry
        };
        return;
      }
      if (!_isSplitWallpaperEntry(entry)) {
        return;
      }
      const p = _pathsFromEntry(entry);
      currentWallpapers[name] = linked ? {
                                           light: p.light || p.dark || "",
                                           dark: p.dark || p.light || ""
                                         } : {
        light: p.light || "",
        dark: p.dark || ""
      };
    });
    saveTimer.restart();
  }

  function _notifyAllWallpapersChanged() {
    var names = root._activeScreenNames();
    var confirmedNames = [];
    if (XWallpaperService.available) {
      names.forEach(function (name) {
        if (root._deckPending[name] !== undefined)
          return;
        var managed = root._deckManaged[name];
        if (!managed) {
          confirmedNames.push(name);
          return;
        }
        var wp = root.getWallpaper(name);
        if (!wp || root.isSolidColorPath(wp) || !root._isLocalWallpaperPath(wp)) {
          root._releaseDeckScreen(name);
          confirmedNames.push(name);
          return;
        }
        if (root._localPath(managed.path) === root._localPath(wp)) {
          confirmedNames.push(name);
          return;
        }
        // Effective appearance pair changed: re-apply to Deck. A rejection
        // restores the last confirmed entry from _confirmedEntries.
        root._startDeckApply(name, [name], wp, root._defaultAppearanceSlotForChange(undefined), [name]);
      });
    } else {
      root._releaseDeckTargets(names);
      names.forEach(function (name) {
        confirmedNames.push(name);
      });
    }
    for (var i = 0; i < Quickshell.screens.length; i++) {
      var n = Quickshell.screens[i].name;
      var effective = getWallpaper(n);
      root.wallpaperChanged(n, effective);
      if (confirmedNames.indexOf(n) !== -1) {
        root._markConfirmed(n);
        root.wallpaperConfirmed(n, effective);
      }
    }
  }

  // -------------------------------------------------------------------
  // Get specific monitor wallpaper data
  function getMonitorConfig(screenName) {
    const monitors = Settings.data.wallpaper.monitorDirectories;
    if (monitors === undefined) {
      return undefined;
    }
    for (let i = 0; i < monitors.length; i++) {
      if (monitors[i].name !== undefined && monitors[i].name === screenName) {
        return monitors[i];
      }
    }
    return undefined;
  }

  // -------------------------------------------------------------------
  // Get specific monitor directory
  function getMonitorDirectory(screenName) {
    if (!Settings.data.wallpaper.enableMultiMonitorDirectories) {
      return root.defaultDirectory;
    }

    var monitor = getMonitorConfig(screenName);
    if (monitor !== undefined && monitor.directory !== undefined) {
      return Settings.preprocessPath(monitor.directory);
    }

    // Fall back to the main/single directory
    return root.defaultDirectory;
  }

  // -------------------------------------------------------------------
  // Set specific monitor directory
  function setMonitorDirectory(screenName, directory) {
    var monitors = Settings.data.wallpaper.monitorDirectories || [];
    var found = false;

    // Create a new array with updated values
    var newMonitors = monitors.map(function (monitor) {
      if (monitor.name === screenName) {
        found = true;
        return {
          "name": screenName,
          "directory": directory,
          "wallpaper": monitor.wallpaper || ""
        };
      }
      return monitor;
    });

    if (!found) {
      newMonitors.push({
                         "name": screenName,
                         "directory": directory,
                         "wallpaper": ""
                       });
    }

    // Update Settings with new array to ensure proper persistence
    Settings.data.wallpaper.monitorDirectories = newMonitors.slice();
    root.wallpaperDirectoryChanged(screenName, Settings.preprocessPath(directory));
  }

  // -------------------------------------------------------------------
  // Get specific monitor wallpaper - now from cache
  function getWallpaper(screenName) {
    // Return solid color path when in solid color mode
    if (Settings.data.wallpaper.useSolidColor) {
      return createSolidColorPath(Settings.data.wallpaper.solidColor.toString());
    }
    var entry = currentWallpapers[screenName];
    if (entry) {
      var effective = _entryToEffectivePath(entry);
      if (effective) {
        return effective;
      }
    }

    // Try to inherit wallpaper from another active screen
    var inherited = _inheritWallpaperFromExistingScreen(screenName);
    if (inherited) {
      return inherited;
    }

    return root.defaultWallpaper;
  }

  // -------------------------------------------------------------------
  // -------------------------------------------------------------------
  // "Apply intent" ticketing: lets async apply flows (Wallhaven downloads,
  // grading exports, video downloads) detect that a newer pick landed for
  // the same target while they were in flight, so their eventual
  // completion can be dropped instead of clobbering whatever the user
  // picked afterwards. changeWallpaper() bumps the generation on every
  // call, sync or async, so any ticket taken before it is now stale.
  property var _applyIntentGeneration: ({})

  function _applyIntentKey(screenName) {
    return screenName === undefined ? "__all__" : screenName;
  }

  function _bumpApplyIntent(screenName) {
    if (screenName === undefined) {
      var names = new Set(Object.keys(currentWallpapers));
      for (var i = 0; i < Quickshell.screens.length; i++) {
        names.add(Quickshell.screens[i].name);
      }
      names.forEach(name => {
                      _applyIntentGeneration[name] = (_applyIntentGeneration[name] || 0) + 1;
                    });
    } else {
      _applyIntentGeneration[screenName] = (_applyIntentGeneration[screenName] || 0) + 1;
    }
    // Any selection also invalidates older "all monitors" tickets.
    _applyIntentGeneration["__all__"] = (_applyIntentGeneration["__all__"] || 0) + 1;
  }

  // Call before starting async work (a download, an export) that will
  // eventually apply a wallpaper to screenName. Hold onto the returned
  // ticket and check isApplyIntentCurrent(ticket) once the async work
  // completes, before actually applying.
  function beginApplyIntent(screenName) {
    _bumpApplyIntent(screenName);
    var key = _applyIntentKey(screenName);
    return {
      "key": key,
      "token": _applyIntentGeneration[key]
    };
  }

  function isApplyIntentCurrent(ticket) {
    return !!ticket && _applyIntentGeneration[ticket.key] === ticket.token;
  }

  // -------------------------------------------------------------------
  // X-Wallpaper (Deck) application integration
  // -------------------------------------------------------------------
  // Per-screen effective renderer bookkeeping. A screen is deck-active while
  // an apply is pending or confirmed, and Background unloads its native
  // renderer for it so only one wallpaper surface exists per output.
  property var _deckManaged: ({})
  property var _deckPending: ({})
  property var _deckOps: ({})
  property var _confirmedEntries: ({})
  property int _deckOpSeq: 0
  property int deckRevision: 0
  property bool _deckSyncQueued: false

  // User selection tickets cover async file validation before a new desired
  // state is committed. Internal restores use _startDeckApply directly and
  // never take a selection ticket.
  property int _selectionSeq: 0
  property var _pendingSelections: ({})
  property var _pendingFavoriteTheme: null
  property var _nextFavoriteThemeRequest: null
  readonly property string wallpaperValidateScript: Quickshell.shellDir + "/Scripts/bash/wallpaper-validate.sh"

  Component {
    id: wallpaperValidateComponent

    Process {
      id: wallpaperValidateProcess

      property string validationPath: ""
      property int validationToken: 0

      command: ["bash", root.wallpaperValidateScript, validationPath]
      stdout: StdioCollector {}
      stderr: StdioCollector {}

      onExited: function (exitCode) {
        var message = String(wallpaperValidateProcess.stderr.text || "").trim();
        var token = wallpaperValidateProcess.validationToken;
        var proc = wallpaperValidateProcess;
        root._onWallpaperValidationFinished(token, exitCode, message);
        Qt.callLater(function () {
          proc.destroy();
        });
      }
    }
  }

  function _markConfirmed(screenName) {
    if (root.currentWallpapers[screenName] !== undefined)
      root._confirmedEntries[screenName] = root._cloneWallpaperEntry(root.currentWallpapers[screenName]);
    else
      delete root._confirmedEntries[screenName];
  }

  function isDeckManaged(screenName) {
    return !!root._deckManaged[screenName];
  }

  function isDeckPending(screenName) {
    return root._deckPending[screenName] !== undefined;
  }

  function isDeckActive(screenName) {
    return root.isDeckManaged(screenName) || root.isDeckPending(screenName);
  }

  function _bumpDeckRevision() {
    root.deckRevision++;
  }

  function _localPath(path) {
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

  function _isLocalWallpaperPath(path) {
    if (!path || typeof path !== "string")
      return false;
    if (root.isSolidColorPath(path))
      return false;
    if (path.startsWith("http://") || path.startsWith("https://"))
      return false;
    return root._localPath(path).length > 0;
  }

  function _wallpaperDisabledByPolicy() {
    return !Settings.data.wallpaper.enabled || (PowerProfileService.hydraPerformanceMode && Settings.data.hydraPerformance.disableWallpaper);
  }

  function _deckShouldSuspend() {
    return root._wallpaperDisabledByPolicy() || !!Settings.data.wallpaper.useSolidColor;
  }

  function _syncDeckSuspension() {
    XWallpaperService.setSuspended(root._deckShouldSuspend());
  }

  function _shouldUseXWallpaper(path) {
    if (root._wallpaperDisabledByPolicy())
      return false;
    return XWallpaperService.available && root._isLocalWallpaperPath(path);
  }

  function _onWallpaperPolicyChanged() {
    root._syncDeckSuspension();
    if (!XWallpaperService.available)
      return;
    if (root._wallpaperDisabledByPolicy() || Settings.data.wallpaper.useSolidColor)
      return;
    root._queueDeckSync();
  }

  function _activeScreenNames() {
    var out = [];
    var seen = {};
    for (var i = 0; i < Quickshell.screens.length; i++) {
      var screen = Quickshell.screens[i];
      var n = (screen && screen.name) ? screen.name : "";
      if (n !== "" && !seen[n]) {
        seen[n] = true;
        out.push(n);
      }
    }
    return out;
  }

  function _targetScreenNames(screenName) {
    if (screenName !== undefined && screenName !== null && screenName !== "")
      return [screenName];
    var out = [];
    var seen = {};
    for (var i = 0; i < Quickshell.screens.length; i++) {
      var screen = Quickshell.screens[i];
      var n = (screen && screen.name) ? screen.name : "";
      if (n !== "" && !seen[n]) {
        seen[n] = true;
        out.push(n);
      }
    }
    Object.keys(root.currentWallpapers).forEach(function (name) {
      if (name && !seen[name]) {
        seen[name] = true;
        out.push(name);
      }
    });
    return out;
  }

  function _invalidateDeckOps(output, managedScreens) {
    var newSet = {};
    managedScreens.forEach(function (name) {
      newSet[name] = true;
    });
    var changed = false;
    Object.keys(root._deckOps).forEach(function (key) {
      var op = root._deckOps[key];
      if (!op || op.stale)
        return;
      var overlap = op.output === "*" || output === "*";
      if (!overlap) {
        for (var i = 0; i < op.managedScreens.length; i++) {
          if (newSet[op.managedScreens[i]]) {
            overlap = true;
            break;
          }
        }
      }
      if (!overlap)
        return;
      op.stale = true;
      delete root._deckOps[key];
      op.managedScreens.forEach(function (name) {
        if (root._deckPending[name] === op.token) {
          delete root._deckPending[name];
          changed = true;
        }
      });
    });
    return changed;
  }

  function _releaseDeckScreen(screenName) {
    var changed = false;
    if (root._deckManaged[screenName]) {
      delete root._deckManaged[screenName];
      changed = true;
    }
    if (root._deckPending[screenName] !== undefined) {
      var heldToken = root._deckPending[screenName];
      delete root._deckPending[screenName];
      changed = true;
      var heldOp = root._deckOps[heldToken];
      if (heldOp) {
        heldOp.stale = true;
        delete root._deckOps[heldToken];
        heldOp.managedScreens.forEach(function (name) {
          if (root._deckPending[name] === heldToken)
            delete root._deckPending[name];
        });
      }
    }
    if (changed)
      root._bumpDeckRevision();
  }

  function _releaseDeckTargets(targets) {
    var changed = false;
    targets.forEach(function (name) {
      if (root._deckManaged[name]) {
        delete root._deckManaged[name];
        changed = true;
      }
      if (root._deckPending[name] !== undefined) {
        var heldToken = root._deckPending[name];
        delete root._deckPending[name];
        changed = true;
        var heldOp = root._deckOps[heldToken];
        if (heldOp) {
          heldOp.stale = true;
          delete root._deckOps[heldToken];
          heldOp.managedScreens.forEach(function (other) {
            if (root._deckPending[other] === heldToken)
              delete root._deckPending[other];
          });
        }
      }
    });
    if (changed)
      root._bumpDeckRevision();
  }

  function _createDeckOp(screenName, stateScreens, path, slot, managedScreens, selectionToken) {
    var output = (screenName === undefined || screenName === null || screenName === "") ? "*" : screenName;
    var managed = (managedScreens && managedScreens.length > 0) ? managedScreens.slice() : (output === "*" ? root._activeScreenNames() : stateScreens.slice());
    if (managed.length === 0)
      managed = stateScreens.slice();
    var token = ++root._deckOpSeq;
    root._invalidateDeckOps(output, managed);
    var op = {
      "token": token,
      "output": output,
      "path": path,
      "slot": slot,
      "screens": stateScreens.slice(),
      "managedScreens": managed,
      "stale": false,
      "selectionToken": selectionToken
    };
    root._deckOps[token] = op;
    managed.forEach(function (name) {
      root._deckPending[name] = token;
    });
    root._bumpDeckRevision();
    return op;
  }

  function _dispatchDeckOp(op) {
    if (!op || op.stale)
      return;
    var params = XWallpaperService.buildApplyParams(op.path, op.output);
    XWallpaperService.apply(params, function (result, error) {
      root._onDeckApplyFinished(op.token, result, error);
    });
  }

  function _startDeckApply(screenName, stateScreens, path, slot, managedScreens, selectionToken) {
    var op = root._createDeckOp(screenName, stateScreens, path, slot, managedScreens, selectionToken);
    root._dispatchDeckOp(op);
    return op.token;
  }

  function _onDeckApplyFinished(token, result, error) {
    var op = root._deckOps[token];
    if (!op || op.stale)
      return;
    delete root._deckOps[token];
    var current = true;
    for (var i = 0; i < op.managedScreens.length; i++) {
      if (root._deckPending[op.managedScreens[i]] !== token) {
        current = false;
        break;
      }
    }
    if (!current) {
      op.managedScreens.forEach(function (name) {
        if (root._deckPending[name] === token)
          delete root._deckPending[name];
      });
      root._bumpDeckRevision();
      return;
    }
    if (error) {
      op.managedScreens.forEach(function (name) {
        if (root._deckPending[name] === token)
          delete root._deckPending[name];
      });
      if (op.selectionToken !== undefined && op.selectionToken !== null)
        root._clearPendingFavoriteTheme(op.selectionToken);
      // Restore the last confirmed selection, discarding any stale chain of
      // unconfirmed picks, while keeping Deck ownership if it was confirmed.
      op.screens.forEach(function (name) {
        var confirmed = root._confirmedEntries[name];
        if (confirmed === null || confirmed === undefined) {
          if (root.currentWallpapers[name] !== undefined)
            delete root.currentWallpapers[name];
        } else {
          root.currentWallpapers[name] = root._cloneWallpaperEntry(confirmed);
        }
      });
      saveTimer.restart();
      root._bumpDeckRevision();
      Logger.w("Wallpaper", "X-Wallpaper apply failed for", op.path, "-", error || "unknown error");
      op.managedScreens.forEach(function (name) {
        root.wallpaperChanged(name, root.getWallpaper(name));
        root.wallpaperApplyFailed(name, op.path, error || "X-Wallpaper apply failed");
      });
      return;
    }
    op.screens.forEach(function (name) {
      root._markConfirmed(name);
    });
    op.managedScreens.forEach(function (name) {
      if (root._deckPending[name] === token)
        delete root._deckPending[name];
      root._deckManaged[name] = {
        "path": op.path,
        "token": token
      };
    });
    root._bumpDeckRevision();
    Logger.d("Wallpaper", "X-Wallpaper applied", op.path, "to", op.managedScreens.join(","));
    op.managedScreens.forEach(function (name) {
      root._emitWallpaperConfirmed(name, op.path, op.selectionToken);
    });
  }

  function _queueDeckSync() {
    if (root._deckSyncQueued)
      return;
    root._deckSyncQueued = true;
    Qt.callLater(function () {
      root._deckSyncQueued = false;
      root._syncDeckOnReady();
    });
  }

  function _syncDeckOnReady() {
    root._syncDeckSuspension();
    if (!XWallpaperService.available || !root.isInitialized || !Settings.isLoaded)
      return;
    if (root._wallpaperDisabledByPolicy() || Settings.data.wallpaper.useSolidColor)
      return;
    var names = root._activeScreenNames();
    if (names.length === 0)
      return;
    XWallpaperService.request("wall.outputs", {}, function (result, error) {
      if (!XWallpaperService.available || error || !result)
        return;
      var outputs = Array.isArray(result.outputs) ? result.outputs : [];
      var byName = {};
      outputs.forEach(function (out) {
        if (out && out.name)
          byName[out.name] = out;
      });
      names.forEach(function (name) {
        if (root._deckPending[name] !== undefined)
          return;
        var wp = root.getWallpaper(name);
        if (!wp || root.isSolidColorPath(wp) || !root._isLocalWallpaperPath(wp)) {
          root._releaseDeckScreen(name);
          return;
        }
        var out = byName[name] || null;
        if (!out || out.connected === false) {
          root._releaseDeckScreen(name);
          return;
        }
        var desiredPath = root._localPath(wp);
        var shownPath = out.path ? root._localPath(out.path) : "";
        if (shownPath !== "" && shownPath === desiredPath) {
          if (!root._deckManaged[name]) {
            root._deckManaged[name] = {
              "path": wp,
              "token": -1
            };
            root._bumpDeckRevision();
          }
          root._markConfirmed(name);
          root.wallpaperConfirmed(name, wp);
          return;
        }
        // Restore the Hydra selection for this output after a daemon restart.
        root._startDeckApply(name, [name], wp, root._defaultAppearanceSlotForChange(undefined), [name]);
      });
    });
  }

  function _onDeckUnavailable() {
    var tokens = Object.keys(root._deckOps);
    tokens.forEach(function (key) {
      var op = root._deckOps[key];
      if (op)
        root._onDeckApplyFinished(op.token, null, "X-Wallpaper daemon unavailable");
    });
    root._deckOps = {};
    root._deckPending = {};
    root._deckManaged = {};
    root._bumpDeckRevision();
    var names = root._activeScreenNames();
    names.forEach(function (name) {
      root.wallpaperChanged(name, root.getWallpaper(name));
    });
  }

  function changeWallpaper(path, screenName, appearanceSlot) {
    var favoriteRequest = root._nextFavoriteThemeRequest;
    root._nextFavoriteThemeRequest = null;

    _bumpApplyIntent(screenName);

    var slot = _defaultAppearanceSlotForChange(appearanceSlot);

    var allScreenNames = new Set(Object.keys(currentWallpapers));
    for (var i = 0; i < Quickshell.screens.length; i++) {
      allScreenNames.add(Quickshell.screens[i].name);
    }

    var stateTargets = (screenName !== undefined) ? [screenName] : Array.from(allScreenNames);
    var output = (screenName === undefined) ? "*" : screenName;
    var managedScreens = (output === "*") ? root._activeScreenNames() : [screenName];
    if (managedScreens.length === 0)
      managedScreens = stateTargets.slice();

    var token = ++root._selectionSeq;
    var selection = {
      "token": token,
      "screenName": screenName,
      "path": path,
      "slot": slot,
      "output": output,
      "stateTargets": stateTargets,
      "managedScreens": managedScreens,
      "stale": false
    };

    root._invalidateOverlappingSelections(selection);
    if (root._pendingFavoriteTheme && root._favoriteThemeOverlapsSelection(root._pendingFavoriteTheme, selection))
      root._pendingFavoriteTheme = null;
    if (favoriteRequest) {
      root._pendingFavoriteTheme = {
        "selectionToken": token,
        "path": path,
        "screenName": screenName,
        "appearanceSlot": favoriteRequest.appearanceSlot
      };
    }

    // Local image/video candidates are validated asynchronously before any
    // desired state, theme or Deck request is touched. Internal restores do
    // not pass through changeWallpaper.
    if (root._isLocalWallpaperPath(path)) {
      root._beginWallpaperValidation(selection);
      return token;
    }
    root._finishValidatedSelection(selection);
    return token;
  }

  function _sameWallpaperPath(a, b) {
    if (a === b)
      return true;
    if (!a || !b)
      return false;
    return root._localPath(a) === root._localPath(b);
  }

  function _selectionOverlaps(a, b) {
    if (!a || !b)
      return false;
    if (a.output === "*" || b.output === "*")
      return true;
    return a.output === b.output;
  }

  function _favoriteThemeOverlapsSelection(pending, selection) {
    if (!pending || !selection)
      return false;
    var target = (pending.screenName === undefined || pending.screenName === null || pending.screenName === "") ? "*" : pending.screenName;
    return target === "*" || selection.output === "*" || target === selection.output;
  }

  function _invalidateOverlappingSelections(selection) {
    Object.keys(root._pendingSelections).forEach(function (key) {
      var pending = root._pendingSelections[key];
      if (!pending || pending.stale || pending.token === selection.token)
        return;
      if (!root._selectionOverlaps(pending, selection))
        return;
      pending.stale = true;
      delete root._pendingSelections[key];
    });
  }

  function _clearPendingFavoriteTheme(selectionToken) {
    var pending = root._pendingFavoriteTheme;
    if (!pending)
      return;
    if (selectionToken !== undefined && selectionToken !== null && pending.selectionToken !== selectionToken)
      return;
    root._pendingFavoriteTheme = null;
  }

  function _entryForSelection(screenName, path, slot) {
    var oldEntry = root.currentWallpapers[screenName];
    var paths = root._pathsFromEntry(oldEntry);
    if (Settings.data.wallpaper.linkLightAndDarkWallpapers)
      return {
        "light": path,
        "dark": path
      };
    if (slot === "dark")
      return {
        "light": paths.light || "",
        "dark": path
      };
    return {
      "light": path,
      "dark": paths.dark || ""
    };
  }

  function _selectionEntryEquals(screenName, path, slot) {
    if (root.currentWallpapers[screenName] === undefined)
      return false;
    return root._entriesEqual(root.currentWallpapers[screenName], root._entryForSelection(screenName, path, slot));
  }

  function _isSelectionStateEqual(selection) {
    if (selection.stateTargets.length === 0)
      return false;
    for (var i = 0; i < selection.stateTargets.length; i++) {
      var name = selection.stateTargets[i];
      if (!root._selectionEntryEquals(name, selection.path, selection.slot))
        return false;
      if (!root._sameWallpaperPath(root.getWallpaper(name), selection.path))
        return false;
    }
    return true;
  }

  function _isDeckManagedForSelection(selection) {
    if (selection.managedScreens.length === 0)
      return false;
    for (var i = 0; i < selection.managedScreens.length; i++) {
      var name = selection.managedScreens[i];
      if (root._deckPending[name] !== undefined)
        return false;
      var managed = root._deckManaged[name];
      if (!managed || !root._sameWallpaperPath(managed.path, selection.path))
        return false;
    }
    return true;
  }

  function _applyPendingFavoriteTheme(screenName, path, selectionToken) {
    var pending = root._pendingFavoriteTheme;
    if (!pending)
      return;
    if (selectionToken === undefined || selectionToken === null || pending.selectionToken !== selectionToken)
      return;
    if (!root._sameWallpaperPath(pending.path, path))
      return;
    if (pending.screenName !== undefined && pending.screenName !== null && pending.screenName !== "" && pending.screenName !== screenName)
      return;
    root._pendingFavoriteTheme = null;
    var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
    if (effectiveMonitor === "" || effectiveMonitor === undefined) {
      effectiveMonitor = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }
    if (pending.screenName !== undefined && pending.screenName !== null && pending.screenName !== "" && pending.screenName !== effectiveMonitor)
      return;
    var favorite = root.favoriteEntryForPath(path);
    if (!favorite)
      return;
    var slot = pending.appearanceSlot;
    if (slot === undefined || slot === null || slot === "")
      slot = root.wallpaperSelectionAppearance;
    slot = root._normalizeAppearanceSlot(slot);
    var schemeSlot = slot;
    if (Settings.data.wallpaper.linkLightAndDarkWallpapers)
      schemeSlot = root._favoriteAppearanceSlot(favorite);
    // The wallpaperConfirmed signal below lets AppThemeService generate once
    // with the favorite recipe, replacing the premature apply that used to
    // run before validation and Deck confirmation.
    const previousBatch = AppThemeService.recipeUpdateInProgress;
    AppThemeService.recipeUpdateInProgress = true;
    try {
      root._applyFavoriteThemeFromEntry(favorite, schemeSlot);
    } finally {
      AppThemeService.recipeUpdateInProgress = previousBatch;
    }
  }

  function _emitWallpaperConfirmed(screenName, path, selectionToken) {
    if (selectionToken !== undefined && selectionToken !== null)
      root._applyPendingFavoriteTheme(screenName, path, selectionToken);
    root.wallpaperConfirmed(screenName, path);
  }

  function _beginWallpaperValidation(selection) {
    root._pendingSelections[selection.token] = selection;
    var proc = wallpaperValidateComponent.createObject(root, {
                                                        "validationPath": root._localPath(selection.path),
                                                        "validationToken": selection.token
                                                      });
    if (!proc) {
      delete root._pendingSelections[selection.token];
      root._failSelection(selection, "Unable to start wallpaper validation");
      return;
    }
    proc.running = true;
  }

  function _onWallpaperValidationFinished(token, exitCode, stderrText) {
    var selection = root._pendingSelections[token];
    if (!selection)
      return;
    delete root._pendingSelections[token];
    if (selection.stale)
      return;
    if (exitCode !== 0) {
      var reason = (stderrText && stderrText.length > 0) ? stderrText : ("Wallpaper validation failed (exit code " + exitCode + ")");
      root._failSelection(selection, reason);
      return;
    }
    root._finishValidatedSelection(selection);
  }

  function _failSelection(selection, error) {
    root._clearPendingFavoriteTheme(selection.token);
    Logger.w("Wallpaper", "Rejected wallpaper", selection.path, "for", selection.output, "-", error);
    var targets = (selection.managedScreens && selection.managedScreens.length > 0) ? selection.managedScreens : selection.stateTargets;
    targets.forEach(function (name) {
      root.wallpaperApplyFailed(name, selection.path, error);
    });
  }

  function _completeSelectionNoop(selection) {
    var targets = (selection.managedScreens && selection.managedScreens.length > 0) ? selection.managedScreens : selection.stateTargets;
    targets.forEach(function (name) {
      if (root.currentWallpapers[name] !== undefined)
        root._markConfirmed(name);
    });
    targets.forEach(function (name) {
      root._emitWallpaperConfirmed(name, selection.path, selection.token);
    });
  }

  function _finishValidatedSelection(selection) {
    if (selection.stale)
      return;

    var wasSolid = !!Settings.data.wallpaper.useSolidColor;
    if (!wasSolid && root._isSelectionStateEqual(selection)) {
      var usingDeckForNoop = root._shouldUseXWallpaper(selection.path);
      if (!usingDeckForNoop || root._isDeckManagedForSelection(selection)) {
        root._completeSelectionNoop(selection);
        return;
      }
    }

    // Validation passed: only now change solid mode, favorites, desired
    // state, or contact X-Wallpaper.
    if (wasSolid)
      Settings.data.wallpaper.useSolidColor = false;

    // Save current favorite color schemes before switching away.
    // This must happen before applyFavoriteTheme (called by the UI)
    // overwrites the settings that _createFavoriteEntry reads.
    root._saveOutgoingFavorites(selection.path, selection.screenName, selection.slot);

    var stateTargets = selection.stateTargets;
    var slot = selection.slot;
    var path = selection.path;

    if (root._shouldUseXWallpaper(path)) {
      root._syncDeckSuspension();
      // Mark pending before emitting wallpaperChanged; Background keeps the
      // old native surface until Deck confirms ownership.
      var op = root._createDeckOp(selection.screenName, stateTargets, path, slot, selection.managedScreens, selection.token);
      if (selection.screenName !== undefined) {
        root._setWallpaper(selection.screenName, path, slot);
      } else {
        stateTargets.forEach(function (name) {
          root._setWallpaper(name, path, slot);
        });
      }
      root._dispatchDeckOp(op);
      return;
    }

    root._releaseDeckTargets(stateTargets);
    if (selection.screenName !== undefined) {
      var changed = root._setWallpaper(selection.screenName, path, slot);
      if (changed || root._selectionEntryEquals(selection.screenName, path, slot)) {
        root._markConfirmed(selection.screenName);
        root._emitWallpaperConfirmed(selection.screenName, path, selection.token);
      }
    } else {
      var confirmedNames = [];
      stateTargets.forEach(function (name) {
        var didChange = root._setWallpaper(name, path, slot);
        if (didChange || root._selectionEntryEquals(name, path, slot))
          confirmedNames.push(name);
      });
      confirmedNames.forEach(function (name) {
        root._markConfirmed(name);
        root._emitWallpaperConfirmed(name, path, selection.token);
      });
    }
  }

  // -------------------------------------------------------------------
  // Save the color scheme of any favorited wallpapers that are about
  // to be replaced, while the current settings still reflect them.
  function _saveOutgoingFavorites(newPath, screenName, appearanceSlot) {
    var paths = [];
    var slot = _normalizeAppearanceSlot(appearanceSlot);

    function collectFromEntry(e) {
      if (!e) {
        return;
      }
      if (typeof e === "string") {
        if (e && e !== newPath) {
          paths.push(e);
        }
        return;
      }
      if (!_isSplitWallpaperEntry(e)) {
        return;
      }
      var p = _pathsFromEntry(e);
      if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
        if (p.light && p.light !== newPath) {
          paths.push(p.light);
        }
        if (p.dark && p.dark !== newPath && p.dark !== p.light) {
          paths.push(p.dark);
        }
      } else {
        var old = slot === "dark" ? p.dark : p.light;
        if (old && old !== newPath) {
          paths.push(old);
        }
      }
    }

    if (screenName !== undefined) {
      collectFromEntry(currentWallpapers[screenName]);
    } else {
      var names = new Set(Object.keys(currentWallpapers));
      for (var i = 0; i < Quickshell.screens.length; i++) {
        names.add(Quickshell.screens[i].name);
      }
      names.forEach(function (name) {
        collectFromEntry(currentWallpapers[name]);
      });
    }

    var unique = [];
    for (var j = 0; j < paths.length; j++) {
      if (unique.indexOf(paths[j]) === -1) {
        unique.push(paths[j]);
      }
    }

    unique.forEach(function (path) {
      if (!path || path === newPath) {
        return;
      }
      var favIdx = _findAnyFavoriteIndexForPath(path);
      if (favIdx === _favoriteNotFound) {
        return;
      }
      var app = _favoriteAppearanceSlot(Settings.data.wallpaper.favorites[favIdx]);
      updateFavoriteColorScheme(path, app);
    });
  }

  // -------------------------------------------------------------------
  function _inheritWallpaperFromExistingScreen(screenName) {
    for (var i = 0; i < Quickshell.screens.length; i++) {
      var otherName = Quickshell.screens[i].name;
      if (otherName === screenName) {
        continue;
      }
      var entry = currentWallpapers[otherName];
      if (!entry) {
        continue;
      }
      var cloned = _cloneWallpaperEntry(entry);
      if (_entriesEqual(currentWallpapers[screenName], cloned)) {
        return _entryToEffectivePath(cloned);
      }
      currentWallpapers[screenName] = cloned;
      saveTimer.restart();
      root.wallpaperChanged(screenName, _entryToEffectivePath(cloned));
      if (randomWallpaperTimer.running) {
        randomWallpaperTimer.restart();
      }
      return _entryToEffectivePath(cloned);
    }
    return "";
  }

  function _syncWallpaperSlotsWhenLinking() {
    var names = new Set(Object.keys(currentWallpapers));
    for (var i = 0; i < Quickshell.screens.length; i++) {
      names.add(Quickshell.screens[i].name);
    }
    names.forEach(function (name) {
      var e = currentWallpapers[name];
      if (!e) {
        return;
      }
      var eff = _entryToEffectivePath(e);
      if (!eff) {
        return;
      }
      var merged = {
        light: eff,
        dark: eff
      };
      if (_entriesEqual(e, merged)) {
        return;
      }
      currentWallpapers[name] = merged;
      saveTimer.restart();
      root.wallpaperChanged(name, eff);
    });
    if (randomWallpaperTimer.running) {
      randomWallpaperTimer.restart();
    }
  }

  function _setWallpaper(screenName, path, appearanceSlot) {
    if (path === "" || path === undefined) {
      return false;
    }

    if (screenName === undefined) {
      Logger.w("Wallpaper", "setWallpaper", "no screen specified");
      return false;
    }

    var slot = _normalizeAppearanceSlot(appearanceSlot);
    var oldEntry = currentWallpapers[screenName];
    var p = _pathsFromEntry(oldEntry);
    var newEntry;
    if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
      newEntry = {
        light: path,
        dark: path
      };
    } else if (slot === "dark") {
      newEntry = {
        light: p.light || "",
        dark: path
      };
    } else {
      newEntry = {
        light: path,
        dark: p.dark || ""
      };
    }

    if (_entriesEqual(oldEntry, newEntry)) {
      return false;
    }

    currentWallpapers[screenName] = newEntry;
    saveTimer.restart();
    root.wallpaperChanged(screenName, _entryToEffectivePath(newEntry));

    if (randomWallpaperTimer.running) {
      randomWallpaperTimer.restart();
    }
    return true;
  }

  // -------------------------------------------------------------------
  function setRandomWallpaper(screen) {
    Logger.d("Wallpaper", "setRandomWallpaper");

    if (Settings.data.wallpaper.enableMultiMonitorDirectories) {
      if (screen === undefined) {
        // Pick a random wallpaper per screen
        for (var i = 0; i < Quickshell.screens.length; i++) {
          var screenName = Quickshell.screens[i].name;
          var wallpaperList = getWallpapersList(screenName);

          if (wallpaperList.length > 0) {
            var randomPath = _pickUnusedRandom(screenName, wallpaperList);
            changeWallpaper(randomPath, screenName);
          }
        }
      } else {
        // Pick a random wallpaper for the specified screen
        var wallpaperList = getWallpapersList(screen);
        if (wallpaperList.length > 0) {
          var randomPath = _pickUnusedRandom(screen, wallpaperList);
          changeWallpaper(randomPath, screen);
        }
      }
    } else {
      // Pick a random wallpaper common to all screens
      // We can use any screenName here, so we just pick the primary one.
      var wallpaperList = getWallpapersList(Screen.name);
      if (wallpaperList.length > 0) {
        var randomPath = _pickUnusedRandom("all", wallpaperList);
        changeWallpaper(randomPath, screen);
      }
    }
  }

  // -------------------------------------------------------------------
  // Pick a random wallpaper that hasn't been used yet in the current cycle.
  // Once all wallpapers have been shown, resets the pool (keeping only the
  // last-shown wallpaper to avoid an immediate repeat).
  function _pickUnusedRandom(key, wallpaperList) {
    var used = usedRandomWallpapers[key] || [];

    // Clean stale entries (files that were removed from the directory)
    var wallpaperSet = new Set(wallpaperList);
    used = used.filter(function (path) {
      return wallpaperSet.has(path);
    });

    // Filter to wallpapers that haven't been used yet
    var unused = wallpaperList.filter(function (path) {
      return used.indexOf(path) === -1;
    });

    // If all have been used, reset but keep the last one to avoid immediate repeat
    if (unused.length === 0) {
      var lastUsed = used.length > 0 ? used[used.length - 1] : "";
      used = lastUsed ? [lastUsed] : [];
      unused = wallpaperList.filter(function (path) {
        return used.indexOf(path) === -1;
      });
      // Edge case: only one wallpaper in the directory
      if (unused.length === 0) {
        unused = wallpaperList;
      }
      Logger.d("Wallpaper", "All wallpapers used for", key, "- resetting pool");
    }

    // Pick randomly from unused
    var randomIndex = Math.floor(Math.random() * unused.length);
    var picked = unused[randomIndex];

    // Record as used
    used.push(picked);
    usedRandomWallpapers[key] = used;

    // Persist
    saveTimer.restart();

    return picked;
  }

  // -------------------------------------------------------------------
  function setAlphabeticalWallpaper() {
    Logger.d("Wallpaper", "setAlphabeticalWallpaper");

    if (Settings.data.wallpaper.enableMultiMonitorDirectories) {
      // Pick next alphabetical wallpaper per screen
      for (var i = 0; i < Quickshell.screens.length; i++) {
        var screenName = Quickshell.screens[i].name;
        var wallpaperList = getWallpapersList(screenName);

        if (wallpaperList.length > 0) {
          // Get or initialize index for this screen
          if (alphabeticalIndices[screenName] === undefined) {
            // Find current wallpaper in list to set initial index
            var currentWallpaper = getWallpaper(screenName) || "";
            var foundIndex = wallpaperList.indexOf(currentWallpaper);
            alphabeticalIndices[screenName] = (foundIndex >= 0) ? foundIndex : 0;
          }

          // Get next index (wrap around)
          var currentIndex = alphabeticalIndices[screenName];
          var nextIndex = (currentIndex + 1) % wallpaperList.length;
          alphabeticalIndices[screenName] = nextIndex;

          var nextPath = wallpaperList[nextIndex];
          changeWallpaper(nextPath, screenName);
        }
      }
    } else {
      // Pick next alphabetical wallpaper common to all screens
      var wallpaperList = getWallpapersList(Screen.name);
      if (wallpaperList.length > 0) {
        // Use primary screen name as key for single directory mode
        var key = "all";
        if (alphabeticalIndices[key] === undefined) {
          // Find current wallpaper in list to set initial index
          var currentWallpaper = getWallpaper(Screen.name) || "";
          var foundIndex = wallpaperList.indexOf(currentWallpaper);
          alphabeticalIndices[key] = (foundIndex >= 0) ? foundIndex : 0;
        }

        // Get next index (wrap around)
        var currentIndex = alphabeticalIndices[key];
        var nextIndex = (currentIndex + 1) % wallpaperList.length;
        alphabeticalIndices[key] = nextIndex;

        var nextPath = wallpaperList[nextIndex];
        changeWallpaper(nextPath, undefined);
      }
    }
  }

  // -------------------------------------------------------------------
  function toggleRandomWallpaper() {
    Logger.d("Wallpaper", "toggleRandomWallpaper");
    if (Settings.data.wallpaper.automationEnabled) {
      restartRandomWallpaperTimer();
      setNextWallpaper();
    }
  }

  // -------------------------------------------------------------------
  function setNextWallpaper() {
    var mode = Settings.data.wallpaper.wallpaperChangeMode || "random";
    if (mode === "alphabetical") {
      setAlphabeticalWallpaper();
    } else {
      setRandomWallpaper();
    }
  }

  // -------------------------------------------------------------------
  function restartRandomWallpaperTimer() {
    if (Settings.data.wallpaper.automationEnabled) {
      randomWallpaperTimer.restart();
    }
  }

  // -------------------------------------------------------------------
  function getWallpapersList(screenName) {
    if (screenName !== undefined && wallpaperLists[screenName] !== undefined) {
      return wallpaperLists[screenName];
    }
    return [];
  }

  // -------------------------------------------------------------------
  // Browse mode helper functions
  // -------------------------------------------------------------------
  function getCurrentBrowsePath(screenName) {
    if (currentBrowsePaths[screenName] !== undefined) {
      var stored = currentBrowsePaths[screenName];
      var root = getMonitorDirectory(screenName);
      if (root && stored.startsWith(root)) {
        return stored;
      }
      // Stored path is outside the root directory, reset it
      delete currentBrowsePaths[screenName];
    }
    return getMonitorDirectory(screenName);
  }

  function setBrowsePath(screenName, path) {
    if (!screenName)
      return;
    currentBrowsePaths[screenName] = path;
    browsePathChanged(screenName, path);
  }

  function navigateUp(screenName) {
    if (!screenName)
      return;
    var currentPath = getCurrentBrowsePath(screenName);
    var rootPath = getMonitorDirectory(screenName);

    // Don't navigate if root is invalid or we're already at root
    if (!rootPath || currentPath === rootPath)
      return;

    // Get parent directory
    var parentPath = currentPath.replace(/\/[^\/]+\/?$/, "");
    if (parentPath === "")
      parentPath = rootPath;

    // Don't go above root
    if (!parentPath.startsWith(rootPath)) {
      parentPath = rootPath;
    }

    setBrowsePath(screenName, parentPath);
  }

  function navigateToRoot(screenName) {
    if (!screenName)
      return;
    var rootPath = getMonitorDirectory(screenName);
    setBrowsePath(screenName, rootPath);
  }

  // Scan directory with optional directory listing (for browse mode)
  // callback receives { files: [], directories: [] }
  function scanDirectoryWithDirs(screenName, directory, callback) {
    if (!directory || directory === "") {
      callback({
                 files: [],
                 directories: []
               });
      return;
    }

    var result = {
      files: [],
      directories: []
    };
    var pendingScans = 2;

    function checkComplete() {
      pendingScans--;
      if (pendingScans === 0) {
        // Files are already sorted by _scanDirectoryInternal according to sortOrder setting
        // Only sort directories alphabetically
        result.directories.sort();
        callback(result);
      }
    }

    // Scan for files
    _scanDirectoryInternal(screenName, directory, false, false, function (files) {
      result.files = files;
      checkComplete();
    });

    // Scan for directories
    _scanForDirectories(directory, function (dirs) {
      result.directories = dirs;
      checkComplete();
    });
  }

  function _scanForDirectories(directory, callback) {
    const process = scanProcessComponent.createObject(root, {
                                                        "argv": ["find", "-L", directory, "-maxdepth", "1", "-mindepth", "1", "-type", "d"]
                                                      });
    if (!process) {
      Logger.e("Wallpaper", "Failed to create directory scan process for", directory);
      callback([]);
      return;
    }

    process.exited.connect(function (exitCode) {
      // `find` exits non-zero on partial failures (unreadable subdirectory),
      // but whatever it did print is still valid — parse it either way.
      const dirs = [];
      const lines = process.stdout.text.split('\n');
      const showHidden = Settings.data.wallpaper.showHiddenFiles;
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim();
        if (line === '') {
          continue;
        }
        const name = line.split('/').pop();
        if (showHidden || !name.startsWith('.')) {
          dirs.push(line);
        }
      }
      if (exitCode !== 0 && dirs.length === 0) {
        Logger.w("Wallpaper", "Directory scan failed for", directory, "exit code:", exitCode);
      }
      callback(dirs);
      process.destroy();
    });

    process.running = true;
  }

  // -------------------------------------------------------------------
  function _scanScreenWallpapersList(screenName) {
    const mode = Settings.data.wallpaper.viewMode;
    if (mode === "recursive") {
      _scanDirectoryInternal(screenName, getMonitorDirectory(screenName), true, true, null);
    } else if (mode === "browse") {
      // Browse mode only lists files of the current browse path here; the
      // directory listing is requested separately by the panel.
      _scanDirectoryInternal(screenName, getCurrentBrowsePath(screenName), false, true, null);
    } else {
      _scanDirectoryInternal(screenName, getMonitorDirectory(screenName), false, true, null);
    }
  }

  // Populate a screen's list only when no list exists yet (a scanned empty
  // list is real), and never while that screen is already being scanned.
  // A newly hot-plugged monitor has no entry even though the directory is
  // shared, so it gets its own scan instead of borrowing another screen's list.
  function ensureWallpapersList(screenName) {
    if (!screenName || wallpaperLists[screenName] !== undefined) {
      return;
    }
    if (recursiveProcesses[screenName] !== undefined || pendingListEnsures[screenName]) {
      return;
    }
    if (!ImageCacheService.initialized) {
      pendingListEnsures[screenName] = true;
      Qt.callLater(function () {
        delete pendingListEnsures[screenName];
        root.ensureWallpapersList(screenName);
      });
      return;
    }
    _scanScreenWallpapersList(screenName);
  }

  function refreshWallpapersList() {
    // Wait for imageMagickAvailable to be correctly set for ImageCacheService.imageFilters
    if (!ImageCacheService.initialized) {
      Qt.callLater(refreshWallpapersList);
      return;
    }

    const mode = Settings.data.wallpaper.viewMode;
    Logger.d("Wallpaper", "refreshWallpapersList", "viewMode:", mode);

    // Drop scans for screens that vanished, so their counter slots are released
    // instead of pinning `scanning` to true forever.
    _cancelOrphanListScans();

    for (let i = 0; i < Quickshell.screens.length; i++) {
      _scanScreenWallpapersList(Quickshell.screens[i].name);
    }
  }

  // Process instances for the per-screen list scans (the ones counted by
  // scanningCount). One-shot scans (browse listings) are not tracked here.
  property var recursiveProcesses: ({})
  // Screens queued for an initial list scan while ImageCacheService warms up.
  property var pendingListEnsures: ({})

  // Recursive scans follow symlinks (-L), so a cyclic link would make `find`
  // spin forever. A depth cap bounds both the cycle and the parse cost.
  readonly property int recursiveScanMaxDepth: 6

  Component {
    id: scanProcessComponent

    Process {
      // Set at creation; kept as a plain property so the command is a binding
      // over data rather than generated QML source.
      property var argv: []
      // Marks a scan whose result must be discarded (superseded or cancelled).
      property bool cancelled: false

      command: argv
      stdout: StdioCollector {}
      stderr: StdioCollector {}
    }
  }

  function _beginListScan() {
    scanningCount++;
  }

  function _endListScan() {
    scanningCount = Math.max(0, scanningCount - 1);
  }

  // Cancel the tracked list scan of a screen, releasing its counter slot exactly once.
  function _cancelListScan(screenName) {
    const process = recursiveProcesses[screenName];
    if (!process) {
      return;
    }
    Logger.d("Wallpaper", "Cancelling existing scan for", screenName);
    delete recursiveProcesses[screenName];
    process.cancelled = true;
    process.running = false;
    process.destroy();
    _endListScan();
  }

  function _cancelOrphanListScans() {
    const live = {};
    for (let i = 0; i < Quickshell.screens.length; i++) {
      live[Quickshell.screens[i].name] = true;
    }
    Object.keys(recursiveProcesses).forEach(function (name) {
      if (!live[name]) {
        _cancelListScan(name);
      }
    });
  }

  function _buildFindArgs(directory, recursive) {
    const findArgs = ["find", "-L", directory, "-maxdepth", recursive ? String(recursiveScanMaxDepth) : "1", "-mindepth", "1", "-type", "f", "("];
    const filters = ImageCacheService.imageFilters;
    for (let i = 0; i < filters.length; i++) {
      if (i > 0) {
        findArgs.push("-o");
      }
      findArgs.push("-iname", filters[i]);
    }
    findArgs.push(")");
    // %T@ gives the mtime used by the date sort orders
    findArgs.push("-printf", "%T@|%p\\n");
    return findArgs;
  }

  // Parse `find -printf "%T@|%p\n"` output into { path, time, name } records,
  // dropping dotfiles unless the user asked to see them.
  function _parseScanOutput(text) {
    const showHidden = Settings.data.wallpaper.showHiddenFiles;
    const lines = (text || "").split('\n');
    const parsed = [];
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line === '') {
        continue;
      }
      const separator = line.indexOf('|');
      // Filenames may contain '|', so only the first one separates the fields.
      const path = separator === -1 ? line : line.slice(separator + 1);
      const time = separator === -1 ? 0 : (parseFloat(line.slice(0, separator)) || 0);
      const name = path.split('/').pop();
      if (showHidden || !name.startsWith('.')) {
        parsed.push({
                      "path": path,
                      "time": time,
                      "name": name
                    });
      }
    }
    return parsed;
  }

  function _sortParsedFiles(parsedFiles) {
    const sortOrder = Settings.data.wallpaper.sortOrder || "name";

    if (sortOrder === "random") {
      // Fisher-Yates shuffle
      for (let i = parsedFiles.length - 1; i > 0; i--) {
        const j = Math.floor(Math.random() * (i + 1));
        const temp = parsedFiles[i];
        parsedFiles[i] = parsedFiles[j];
        parsedFiles[j] = temp;
      }
      return parsedFiles;
    }

    parsedFiles.sort(function (a, b) {
      switch (sortOrder) {
      case "date_desc":
        return b.time - a.time;
      case "date_asc":
        return a.time - b.time;
      case "name_desc":
        return b.name.localeCompare(a.name);
      default:
        return a.name.localeCompare(b.name);
      }
    });
    return parsedFiles;
  }

  function _publishScanResult(screenName, files) {
    wallpaperLists[screenName] = files;

    // Keep the alphabetical cursor pointing at the current wallpaper
    if (alphabeticalIndices[screenName] !== undefined) {
      const foundIndex = files.indexOf(getWallpaper(screenName) || "");
      alphabeticalIndices[screenName] = (foundIndex >= 0) ? foundIndex : 0;
    }

    wallpaperListChanged(screenName, files.length);
  }

  // Internal scan function
  // recursive: whether to scan subdirectories
  // updateList: whether to update wallpaperLists and emit signal (tracked by scanningCount)
  // callback: optional callback with files array
  function _scanDirectoryInternal(screenName, directory, recursive, updateList, callback) {
    if (!directory || directory === "") {
      Logger.w("Wallpaper", "Empty directory for", screenName);
      if (updateList) {
        _cancelListScan(screenName);
        _publishScanResult(screenName, []);
      }
      if (callback) {
        callback([]);
      }
      return;
    }

    if (updateList) {
      _cancelListScan(screenName);
      _beginListScan();
    }

    Logger.i("Wallpaper", "Starting scan for", screenName, "in", directory, "recursive:", recursive);

    const process = scanProcessComponent.createObject(root, {
                                                        "argv": _buildFindArgs(directory, recursive)
                                                      });
    if (!process) {
      Logger.e("Wallpaper", "Failed to create scan process for", screenName);
      if (updateList) {
        _endListScan();
        _publishScanResult(screenName, []);
      }
      if (callback) {
        callback([]);
      }
      return;
    }

    if (updateList) {
      recursiveProcesses[screenName] = process;
    }

    process.exited.connect(function (exitCode) {
      if (process.cancelled) {
        return;
      }
      if (updateList) {
        if (recursiveProcesses[screenName] === process) {
          delete recursiveProcesses[screenName];
        }
        _endListScan();
      }

      // A non-zero exit still leaves valid lines on stdout when only part of
      // the tree was unreadable, so parse first and judge by the result.
      const files = _sortParsedFiles(_parseScanOutput(process.stdout.text)).map(f => f.path);
      if (exitCode !== 0 && files.length === 0) {
        Logger.w("Wallpaper", "Scan failed for", screenName, "exit code:", exitCode, "(directory might not exist)");
      } else {
        Logger.i("Wallpaper", "Scan completed for", screenName, "found", files.length, "files");
      }

      if (updateList) {
        _publishScanResult(screenName, files);
      }
      if (callback) {
        callback(files);
      }
      process.destroy();
    });

    process.running = true;
  }

  // -------------------------------------------------------------------
  function scanDirectoryRecursive(screenName, directory) {
    _scanDirectoryInternal(screenName, directory, true, true, null);
  }

  // -------------------------------------------------------------------
  // Favorites
  // -------------------------------------------------------------------
  // TODO (~few weeks): Remove per-favorite `darkMode` (the boolean on each
  // Settings.data.wallpaper.favorites[] entry). It duplicates `appearance` and is
  // unrelated to Settings.data.colorSchemes.darkMode (global shell light/dark).
  // Plan: one-time migration, then drop writes and the fallback in _favoriteAppearanceSlot.
  // -------------------------------------------------------------------
  readonly property int _favoriteNotFound: -1

  // -------------------------------------------------------------------
  function _favoriteAppearanceSlot(f) {
    if (f.appearance === "light" || f.appearance === "dark") {
      return f.appearance;
    }
    return f.darkMode ? "dark" : "light";
  }

  function _findFavoriteIndex(path, appearanceSlot) {
    var favorites = Settings.data.wallpaper.favorites;
    var searchPath = Settings.preprocessPath(path);
    var slot = _normalizeAppearanceSlot(appearanceSlot);
    for (var i = 0; i < favorites.length; i++) {
      if (Settings.preprocessPath(favorites[i].path) !== searchPath) {
        continue;
      }
      if (_favoriteAppearanceSlot(favorites[i]) === slot) {
        return i;
      }
    }
    return _favoriteNotFound;
  }

  function _findAnyFavoriteIndexForPath(path) {
    var favorites = Settings.data.wallpaper.favorites;
    var searchPath = Settings.preprocessPath(path);
    for (var i = 0; i < favorites.length; i++) {
      if (Settings.preprocessPath(favorites[i].path) === searchPath) {
        return i;
      }
    }
    return _favoriteNotFound;
  }

  function _dedupeWallpaperFavoritesByPath() {
    var favorites = Settings.data.wallpaper.favorites;
    if (!favorites || !favorites.length) {
      return;
    }
    var seen = {};
    var out = [];
    for (var i = 0; i < favorites.length; i++) {
      var key = Settings.preprocessPath(favorites[i].path);
      if (!key || seen[key]) {
        continue;
      }
      seen[key] = true;
      out.push(favorites[i]);
    }
    if (out.length !== favorites.length) {
      Settings.data.wallpaper.favorites = out;
      root.favoritesRevision++;
    }
  }

  // -------------------------------------------------------------------
  function _createFavoriteEntry(path, appearanceSlot) {
    var app = _normalizeAppearanceSlot(appearanceSlot);
    return {
      "path": path,
      "appearance": app,
      "colorScheme": Settings.data.colorSchemes.predefinedScheme,
      "darkMode": app === "dark" // TODO: remove per-favorite field (see Favorites section note)
                  ,
      "useWallpaperColors": Settings.data.colorSchemes.useWallpaperColors,
      "generationMethod": Settings.data.colorSchemes.generationMethod,
      "surfaceStyle": Settings.data.colorSchemes.surfaceStyle,
      "seedIndex": Settings.data.colorSchemes.seedIndex,
      "materialSpec": Settings.data.colorSchemes.materialSpec,
      "paletteColors": [HydraColor.mPrimary.toString(), HydraColor.mSecondary.toString(), HydraColor.mTertiary.toString(), HydraColor.mError.toString()]
    };
  }

  // -------------------------------------------------------------------
  // Favorites are per (path, light|dark): at most one entry per path, tagged with the tab you starred from.
  function isFavorite(path, appearanceSlot) {
    if (appearanceSlot === undefined || appearanceSlot === null || appearanceSlot === "") {
      return _findAnyFavoriteIndexForPath(path) !== _favoriteNotFound;
    }
    return _findFavoriteIndex(path, appearanceSlot) !== _favoriteNotFound;
  }

  // Single favorite entry per path; use _favoriteAppearanceSlot(entry) for light vs dark it was starred under.
  function favoriteEntryForPath(path) {
    var idx = _findAnyFavoriteIndexForPath(path);
    if (idx === _favoriteNotFound) {
      return null;
    }
    return Settings.data.wallpaper.favorites[idx];
  }

  function getFavoriteForDisplay(path) {
    return favoriteEntryForPath(path);
  }

  // -------------------------------------------------------------------
  function toggleFavorite(path, appearanceSlot, screenName) {
    var slot;
    if (appearanceSlot !== undefined && appearanceSlot !== null && appearanceSlot !== "") {
      slot = _normalizeAppearanceSlot(appearanceSlot);
    } else {
      slot = _normalizeAppearanceSlot(root.wallpaperSelectionAppearance);
    }
    var favorites = Settings.data.wallpaper.favorites.slice();
    var anyIdx = _findAnyFavoriteIndexForPath(path);
    var applyWallpaperForSlot = false;

    if (anyIdx !== _favoriteNotFound) {
      var existingSlot = _favoriteAppearanceSlot(favorites[anyIdx]);
      if (existingSlot === slot) {
        favorites.splice(anyIdx, 1);
        Logger.d("Wallpaper", "Removed favorite:", path, slot);
        if (favoriteSchemeDebounceTimer.pendingPath === path && favoriteSchemeDebounceTimer.pendingSlot === slot) {
          favoriteSchemeDebounceTimer.stop();
          favoriteSchemeDebounceTimer.pendingPath = "";
          favoriteSchemeDebounceTimer.pendingSlot = "";
        }
        if (root.pendingFavoriteSchemeRefresh && root.pendingFavoriteSchemeRefresh.path === path && root.pendingFavoriteSchemeRefresh.slot === slot) {
          root.pendingFavoriteSchemeRefresh = null;
        }
      } else if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
        favorites[anyIdx] = _createFavoriteEntry(path, slot);
        Logger.d("Wallpaper", "Moved favorite to other appearance:", path, slot);
        root.scheduleFavoriteSchemeSnapshot(path, slot);
        applyWallpaperForSlot = true;
        if (root.pendingFavoriteSchemeRefresh && root.pendingFavoriteSchemeRefresh.path === path) {
          root.pendingFavoriteSchemeRefresh = {
            "path": path,
            "slot": slot
          };
        }
      } else {
        // Separate light/dark wallpapers: star is remove-only (no sun/moon hint for "move" vs unfavorite).
        favorites.splice(anyIdx, 1);
        Logger.d("Wallpaper", "Removed favorite (star on other appearance tab, separate wallpapers):", path);
        if (favoriteSchemeDebounceTimer.pendingPath === path) {
          favoriteSchemeDebounceTimer.stop();
          favoriteSchemeDebounceTimer.pendingPath = "";
          favoriteSchemeDebounceTimer.pendingSlot = "";
        }
        if (root.pendingFavoriteSchemeRefresh && root.pendingFavoriteSchemeRefresh.path === path) {
          root.pendingFavoriteSchemeRefresh = null;
        }
      }
    } else {
      favorites.push(_createFavoriteEntry(path, slot));
      Logger.d("Wallpaper", "Added favorite:", path, slot);
      root.scheduleFavoriteSchemeSnapshot(path, slot);
      applyWallpaperForSlot = true;
    }

    Settings.data.wallpaper.favorites = favorites;
    root.favoritesRevision++;

    if (applyWallpaperForSlot) {
      var scr;
      if (Settings.data.wallpaper.setWallpaperOnAllMonitors) {
        scr = undefined;
      } else if (screenName !== undefined && screenName !== null && screenName !== "") {
        scr = screenName;
      } else if (Quickshell.screens.length > 0) {
        scr = Quickshell.screens[0].name;
      } else {
        scr = undefined;
      }
      root.changeWallpaperWithFavorite(path, scr, slot);
    }

    favoritesChanged(path);
  }

  // Apply saved scheme from a favorite. Optional appearanceSlotOverride sets light vs dark target (UI tab or system mode).
  function _applyFavoriteThemeFromEntry(favorite, appearanceSlotOverride) {
    if (!favorite) {
      return;
    }

    var favApp;
    if (appearanceSlotOverride !== undefined && appearanceSlotOverride !== null && appearanceSlotOverride !== "") {
      favApp = _normalizeAppearanceSlot(appearanceSlotOverride);
    } else {
      favApp = _favoriteAppearanceSlot(favorite);
    }
    var targetDark = favApp === "dark";
    const previousBatch = AppThemeService.recipeUpdateInProgress;

    AppThemeService.recipeUpdateInProgress = true;
    try {
      Settings.data.colorSchemes.useWallpaperColors = favorite.useWallpaperColors;
      Settings.data.colorSchemes.predefinedScheme = favorite.colorScheme;
      Settings.data.colorSchemes.generationMethod = favorite.generationMethod || Settings.data.colorSchemes.generationMethod;
      Settings.data.colorSchemes.surfaceStyle = favorite.surfaceStyle === "classic" || favorite.surfaceStyle === "tinted" ? favorite.surfaceStyle : Settings.data.colorSchemes.surfaceStyle;
      Settings.data.colorSchemes.seedIndex = Number.isInteger(favorite.seedIndex) && favorite.seedIndex >= 0 ? favorite.seedIndex : 0;
      // Favorites authored before dual-spec used the historical Hydra 2021 engine.
      Settings.data.colorSchemes.materialSpec = favorite.materialSpec === "2025" ? "2025" : "2021";
      Settings.data.colorSchemes.darkMode = targetDark;
    } finally {
      AppThemeService.recipeUpdateInProgress = previousBatch;
    }
    AppThemeService.generate();
  }

  // When light/dark changes (or on startup), re-load scheme from the favorite for the wallpaper now shown for that slot.
  function reapplyFavoriteThemeForActiveWallpaper() {
    var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
    if (effectiveMonitor === "" || effectiveMonitor === undefined) {
      effectiveMonitor = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }
    var wp = getWallpaper(effectiveMonitor);
    if (!wp || isSolidColorPath(wp)) {
      return;
    }
    var slot = Settings.data.colorSchemes.darkMode ? "dark" : "light";
    var favorite = favoriteEntryForPath(wp);
    if (!favorite) {
      return;
    }
    _applyFavoriteThemeFromEntry(favorite, slot);
  }

  // -------------------------------------------------------------------
  function changeWallpaperWithFavorite(path, screenName, appearanceSlot) {
    const monitor = Settings.data.colorSchemes.monitorForColors || Screen.name;
    if (!favoriteEntryForPath(path) || (screenName !== undefined && screenName !== monitor)) {
      changeWallpaper(path, screenName, appearanceSlot);
      return;
    }
    // Apply the favorite recipe only after validation and renderer
    // confirmation succeed; _emitWallpaperConfirmed consumes this request.
    root._nextFavoriteThemeRequest = {
      "path": path,
      "screenName": screenName,
      "appearanceSlot": appearanceSlot
    };
    try {
      changeWallpaper(path, screenName, appearanceSlot);
    } finally {
      root._nextFavoriteThemeRequest = null;
    }
  }

  function applyFavoriteTheme(path, screenName, appearanceSlot) {
    // Only apply theme if the wallpaper is on the monitor driving colors
    var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
    if (effectiveMonitor === "" || effectiveMonitor === undefined) {
      effectiveMonitor = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }
    if (screenName !== undefined && screenName !== effectiveMonitor) {
      return;
    }

    var slot;
    if (appearanceSlot !== undefined && appearanceSlot !== null && appearanceSlot !== "") {
      slot = _normalizeAppearanceSlot(appearanceSlot);
    } else {
      slot = _normalizeAppearanceSlot(root.wallpaperSelectionAppearance);
    }
    var favorite = favoriteEntryForPath(path);
    if (!favorite) {
      return;
    }

    var schemeSlot = slot;
    if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
      schemeSlot = _favoriteAppearanceSlot(favorite);
    }
    _applyFavoriteThemeFromEntry(favorite, schemeSlot);
  }

  // -------------------------------------------------------------------
  function updateFavoriteColorScheme(path, appearanceSlot) {
    var slot = _normalizeAppearanceSlot(appearanceSlot);
    var existingIndex = _findFavoriteIndex(path, slot);
    if (existingIndex === _favoriteNotFound) {
      return;
    }

    var favorites = Settings.data.wallpaper.favorites.slice();
    favorites[existingIndex] = _createFavoriteEntry(favorites[existingIndex].path, slot);
    Settings.data.wallpaper.favorites = favorites;
    Logger.d("Wallpaper", "Updated color scheme for favorite:", path, slot);
    favoriteDataUpdated(path);
  }

  signal favoritesChanged(string path)
  signal favoriteDataUpdated(string path)

  // Auto-update favorite palette colors when theme colors finish transitioning
  Connections {
    target: HydraColor
    function onIsTransitioningChanged() {
      if (!HydraColor.isTransitioning) {
        _updateCurrentWallpaperFavorites();
      }
    }
  }

  function _updateCurrentWallpaperFavorites() {
    var effectiveMonitor = Settings.data.colorSchemes.monitorForColors;
    if (effectiveMonitor === "" || effectiveMonitor === undefined) {
      effectiveMonitor = Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "";
    }
    var wp = getWallpaper(effectiveMonitor);
    if (!wp) {
      return;
    }
    var favIdx = _findAnyFavoriteIndexForPath(wp);
    if (favIdx === _favoriteNotFound) {
      return;
    }
    var app = _favoriteAppearanceSlot(Settings.data.wallpaper.favorites[favIdx]);
    updateFavoriteColorScheme(wp, app);
  }

  // -------------------------------------------------------------------
  // -------------------------------------------------------------------
  // -------------------------------------------------------------------
  Timer {
    id: randomWallpaperTimer
    interval: Settings.data.wallpaper.randomIntervalSec * 1000
    running: Settings.data.wallpaper.automationEnabled && !PowerProfileService.hydraPerformanceMode
    repeat: true
    onTriggered: setNextWallpaper()
    triggeredOnStart: false
  }

  // -------------------------------------------------------------------
  // Cache file persistence
  // -------------------------------------------------------------------
  FileView {
    id: wallpaperCacheView
    printErrors: false
    watchChanges: false

    adapter: JsonAdapter {
      id: wallpaperCacheAdapter
      property var wallpapers: ({})
      property string defaultWallpaper: root.hydraDefaultWallpaper
      property var usedRandomWallpapers: ({})
    }

    onLoaded: {
      // Load wallpapers from cache file
      root.currentWallpapers = wallpaperCacheAdapter.wallpapers || {};
      root.usedRandomWallpapers = wallpaperCacheAdapter.usedRandomWallpapers || {};

      root._ensureObjectWallpaperEntries();
      root._confirmedEntries = {};
      Object.keys(root.currentWallpapers).forEach(function (name) {
        if (root.currentWallpapers[name])
          root._confirmedEntries[name] = root._cloneWallpaperEntry(root.currentWallpapers[name]);
      });

      if (Settings.data.wallpaper.linkLightAndDarkWallpapers) {
        root.wallpaperSelectionAppearance = Settings.data.colorSchemes.darkMode ? "dark" : "light";
        root._syncWallpaperSlotsWhenLinking();
      }

      // Load default wallpaper from cache if it exists, otherwise use Hydra default
      if (wallpaperCacheAdapter.defaultWallpaper && wallpaperCacheAdapter.defaultWallpaper !== "") {
        root.defaultWallpaper = wallpaperCacheAdapter.defaultWallpaper;
        Logger.d("Wallpaper", "Loaded default wallpaper from cache:", wallpaperCacheAdapter.defaultWallpaper);
      } else {
        root.defaultWallpaper = root.hydraDefaultWallpaper;
        Logger.d("Wallpaper", "Using Hydra default wallpaper");
      }

      Logger.d("Wallpaper", "Loaded wallpapers from cache file:", Object.keys(root.currentWallpapers).length, "screens");
      root.isInitialized = true;
      root._scheduleThemeSyncFromCachedWallpaper();
      Qt.callLater(root._queueDeckSync);
    }

    onLoadFailed: error => {
      // File doesn't exist yet or failed to load - initialize with empty state
      root.currentWallpapers = {};
      root._confirmedEntries = {};
      Logger.d("Wallpaper", "Cache file doesn't exist or failed to load, starting with empty wallpapers");
      root.isInitialized = true;
      root._scheduleThemeSyncFromCachedWallpaper();
      Qt.callLater(root._queueDeckSync);
    }
  }

  Timer {
    id: saveTimer
    interval: 500
    repeat: false
    onTriggered: {
      wallpaperCacheAdapter.wallpapers = root.currentWallpapers;
      wallpaperCacheAdapter.defaultWallpaper = root.defaultWallpaper;
      wallpaperCacheAdapter.usedRandomWallpapers = root.usedRandomWallpapers;
      wallpaperCacheView.writeAdapter();
      Logger.d("Wallpaper", "Saved wallpapers to cache file");
    }
  }
}
