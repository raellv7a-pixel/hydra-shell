import QtQuick
import qs.Commons
import qs.Services.Theming

// Reversible shell-wide color preview for a wallpaper candidate. Follows the
// panel's live desktop preview path, computes a read-only palette with the
// active settings generation recipe, and restores HydraColor on every exit path.
// It never writes settings, colors.json or templates.
Item {
  id: root

  visible: false
  width: 0
  height: 0

  property string previewPath: ""
  property bool ready: false
  property bool owned: false
  property var ownedSnapshot: null
  property var pendingProcess: null
  property int revision: 0

  // Per-panel-instance LRU of full computed palettes. Cleared with the panel
  // content on close; never persisted.
  readonly property int paletteCacheLimit: 12
  property var paletteCache: []

  // One binding for both activation and identity: the first change from an
  // empty path must not observe the previous value of a separate active flag.
  readonly property string candidate: Settings.data.colorSchemes.useWallpaperColors && previewPath.startsWith("/") ? previewPath : ""

  Component.onCompleted: {
    ready = true;
    refresh();
  }
  Component.onDestruction: stopPreview()

  onCandidateChanged: {
    if (ready) {
      refresh();
    }
  }

  Timer {
    id: debounceTimer
    interval: 60
    repeat: false
    onTriggered: root.requestPreview()
  }

  Connections {
    target: Settings.data.colorSchemes

    function onDarkModeChanged() {
      root.refresh();
    }
    function onSchedulingModeChanged() {
      root.refresh();
    }
    function onGenerationMethodChanged() {
      root.refresh();
    }
    function onSurfaceStyleChanged() {
      root.refresh();
    }
    function onSeedIndexChanged() {
      root.refresh();
    }
    function onMaterialSpecChanged() {
      root.refresh();
    }
  }

  function ownsCurrentPreview() {
    return owned && HydraColor.isPreviewing && ownedSnapshot !== null && HydraColor._snapshotColors === ownedSnapshot;
  }

  function releaseStaleOwnership() {
    if (owned && !ownsCurrentPreview()) {
      owned = false;
      ownedSnapshot = null;
    }
  }

  function clearOwnedPreview() {
    if (!owned) {
      return;
    }
    const snapshot = ownedSnapshot;
    const stillOurs = HydraColor.isPreviewing && snapshot !== null && HydraColor._snapshotColors === snapshot;
    owned = false;
    ownedSnapshot = null;
    if (stillOurs) {
      HydraColor.clearPreview();
    }
  }

  function cancelPending() {
    revision++;
    debounceTimer.stop();
    if (pendingProcess) {
      const proc = pendingProcess;
      pendingProcess = null;
      proc.callback = null;
      if (proc.running) {
        proc.running = false;
      }
    }
  }

  function stopPreview() {
    cancelPending();
    clearOwnedPreview();
  }

  function refresh() {
    cancelPending();
    if (!candidate) {
      clearOwnedPreview();
      return;
    }
    debounceTimer.restart();
  }

  function paletteCacheKey(imagePath, recipe) {
    return JSON.stringify([imagePath, recipe.generationMethod, recipe.seedIndex, recipe.materialSpec, recipe.surfaceStyle, recipe.previewMode || null]);
  }

  function paletteCacheGet(key) {
    const cache = paletteCache;
    for (let i = 0; i < cache.length; i++) {
      if (cache[i].key === key) {
        const entry = cache.splice(i, 1)[0];
        cache.push(entry);
        return entry.result;
      }
    }
    return null;
  }

  function paletteCachePut(key, result) {
    const cache = paletteCache;
    for (let i = 0; i < cache.length; i++) {
      if (cache[i].key === key) {
        cache.splice(i, 1);
        break;
      }
    }
    cache.push({
      "key": key,
      "result": result
    });
    while (cache.length > paletteCacheLimit) {
      cache.shift();
    }
  }

  function applyPaletteResult(result) {
    if (!result || (!result.dark && !result.light)) {
      clearOwnedPreview();
      return false;
    }
    releaseStaleOwnership();
    if (HydraColor.isPreviewing && !ownsCurrentPreview()) {
      // Another theme editor owns the live preview; leave it untouched.
      return true;
    }
    const smartMode = Settings.data.colorSchemes.schedulingMode === "wallpaper" && !!result.recommendedMode;
    const dark = smartMode ? result.recommendedMode === "dark" : !!Settings.data.colorSchemes.darkMode;
    const raw = dark ? (result.dark || result.light) : (result.light || result.dark);
    const mapped = TemplateProcessor.mapToColorKeys(raw);
    if (!mapped) {
      clearOwnedPreview();
      return false;
    }
    const wasOwned = ownsCurrentPreview();
    HydraColor.previewDarkMode = dark;
    HydraColor.previewPalette(mapped);
    if (!wasOwned) {
      owned = true;
      ownedSnapshot = HydraColor._snapshotColors;
    }
    return true;
  }

  function requestPreview() {
    if (!candidate) {
      stopPreview();
      return;
    }
    releaseStaleOwnership();
    if (HydraColor.isPreviewing && !ownsCurrentPreview()) {
      // Another theme editor owns the live preview; leave it untouched.
      return;
    }

    const rev = revision;
    const requestedPath = candidate;
    AppThemeService.resolveThemeImage(requestedPath, function (imagePath) {
      if (rev !== revision || requestedPath !== candidate) {
        return;
      }
      const recipe = TemplateProcessor.getRecipe();
      recipe.previewMode = Settings.data.colorSchemes.schedulingMode === "wallpaper" ? null : (Settings.data.colorSchemes.darkMode ? "dark" : "light");
      const cacheKey = paletteCacheKey(imagePath, recipe);
      const cached = paletteCacheGet(cacheKey);
      if (cached) {
        applyPaletteResult(cached);
        return;
      }
      pendingProcess = TemplateProcessor.previewWallpaperPalette(imagePath, recipe, function (result) {
        if (rev !== revision || requestedPath !== candidate) {
          return;
        }
        pendingProcess = null;
        if (!applyPaletteResult(result)) {
          return;
        }
        paletteCachePut(cacheKey, {
          "dark": result.dark || null,
          "light": result.light || null,
          "recommendedMode": result.recommendedMode || null
        });
      });
    });
  }
}
