import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "./Components"
import "./Views"
import qs.Commons
import qs.Modules.MainScreen
import qs.Modules.Panels.Settings
import qs.Services.Power
import qs.Services.Theming
import qs.Services.UI
import qs.Widgets

// X-Wallpaper selector: composition of a top slanted slice carousel, the left
// library rail and right inspector over the live desktop. The candidate is
// previewed on the real desktop (see Background.qml), so the center stays
// transparent. Existing per-source views (local browse, Wallhaven, MoeWalls,
// MotionBGS, grading, palette) are re-hosted as pages so their capabilities
// remain intact.
SmartPanel {
  id: root

  preferredWidth: Math.round((root.screen?.width || 1280) * 0.99)
  preferredHeight: Math.round((root.screen?.height || 720) * 0.99)
  preferredWidthRatio: 0.99
  preferredHeightRatio: 0.99
  panelBackgroundColor: "transparent"
  panelBorderColor: "transparent"

  // The selector is always centered as a near-fullscreen floating surface.
  panelAnchorHorizontalCenter: true
  panelAnchorVerticalCenter: true
  panelAnchorLeft: false
  panelAnchorRight: false
  panelAnchorBottom: false
  panelAnchorTop: false

  property var contentItem: null

  // -------------------------------------------------------------------
  // Keyboard routing delegated from MainScreen's centralized shortcuts
  // -------------------------------------------------------------------
  function onDownPressed() {
    if (contentItem) {
      contentItem.handleDirection("down");
    }
  }

  function onUpPressed() {
    if (contentItem) {
      contentItem.handleDirection("up");
    }
  }

  function onLeftPressed() {
    if (contentItem) {
      contentItem.handleDirection("left");
    }
  }

  function onRightPressed() {
    if (contentItem) {
      contentItem.handleDirection("right");
    }
  }

  function onReturnPressed() {
    if (!contentItem) {
      return;
    }
    if (contentItem.searchHasFocus()) {
      contentItem.submitSearch();
      return;
    }
    contentItem.activateCurrentSelection();
  }

  function onEnterPressed() {
    onReturnPressed();
  }

  function onEscapePressed() {
    if (!contentItem) {
      if (closeWithEscape) {
        close();
      }
      return;
    }
    if (contentItem.exploreOpen) {
      contentItem.closeExplore();
      return;
    }
    if (contentItem.presentationMode) {
      contentItem.presentationMode = false;
      return;
    }
    if (contentItem.section === "library" && contentItem.galleryExpanded) {
      contentItem.galleryExpanded = false;
      return;
    }
    if (closeWithEscape) {
      close();
    }
  }

  panelContent: Rectangle {
    id: panelContent

    // ---- navigation / page state ------------------------------------
    property string section: "library"
    property bool exploreOpen: false
    property string exploreInitialSourceId: ""
    property bool presentationMode: false
    property int currentScreenIndex: 0
    property string query: ""
    property int contentFilterIndex: 0
    property var colorFilter: null
    property bool onlyFavorites: false
    property string galleryMode: "slices"
    property bool galleryExpanded: false
    property bool previewPlaying: true
    property var paletteOverride: null
    property bool localApplying: false
    // Selection is identified by candidate path, never by list position.
    // Expanded galleries emit index 0 when their model resets while hidden
    // or while items reorder; hold those synthetic index signals for one
    // event-loop turn so only user navigation moves the preview.
    property bool selectionSyncHeld: false
    property int selectionSyncSeq: 0
    property bool restoringAppliedSelection: false

    // ---- selection / preview ----------------------------------------
    property var previewCandidate: null
    property var pendingApply: null
    property string appliedWallpaperPath: ""
    property int libraryIndex: -1
    property int favoriteIndex: -1
    property int localRevision: 0
    property var localPaths: []

    // ---- colour indexing (for the "Por cor" filter) -----------------
    property var colorCache: ({})
    property int colorRevision: 0
    property bool colorIndexing: false
    property var colorQueue: []
    property string colorCurrentPath: ""
    property var colorCommand: []

    readonly property real ui: Style.uiScaleRatio
    readonly property var currentScreen: Quickshell.screens[currentScreenIndex] ?? null
    readonly property string currentScreenName: currentScreen?.name ?? ""
    readonly property var applyTargetScreenName: Settings.data.wallpaper.setWallpaperOnAllMonitors ? undefined : currentScreenName
    readonly property string sourceKey: Settings.data.wallpaper.wallpaperSource || "local"

    readonly property real railWidth: Math.round(76 * ui)
    readonly property real inspectorWidth: Math.max(Math.round(280 * ui), Math.min(Math.round(330 * ui), width * 0.215))
    readonly property real carouselHeight: Math.max(Math.round(96 * ui), Math.round(height * 0.215))

    // The candidate is painted on the real desktop while the library is the
    // visible page. Everything that dismisses it (escape, cancel, outside
    // click, page or monitor change, an apply in flight, panel close) drops
    // this to "" and the preview overlay unloads.
    readonly property bool livePreviewActive: root.presented && pendingApply === null && !exploreOpen && section === "library" && !galleryExpanded
    // Let the committed renderer keep playing instead of starting a second copy.
    readonly property string livePreviewPath: livePreviewActive && effectivePreviewWallpaperPath !== appliedWallpaperPath ? effectivePreviewWallpaperPath : ""

    // Shell-wide read-only palette preview for the candidate shown by
    // livePreviewPath. It owns HydraColor's preview only when it established it
    // and restores the applied palette when the path goes away or the panel
    // closes/destroys.
    WallpaperColorPreview {
      id: colorPreview

      previewPath: panelContent.livePreviewPath
    }

    function clearColorPreview() {
      colorPreview.stopPreview();
    }

    // Scrim over the real desktop; the library keeps it faint so the preview
    // reads as the desktop itself. Pages built on their own surfaces keep the
    // previous cover.
    readonly property real backdropDim: presentationMode ? 0 : (section === "library" ? 0.08 : 0.26)

    readonly property bool activeIsVideo: {
      const p = effectivePreviewWallpaperPath.toLowerCase();
      return p.endsWith(".webm") || p.endsWith(".mp4") || p.endsWith(".mkv") || p.endsWith(".mov");
    }

    readonly property var libraryItems: {
      const localRev = localRevision;
      const colorRev = colorRevision;
      const favRev = WallpaperService.favoritesRevision;
      const appearance = WallpaperService.wallpaperSelectionAppearance;
      const applied = appliedWallpaperPath;
      const q = query.trim().toLowerCase();
      const filter = contentFilterIndex;
      const favoritesOnly = onlyFavorites;
      const wantedColor = colorFilter;
      const list = [];
      for (let i = 0; i < localPaths.length; i++) {
        const path = localPaths[i];
        if (!path) {
          continue;
        }
        const lower = String(path).toLowerCase();
        const isVideo = panelContent.isVideoPath(path);
        const name = String(path).split("/").pop();
        if (q !== "" && name.toLowerCase().indexOf(q) === -1) {
          continue;
        }
        if (filter === 1 && isVideo) {
          continue;
        }
        if (filter === 2 && !isVideo) {
          continue;
        }
        const favorite = WallpaperService.isFavorite(path, appearance);
        if (favoritesOnly && !favorite) {
          continue;
        }
        if (wantedColor !== null && wantedColor !== undefined) {
          const state = panelContent.itemColorState(path);
          if (state === "failed") {
            continue;
          }
          if (state !== undefined && state !== "pending" && !panelContent.colorMatches(state, wantedColor)) {
            continue;
          }
        }
        list.push({
                    "path": path,
                    "name": name,
                    "isVideo": isVideo,
                    "isFavorite": favorite,
                    "isApplied": path === applied,
                    "source": "local"
                  });
      }
      return list;
    }

    readonly property var favoriteItems: {
      const favRev = WallpaperService.favoritesRevision;
      const colorRev = colorRevision;
      const q = query.trim().toLowerCase();
      const filter = contentFilterIndex;
      const applied = appliedWallpaperPath;
      const entries = Array.from(Settings.data.wallpaper.favorites || []);
      const out = [];
      for (let i = 0; i < entries.length; i++) {
        const entry = entries[i];
        const path = typeof entry === "string" ? entry : String(entry?.path || "");
        if (!path) {
          continue;
        }
        const lower = path.toLowerCase();
        const isVideo = panelContent.isVideoPath(path);
        const name = path.split("/").pop();
        if (q !== "" && name.toLowerCase().indexOf(q) === -1) {
          continue;
        }
        if (filter === 1 && isVideo) {
          continue;
        }
        if (filter === 2 && !isVideo) {
          continue;
        }
        if (colorFilter !== null && colorFilter !== undefined) {
          const state = panelContent.favoriteColorState(entry, path);
          if (!state || !panelContent.colorMatches(state, colorFilter)) {
            continue;
          }
        }
        out.push({
                   "path": path,
                   "name": name,
                   "isVideo": isVideo,
                   "isFavorite": true,
                   "isApplied": path === applied,
                   "source": "favorite"
                 });
      }
      return out;
    }

    readonly property string effectivePreviewWallpaperPath: {
      if (hasSelectableCandidate && previewCandidate && previewCandidate.path && previewCandidate.path !== "") {
        return previewCandidate.path;
      }
      if (appliedWallpaperPath !== "") {
        return appliedWallpaperPath;
      }
      return WallpaperService.getWallpaper(currentScreenName) || "";
    }

    // The open selector owns the transient desktop preview; the bindings
    // restore the service to "no preview" when this panel is destroyed.
    Binding {
      target: WallpaperService
      property: "previewScreenName"
      value: panelContent.currentScreenName
      restoreMode: Binding.RestoreBinding | Binding.RestoreValue
    }

    Binding {
      target: WallpaperService
      property: "previewPath"
      value: panelContent.livePreviewPath
      restoreMode: Binding.RestoreBinding | Binding.RestoreValue
    }
    readonly property string candidateTitle: {
      if (previewCandidate && previewCandidate.title) {
        return previewCandidate.title;
      }
      const p = effectivePreviewWallpaperPath;
      if (p === "") {
        return "";
      }
      if (p.indexOf("solid://") === 0) {
        return I18n.tr("wallpaper.selector.solid-wallpaper");
      }
      return p.split("/").pop();
    }

    readonly property string candidateMeta: {
      const c = previewCandidate;
      if (!c) {
        return "";
      }
      const parts = [];
      if (c.meta && c.meta.resolution) {
        parts.push(String(c.meta.resolution));
      }
      if (c.source === "wallhaven") {
        parts.push("Wallhaven");
      } else if (c.source === "video") {
        parts.push(I18n.tr("wallpaper.selector.source-animated"));
      } else if (c.path && c.path.indexOf("/") === 0) {
        parts.push(isVideoPath(c.path) ? I18n.tr("wallpaper.selector.source-animated") : I18n.tr("wallpaper.selector.source-local"));
      }
      return parts.join(" · ");
    }

    readonly property bool candidateHasUrl: !!(previewCandidate?.meta?.url && String(previewCandidate.meta.url) !== "")

    readonly property string favoritePath: {
      if (!hasSelectableCandidate) {
        return "";
      }
      const c = previewCandidate;
      if (c && c.path && c.path.indexOf("/") === 0) {
        return c.path;
      }
      const p = effectivePreviewWallpaperPath;
      return p.indexOf("/") === 0 ? p : "";
    }

    readonly property bool currentIsFavorite: {
      const rev = WallpaperService.favoritesRevision;
      return favoritePath !== "" && WallpaperService.isFavorite(favoritePath, WallpaperService.wallpaperSelectionAppearance);
    }

    readonly property bool canFavorite: hasSelectableCandidate && favoritePath !== "" && !activeIsVideo
    readonly property bool applying: pendingApply !== null || (previewCandidate ? workshopPage.isApplying(previewCandidate) : false)
    readonly property bool applyEnabled: hasSelectableCandidate && previewCandidate !== null && previewCandidate !== undefined && String(previewCandidate.path || "") !== "" && !applying
    readonly property string activeSection: exploreOpen ? "explore" : section
    readonly property int matchingCount: section === "favorites" ? favoriteItems.length : libraryItems.length
    readonly property bool hasSelectableCandidate: {
      if (section === "library") {
        return libraryItems.length > 0;
      }
      if (section === "favorites") {
        return favoriteItems.length > 0;
      }
      return true;
    }

    readonly property string emptyTitle: {
      if (section === "favorites") {
        return query.trim() !== "" ? I18n.tr("wallpaper.no-match") : I18n.tr("wallpaper.selector.empty-favorites-title");
      }
      if (query.trim() !== "") {
        return I18n.tr("wallpaper.no-match");
      }
      return I18n.tr("wallpaper.selector.empty-library-title");
    }

    readonly property string emptyBody: {
      if (section === "favorites") {
        return query.trim() !== "" ? I18n.tr("wallpaper.try-different-search") : I18n.tr("wallpaper.selector.empty-favorites-body");
      }
      if (query.trim() !== "") {
        return I18n.tr("wallpaper.try-different-search");
      }
      return I18n.tr("wallpaper.selector.empty-library-body");
    }

    // ---- helpers -----------------------------------------------------
    function isVideoPath(path) {
      const lower = String(path || "").toLowerCase();
      return lower.endsWith(".webm") || lower.endsWith(".mp4") || lower.endsWith(".mkv") || lower.endsWith(".mov");
    }

    function ownScreenIndex() {
      if (root.screen !== null && root.screen !== undefined) {
        for (let i = 0; i < Quickshell.screens.length; i++) {
          if (Quickshell.screens[i].name === root.screen.name) {
            return i;
          }
        }
      }
      return 0;
    }

    function holdSelectionSync() {
      selectionSyncHeld = true;
      const seq = ++selectionSyncSeq;
      Qt.callLater(() => {
                     if (selectionSyncSeq === seq) {
                       selectionSyncHeld = false;
                     }
                   });
    }

    function indexByPath(items, path) {
      if (!items || !path) {
        return -1;
      }
      for (let i = 0; i < items.length; i++) {
        if (items[i] && items[i].path === path) {
          return i;
        }
      }
      return -1;
    }

    function refreshLocal() {
      holdSelectionSync();
      const name = currentScreenName;
      if (name !== "") {
        WallpaperService.ensureWallpapersList(name);
      }
      const list = name !== "" ? (WallpaperService.getWallpapersList(name) || []) : [];
      localPaths = Array.from(list);
      localRevision++;
      kickColorIndex();
    }

    function makeCandidate(item, sourceName) {
      if (!item || !item.path) {
        return null;
      }
      return {
        "source": sourceName || "local",
        "path": item.path,
        "title": item.name || String(item.path).split("/").pop(),
        "data": item.path,
        "meta": {}
      };
    }

    function setCandidateFromItem(item, sourceName) {
      previewCandidate = makeCandidate(item, sourceName);
    }

    function selectLibraryIndex(index) {
      if (index < 0 || index >= libraryItems.length) {
        return;
      }
      libraryIndex = index;
      setCandidateFromItem(libraryItems[index], "local");
    }

    function selectFavoriteIndex(index) {
      if (index < 0 || index >= favoriteItems.length) {
        return;
      }
      favoriteIndex = index;
      setCandidateFromItem(favoriteItems[index], "favorite");
    }

    function stepLibrary(delta) {
      if (libraryItems.length === 0) {
        return;
      }
      const next = Math.max(0, Math.min(libraryItems.length - 1, (libraryIndex < 0 ? 0 : libraryIndex) + delta));
      selectLibraryIndex(next);
      if (galleryExpanded) {
        libraryGallery.focusCurrent();
      }
    }

    function stepFavorites(delta) {
      if (favoriteItems.length === 0) {
        return;
      }
      const next = Math.max(0, Math.min(favoriteItems.length - 1, (favoriteIndex < 0 ? 0 : favoriteIndex) + delta));
      selectFavoriteIndex(next);
      favoritesGallery.focusCurrent();
    }

    function handleDirection(direction) {
      if (exploreOpen || inspector.searchHasFocus()) {
        return;
      }
      if (section === "library") {
        if (galleryExpanded) {
          if (direction === "left") {
            libraryGallery.moveBy(-1);
          } else if (direction === "right") {
            libraryGallery.moveBy(1);
          } else if (direction === "up") {
            libraryGallery.moveVertical(-1);
          } else if (direction === "down") {
            libraryGallery.moveVertical(1);
          }
        } else if (direction === "left" || direction === "up") {
          stepLibrary(-1);
        } else if (direction === "right" || direction === "down") {
          stepLibrary(1);
        }
      } else if (section === "favorites") {
        if (direction === "left" || direction === "up") {
          stepFavorites(-1);
        } else if (direction === "right" || direction === "down") {
          stepFavorites(1);
        }
      }
    }

    function activateCurrentSelection() {
      if (exploreOpen || !hasSelectableCandidate) {
        return;
      }
      if (section === "library") {
        if (libraryIndex < 0 || libraryIndex >= libraryItems.length) {
          return;
        }
        if (galleryExpanded) {
          libraryGallery.activateCurrent();
        } else {
          applyCandidate();
        }
      } else if (section === "favorites") {
        if (favoriteIndex >= 0 && favoriteIndex < favoriteItems.length) {
          applyCandidate();
        }
      }
    }

    function searchHasFocus() {
      return inspector.searchHasFocus();
    }

    function submitSearch() {
      if (exploreOpen) {
        return;
      }
      if (section === "workshop" && workshopPage.sourceKey === "wallhaven") {
        workshopPage.searchWallhaven(query);
      }
    }

    function findSimilarCandidate() {
      const candidate = previewCandidate;
      if (!candidate || candidate.source !== "wallhaven" || !candidate.data || !candidate.data.id) {
        return;
      }
      section = "workshop";
      workshopPage.sourceKey = "wallhaven";
      workshopPage.findSimilar(candidate.data.id);
    }

    function openExplore(sourceId) {
      exploreInitialSourceId = sourceId ? String(sourceId) : "";
      exploreOpen = true;
    }

    function requestSection(id) {
      if (id === "import") {
        localWallpaperFilePicker.open();
        return;
      }
      if (id === "settings") {
        openSettingsPanel();
        return;
      }
      if (id === "explore") {
        openExplore("");
        return;
      }
      holdSelectionSync();
      section = id;
      exploreOpen = false;
      paletteOverride = null;
      if (id === "library") {
        Qt.callLater(() => {
                       refreshLocal();
                       const selectedPath = previewCandidate && previewCandidate.source === "local" ? previewCandidate.path : "";
                       const selectedIndex = panelContent.indexByPath(libraryItems, selectedPath);
                       if (selectedIndex !== -1) {
                         libraryIndex = selectedIndex;
                       } else if (libraryIndex >= 0 && libraryIndex < libraryItems.length) {
                         setCandidateFromItem(libraryItems[libraryIndex], "local");
                       } else if (libraryItems.length > 0) {
                         selectLibraryIndex(0);
                       } else {
                         libraryIndex = -1;
                       }
                     });
      } else if (id === "favorites") {
        Qt.callLater(() => {
                       const selectedPath = previewCandidate && previewCandidate.source === "favorite" ? previewCandidate.path : "";
                       const selectedIndex = panelContent.indexByPath(favoriteItems, selectedPath);
                       if (selectedIndex !== -1) {
                         favoriteIndex = selectedIndex;
                       } else if (favoriteIndex >= 0 && favoriteIndex < favoriteItems.length) {
                         setCandidateFromItem(favoriteItems[favoriteIndex], "favorite");
                       } else if (favoriteIndex < 0 && favoriteItems.length > 0) {
                         selectFavoriteIndex(0);
                       } else if (favoriteItems.length === 0) {
                         favoriteIndex = -1;
                       }
                     });
      }
    }

    function openSettingsPanel() {
      const settingsPanel = PanelService.getPanel("settingsPanel", root.screen);
      settingsPanel.requestedTab = SettingsPanel.Tab.Wallpaper;
      settingsPanel.open();
    }

    function selectMonitorAll() {
      Settings.data.wallpaper.setWallpaperOnAllMonitors = true;
    }

    function selectMonitor(screenName) {
      if (!screenName) {
        return;
      }
      const idx = Quickshell.screens.findIndex(s => s.name === screenName);
      if (idx < 0) {
        return;
      }
      Settings.data.wallpaper.setWallpaperOnAllMonitors = false;
      if (idx !== currentScreenIndex) {
        currentScreenIndex = idx;
      }
    }

    function selectAppliedOnOpen() {
      const applied = appliedWallpaperPath;
      if (applied !== "") {
        for (let i = 0; i < libraryItems.length; i++) {
          if (libraryItems[i].path === applied) {
            libraryIndex = i;
            previewCandidate = makeCandidate(libraryItems[i], "local");
            return;
          }
        }
      }
      if (libraryItems.length > 0) {
        libraryIndex = 0;
        previewCandidate = makeCandidate(libraryItems[0], "local");
      } else {
        libraryIndex = -1;
        previewCandidate = null;
      }
    }

    function applyTargetMatches(requested, actual) {
      return requested === undefined || requested === null || requested === "" || requested === actual;
    }

    function matchesPendingApply(screenName, path) {
      const pending = pendingApply;
      if (!pending || pending.path !== path) {
        return false;
      }
      return applyTargetMatches(pending.screenName, screenName);
    }

    function finishApplyConfirmed(screenName, path) {
      if (!matchesPendingApply(screenName, path)) {
        return false;
      }
      holdSelectionSync();
      previewCandidate = null;
      appliedWallpaperPath = path;
      clearColorPreview();
      pendingApply = null;
      ToastService.showNotice(I18n.tr("wallpaper.panel.applied-toast-title"), I18n.tr("wallpaper.selector.applied-toast-body"), "check", 2500);
      root.close();
      return true;
    }

    function finishApplyFailed(screenName, path, error) {
      if (!matchesPendingApply(screenName, path)) {
        return false;
      }
      holdSelectionSync();
      pendingApply = null;
      appliedWallpaperPath = WallpaperService.getWallpaper(currentScreenName) || "";
      ToastService.showError(I18n.tr("wallpaper.panel.applied-toast-title"), error || I18n.tr("wallpaper.selector.apply-failed"));
      return true;
    }

    function applyWallpaper(path) {
      if (!path) {
        return;
      }
      clearColorPreview();
      const target = applyTargetScreenName;
      const screenName = target === undefined ? undefined : target;
      const appearance = WallpaperService.wallpaperSelectionAppearance;
      pendingApply = {
        "path": path,
        "screenName": screenName
      };
      WallpaperService.changeWallpaperWithFavorite(path, screenName, appearance);
    }

    function performApply(path, screenName, appearance, ticket) {
      if (!path || (ticket !== undefined && !WallpaperService.isApplyIntentCurrent(ticket))) {
        return;
      }
      clearColorPreview();
      pendingApply = {
        "path": path,
        "screenName": screenName
      };
      WallpaperService.changeWallpaperWithFavorite(path, screenName, appearance);
    }

    function applyCandidate() {
      if (!hasSelectableCandidate) {
        return;
      }
      const candidate = previewCandidate;
      if (!candidate) {
        return;
      }
      if (candidate.source === "wallhaven" || candidate.source === "video") {
        clearColorPreview();
        workshopPage.applyCandidate(candidate);
        return;
      }
      const path = String(candidate.path || "");
      if (path === "") {
        return;
      }
      const target = applyTargetScreenName;
      const screenName = target === undefined ? undefined : target;
      const screenObject = target === undefined ? currentScreen : (Quickshell.screens.find(s => s.name === target) || currentScreen);
      const appearance = WallpaperService.wallpaperSelectionAppearance;
      const applyTicket = WallpaperService.beginApplyIntent(screenName);
      // Videos are never probed as images; only still wallpapers can be low-res.
      if (panelContent.isVideoPath(path)) {
        panelContent.performApply(path, screenName, appearance, applyTicket);
        return;
      }
      WallpaperUpscaleService.probeImageResolution(path, function (width, height) {
        if (!WallpaperService.isApplyIntentCurrent(applyTicket)) {
          return;
        }
        const lowRes = width > 0 && height > 0 && WallpaperUpscaleService.isLowRes(width, height, screenObject);
        if (!lowRes || !upscalePromptItem) {
          panelContent.performApply(path, screenName, appearance, applyTicket);
          return;
        }
        upscalePromptItem.show(screenObject, width, height, function (resolve) {
          resolve(path, "");
        }, function (decision, upscaledPath) {
          if (decision === "cancel" || !WallpaperService.isApplyIntentCurrent(applyTicket)) {
            return;
          }
          panelContent.performApply(decision === "upscaled" ? upscaledPath : path, screenName, appearance, applyTicket);
        });
      });
    }

    function toggleFavoritePath(path) {
      if (!path || path.indexOf("/") !== 0) {
        return;
      }
      const monitor = Settings.data.wallpaper.setWallpaperOnAllMonitors ? undefined : currentScreenName;
      WallpaperService.toggleFavorite(path, WallpaperService.wallpaperSelectionAppearance, monitor);
    }

    function togglePlayback() {
      if (XWallpaperService.available) {
        XWallpaperService.setPaused(!XWallpaperService.paused);
        return;
      }
      if (activeIsVideo) {
        previewPlaying = !previewPlaying;
      }
    }

    function requestMode(mode) {
      if (mode === "slices") {
        galleryMode = "slices";
        galleryExpanded = false;
      } else {
        galleryMode = mode;
        galleryExpanded = true;
      }
    }

    function toggleExpand() {
      if (galleryExpanded) {
        galleryExpanded = false;
        return;
      }
      if (galleryMode === "slices") {
        galleryMode = "geometric";
      }
      galleryExpanded = true;
    }

    function togglePresentation() {
      if (!presentationMode) {
        section = "library";
        galleryExpanded = false;
      }
      presentationMode = !presentationMode;
    }

    function closeExplore() {
      exploreOpen = false;
      exploreInitialSourceId = "";
      Qt.callLater(() => inspector.focusSearch());
    }

    // ---- colour indexing helpers ------------------------------------
    function metricsFromColorString(colorString) {
      if (!colorString) {
        return null;
      }
      const c = Qt.color(colorString);
      if (!c || c.a === 0) {
        return null;
      }
      return {
        "h": Math.max(0, Math.min(1, c.hslHue)),
        "s": Math.max(0, Math.min(1, c.hslSaturation)),
        "v": Math.max(0, Math.min(1, c.hslLightness))
      };
    }

    function parsePixelOutput(text) {
      const s = String(text || "").trim().toLowerCase();
      if (s === "") {
        return null;
      }
      let r = 0;
      let g = 0;
      let b = 0;
      let ok = false;
      let match = s.match(/(?:srgb|rgba)\(([^)]+)\)/);
      if (match) {
        const parts = match[1].split(",").map(value => parseFloat(value));
        if (parts.length >= 3 && !isNaN(parts[0]) && !isNaN(parts[1]) && !isNaN(parts[2])) {
          let values = parts.slice(0, 3);
          if (values.every(v => v <= 1.0001)) {
            values = values.map(v => v * 255);
          }
          r = values[0] / 255;
          g = values[1] / 255;
          b = values[2] / 255;
          ok = true;
        }
      } else {
        match = s.match(/gray\(([^)]+)\)/);
        if (match) {
          let pct = parseFloat(match[1]);
          if (!isNaN(pct)) {
            if (s.indexOf("%") >= 0) {
              pct /= 100;
            }
            r = g = b = pct;
            ok = true;
          }
        } else if (s.charAt(0) === "#" && (s.length === 7 || s.length === 4)) {
          const c = Qt.color(s);
          if (c) {
            r = c.r;
            g = c.g;
            b = c.b;
            ok = true;
          }
        }
      }
      if (!ok) {
        return null;
      }
      const max = Math.max(r, g, b);
      const min = Math.min(r, g, b);
      const l = (max + min) / 2;
      const delta = max - min;
      let sat = 0;
      if (delta !== 0) {
        sat = delta / (1 - Math.abs(2 * l - 1));
      }
      let hue = 0;
      if (delta !== 0) {
        if (max === r) {
          hue = ((g - b) / delta) % 6;
        } else if (max === g) {
          hue = (b - r) / delta + 2;
        } else {
          hue = (r - g) / delta + 4;
        }
        hue /= 6;
        if (hue < 0) {
          hue += 1;
        }
      }
      return {
        "h": hue,
        "s": Math.max(0, Math.min(1, sat)),
        "v": max
      };
    }

    function itemColorState(path) {
      const cached = colorCache[path];
      if (cached !== undefined) {
        return cached;
      }
      const favorite = WallpaperService.favoriteEntryForPath(path);
      if (favorite && favorite.paletteColors && favorite.paletteColors.length > 0) {
        const metrics = metricsFromColorString(favorite.paletteColors[0]);
        if (metrics) {
          return metrics;
        }
      }
      return undefined;
    }

    function favoriteColorState(entry, path) {
      if (entry && entry.paletteColors && entry.paletteColors.length > 0) {
        const metrics = metricsFromColorString(entry.paletteColors[0]);
        if (metrics) {
          return metrics;
        }
      }
      const cached = colorCache[path];
      if (cached !== undefined && cached !== "pending" && cached !== "failed") {
        return cached;
      }
      return itemColorState(path);
    }

    function colorMatches(metrics, target) {
      if (!metrics || !target) {
        return false;
      }
      if (target.neutral) {
        return metrics.s < 0.24;
      }
      if (metrics.s < 0.09) {
        return false;
      }
      const raw = Math.abs(metrics.h - target.hue);
      const diff = Math.min(raw, 1 - raw);
      return diff <= 0.10;
    }

    function setColorState(path, state) {
      holdSelectionSync();
      const next = Object.assign({}, colorCache);
      next[path] = state;
      colorCache = next;
      colorRevision++;
    }

    function startNextColorJob() {
      while (colorQueue.length > 0) {
        const next = colorQueue.shift();
        if (localPaths.indexOf(next) === -1 || colorCache[next] !== undefined || isVideoPath(next)) {
          continue;
        }
        colorIndexing = true;
        colorCurrentPath = next;
        colorCommand = ["magick", next, "-resize", "1x1!", "-format", "%[pixel:p{0,0}]", "info:"];
        colorProc.running = true;
        return;
      }
      colorIndexing = false;
      Qt.callLater(() => panelContent.kickColorIndex());
    }

    function kickColorIndex() {
      if (colorFilter === null || colorFilter === undefined) {
        if (colorProc.running) {
          colorProc.running = false;
        }
        colorQueue = [];
        colorIndexing = false;
        return;
      }
      if (colorIndexing || colorProc.running) {
        return;
      }
      const pending = [];
      for (let i = 0; i < localPaths.length; i++) {
        const path = localPaths[i];
        if (!path || isVideoPath(path)) {
          continue;
        }
        if (colorCache[path] === undefined && itemColorState(path) === undefined) {
          pending.push(path);
        }
      }
      if (pending.length === 0) {
        colorIndexing = false;
        return;
      }
      colorQueue = pending.slice();
      startNextColorJob();
    }

    function finishColorJob(exitCode) {
      const path = colorCurrentPath;
      let state = "failed";
      if (exitCode === 0) {
        const stdoutText = colorProc.stdout && colorProc.stdout.text ? colorProc.stdout.text : "";
        const metrics = parsePixelOutput(stdoutText);
        if (metrics) {
          state = metrics;
        }
      }
      if (path !== "") {
        setColorState(path, state);
      }
      colorCurrentPath = "";
      startNextColorJob();
    }

    function refreshCurrentScreenData() {
      holdSelectionSync();
      appliedWallpaperPath = WallpaperService.getWallpaper(currentScreenName) || "";
      libraryIndex = -1;
      favoriteIndex = -1;
      previewCandidate = null;
      previewPlaying = true;
      refreshLocal();
    }

    onCurrentScreenIndexChanged: refreshCurrentScreenData()
    onColorFilterChanged: {
      holdSelectionSync();
      kickColorIndex();
    }
    onSectionChanged: {
      holdSelectionSync();
      if (section !== "customize") {
        paletteOverride = null;
      }
      if (section === "library") {
        Qt.callLater(() => refreshLocal());
      }
    }
    onQueryChanged: {
      holdSelectionSync();
      if (section === "workshop" && workshopPage.sourceKey === "wallhaven") {
        wallhavenSearchDebounce.restart();
      } else {
        wallhavenSearchDebounce.stop();
      }
    }

    onLibraryItemsChanged: {
      holdSelectionSync();
      if (libraryItems.length === 0) {
        libraryIndex = -1;
        if (previewCandidate && previewCandidate.source === "local") {
          previewCandidate = null;
        }
        return;
      }
      if (previewCandidate && previewCandidate.source === "local") {
        const selectedIndex = panelContent.indexByPath(libraryItems, previewCandidate.path);
        if (selectedIndex !== -1) {
          libraryIndex = selectedIndex;
          return;
        }
      }
      if (section !== "library") {
        if (libraryIndex >= libraryItems.length) {
          libraryIndex = libraryItems.length - 1;
        } else if (libraryIndex < -1) {
          libraryIndex = -1;
        }
        return;
      }
      if (restoringAppliedSelection) {
        return;
      }
      const nextIndex = Math.max(0, Math.min(libraryIndex >= 0 ? libraryIndex : 0, libraryItems.length - 1));
      libraryIndex = nextIndex;
      if (!previewCandidate || previewCandidate.source === "local") {
        setCandidateFromItem(libraryItems[nextIndex], "local");
      }
    }

    onFavoriteItemsChanged: {
      holdSelectionSync();
      if (favoriteItems.length === 0) {
        favoriteIndex = -1;
        if (previewCandidate && previewCandidate.source === "favorite") {
          previewCandidate = null;
        }
        return;
      }
      if (previewCandidate && previewCandidate.source === "favorite") {
        const selectedIndex = panelContent.indexByPath(favoriteItems, previewCandidate.path);
        if (selectedIndex !== -1) {
          favoriteIndex = selectedIndex;
          return;
        }
      }
      if (favoriteIndex < 0 || favoriteIndex >= favoriteItems.length) {
        favoriteIndex = Math.max(0, Math.min(favoriteIndex, favoriteItems.length - 1));
      }
      if (section === "favorites" && favoriteIndex >= 0 && favoriteIndex < favoriteItems.length) {
        if (!previewCandidate || (previewCandidate.source === "favorite" && previewCandidate.path !== favoriteItems[favoriteIndex].path)) {
          setCandidateFromItem(favoriteItems[favoriteIndex], "favorite");
        }
      }
    }

    color: "transparent"

    Component.onCompleted: {
      root.contentItem = panelContent;
      currentScreenIndex = ownScreenIndex();
      if (Settings.data.wallpaper.useWallhaven && sourceKey === "local") {
        Settings.data.wallpaper.wallpaperSource = "wallhaven";
      }
      const configuredSource = Settings.data.wallpaper.wallpaperSource;
      if (configuredSource === "wallhaven" || configuredSource === "moewalls" || configuredSource === "motionbgs") {
        workshopPage.sourceKey = configuredSource;
      }
      refreshLocal();
      appliedWallpaperPath = WallpaperService.getWallpaper(currentScreenName) || "";
    }

    Connections {
      target: WallpaperService

      function onWallpaperChanged(screenName, path) {
        if (!panelContent.currentScreen || screenName === panelContent.currentScreenName || screenName === undefined || Settings.data.wallpaper.setWallpaperOnAllMonitors) {
          if (panelContent.pendingApply && panelContent.applyTargetMatches(panelContent.pendingApply.screenName, screenName)) {
            return;
          }
          panelContent.holdSelectionSync();
          panelContent.appliedWallpaperPath = path;
        }
      }

      function onWallpaperConfirmed(screenName, path) {
        if (panelContent.finishApplyConfirmed(screenName, path)) {
          return;
        }
        if (!panelContent.exploreOpen || panelContent.pendingApply !== null) {
          return;
        }
        if (screenName !== panelContent.currentScreenName) {
          return;
        }
        panelContent.holdSelectionSync();
        panelContent.appliedWallpaperPath = path;
        Qt.callLater(() => panelContent.selectAppliedOnOpen());
      }

      function onWallpaperApplyFailed(screenName, path, error) {
        panelContent.finishApplyFailed(screenName, path, error);
      }

      function onWallpaperListChanged(screenName, count) {
        if (screenName === panelContent.currentScreenName) {
          panelContent.refreshLocal();
        }
      }

      function onWallpaperDirectoryChanged(screenName, directory) {
        if (screenName === panelContent.currentScreenName) {
          panelContent.refreshLocal();
        }
      }

      function onFavoritesChanged(path) {
        panelContent.holdSelectionSync();
        panelContent.localRevision++;
        panelContent.kickColorIndex();
      }

      function onFavoriteDataUpdated(path) {
        panelContent.holdSelectionSync();
        panelContent.localRevision++;
      }

      function onWallpaperSelectionAppearanceChanged() {
        panelContent.holdSelectionSync();
        panelContent.localRevision++;
      }

      function onScanningChanged() {
        panelContent.holdSelectionSync();
        panelContent.localRevision++;
      }
    }

    Connections {
      target: Quickshell

      function onScreensChanged() {
        if (panelContent.currentScreenName !== "") {
          panelContent.refreshLocal();
        }
      }
    }

    Connections {
      target: root

      function onOpened() {
        if (!root.contentItem) {
          root.contentItem = panelContent;
        }
        panelContent.holdSelectionSync();
        panelContent.presentationMode = false;
        panelContent.exploreOpen = false;
        panelContent.exploreInitialSourceId = "";
        panelContent.currentScreenIndex = panelContent.ownScreenIndex();
        panelContent.pendingApply = null;
        panelContent.appliedWallpaperPath = WallpaperService.getWallpaper(panelContent.currentScreenName) || "";
        panelContent.previewCandidate = null;
        panelContent.galleryExpanded = false;
        panelContent.galleryMode = "slices";
        panelContent.previewPlaying = true;
        panelContent.restoringAppliedSelection = true;
        panelContent.refreshLocal();
        Qt.callLater(() => {
                       panelContent.selectAppliedOnOpen();
                       panelContent.restoringAppliedSelection = false;
                       inspector.focusSearch();
                     });
      }
    }

    Timer {
      id: wallhavenSearchDebounce
      interval: 500
      repeat: false
      onTriggered: {
        if (panelContent.section === "workshop" && workshopPage.sourceKey === "wallhaven") {
          workshopPage.searchWallhaven(panelContent.query);
        }
      }
    }

    Process {
      id: colorProc

      command: panelContent.colorCommand
      stdout: StdioCollector {}
      stderr: StdioCollector {}

      onExited: exitCode => Qt.callLater(() => panelContent.finishColorJob(exitCode))
    }

    // Transparent over the real desktop: no second copy of the wallpaper, no
    // blur. Only the scrim keeps rail and inspector text readable.
    Rectangle {
      anchors.fill: parent
      radius: Style.radiusL
      color: Qt.alpha(HydraColor.mSurface, panelContent.backdropDim)
    }

    // ---- dialogs & popups -------------------------------------------
    Loader {
      id: wallhavenSettingsPopup

      source: "WallhavenSettingsPopup.qml"
      onLoaded: {
        if (item) {
          item.screen = root.screen;
        }
      }
    }

    NColorPickerDialog {
      id: solidColorPicker

      screen: root.screen
      selectedColor: Settings.data.wallpaper.solidColor
      onColorSelected: color => WallpaperService.setSolidColor(color.toString())
    }

    NFilePicker {
      id: localWallpaperFilePicker

      title: I18n.tr("wallpaper.panel.import-local-title")
      selectionMode: "files"
      initialPath: Settings.data.wallpaper.directory || Quickshell.env("HOME") + "/Pictures"
      nameFilters: [I18n.tr("wallpaper.panel.import-filter-media") + " (*.webm *.mp4 *.mkv *.mov *.png *.jpg *.jpeg *.webp)", I18n.tr("wallpaper.panel.import-filter-all") + " (*)"]
      onAccepted: paths => {
                    if (paths.length === 0) {
                      return;
                    }
                    panelContent.applyWallpaper(paths[0]);
                  }
    }

    // ---- main composition -------------------------------------------
    // The inspector owns the full right column from the selector's top; on the
    // left, the carousel sits above the rail/center row in a ColumnLayout so
    // a hidden carousel collapses instead of leaving an empty row.
    RowLayout {
      anchors.fill: parent
      anchors.margins: Style.marginL
      spacing: Style.marginM

      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Style.marginM

        // Top-left: slice carousel, spanning the space left of the inspector
        Item {
          visible: panelContent.section === "library" && !panelContent.presentationMode && !panelContent.galleryExpanded
          Layout.fillWidth: true
          Layout.preferredHeight: visible ? panelContent.carouselHeight : 0

          WallpaperSlicesCarousel {
            visible: panelContent.libraryItems.length > 0
            anchors.fill: parent
            // Arrows are routed centrally by the panel; avoid stepping twice.
            Keys.enabled: false
            items: panelContent.libraryItems
            currentIndex: panelContent.libraryIndex
            onIndexSelected: index => {
                               if (panelContent.section === "library" && !panelContent.galleryExpanded && !panelContent.presentationMode) {
                                 panelContent.selectLibraryIndex(index);
                               }
                             }
            onItemActivated: index => {
                                if (panelContent.section === "library" && !panelContent.galleryExpanded && !panelContent.presentationMode) {
                                  panelContent.selectLibraryIndex(index);
                                  panelContent.applyCandidate();
                                }
                              }
          }

          Rectangle {
            visible: panelContent.libraryItems.length === 0
            anchors.fill: parent
            color: Qt.alpha(HydraColor.mSurfaceContainerLow, 0.70)
            radius: Style.radiusL

            ColumnLayout {
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.marginL * 2, Math.round(460 * panelContent.ui))
              spacing: Style.marginXS

              NIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: "photo-search"
                pointSize: Style.fontSizeL
                color: HydraColor.mOnSurfaceVariant
              }

              NText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: panelContent.emptyTitle
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurface
                wrapMode: Text.Wrap
              }

              NText {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: panelContent.emptyBody
                pointSize: Style.fontSizeS
                color: HydraColor.mOnSurfaceVariant
                wrapMode: Text.Wrap
              }
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.fillHeight: true
          spacing: Style.marginM

          // Left: navigation rail, full height beneath the carousel
          Item {
            visible: !panelContent.presentationMode
            Layout.preferredWidth: panelContent.railWidth
            Layout.fillHeight: true

            WallpaperSidebar {
              anchors.fill: parent
              activeSection: panelContent.activeSection
              onSectionRequested: section => panelContent.requestSection(section)
            }
          }

          // Center: page stack
          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            StackLayout {
              id: centerStack

              anchors.fill: parent
              currentIndex: {
                switch (panelContent.section) {
                case "themes":
                  return 1;
                case "customize":
                  return 2;
                case "workshop":
                  return 3;
                case "favorites":
                  return 4;
                case "manage":
                  return 5;
                default:
                  return 0;
                }
              }

              // 0 — Library selector / expanded gallery
              Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                  anchors.fill: parent
                  spacing: Style.marginS
                  visible: opacity > 0.01
                  opacity: panelContent.galleryExpanded && !panelContent.presentationMode ? 0 : 1

                  transform: Translate {
                    y: panelContent.galleryExpanded && !panelContent.presentationMode ? -Math.round(16 * panelContent.ui) : 0

                    Behavior on y {
                      enabled: Style.motionEnabled
                      NumberAnimation {
                        duration: Style.animationSlow
                        easing.type: Easing.OutCubic
                      }
                    }
                  }

                  Behavior on opacity {
                    enabled: Style.motionEnabled
                    NumberAnimation {
                      duration: Style.animationNormal
                      easing.type: Easing.OutCubic
                    }
                  }

                  // Transparent: the candidate is previewed on the real desktop.
                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                  }
                }

                NBox {
                  anchors.fill: parent
                  visible: opacity > 0.01
                  opacity: panelContent.galleryExpanded && !panelContent.presentationMode ? 1 : 0
                  scale: opacity > 0.5 ? 1 : 0.985
                  color: Qt.alpha(HydraColor.mSurfaceContainerLow, 0.74)
                  radius: Style.radiusL

                  transform: Translate {
                    y: panelContent.galleryExpanded && !panelContent.presentationMode ? 0 : Math.round(18 * panelContent.ui)

                    Behavior on y {
                      enabled: Style.motionEnabled
                      NumberAnimation {
                        duration: Style.animationSlow
                        easing.type: Easing.OutCubic
                      }
                    }
                  }

                  Behavior on opacity {
                    enabled: Style.motionEnabled
                    NumberAnimation {
                      duration: Style.animationNormal
                      easing.type: Easing.OutCubic
                    }
                  }
                  Behavior on scale {
                    enabled: Style.motionEnabled
                    NumberAnimation {
                      duration: Style.animationNormal
                      easing.type: Easing.OutCubic
                    }
                  }

                  WallpaperLibraryGallery {
                    id: libraryGallery

                    anchors.fill: parent
                    anchors.margins: Style.marginL
                    // Only feed the grid while expanded: a hidden model reset
                    // must never emit a synthetic index selection.
                    items: panelContent.section === "library" && panelContent.galleryExpanded && !panelContent.presentationMode ? panelContent.libraryItems : []
                    currentIndex: panelContent.libraryIndex
                    mode: panelContent.galleryMode
                    localControls: true
                    scanning: WallpaperService.scanning
                    emptyTitle: panelContent.emptyTitle
                    emptyBody: panelContent.emptyBody
                    onIndexSelected: index => {
                                       if (!panelContent.selectionSyncHeld && panelContent.section === "library" && panelContent.galleryExpanded && !panelContent.presentationMode) {
                                         panelContent.selectLibraryIndex(index);
                                       }
                                     }
                    onItemActivated: index => {
                                        if (!panelContent.selectionSyncHeld && panelContent.section === "library" && panelContent.galleryExpanded && !panelContent.presentationMode) {
                                          panelContent.selectLibraryIndex(index);
                                          panelContent.applyCandidate();
                                        }
                                      }
                    onFavoriteToggled: item => panelContent.toggleFavoritePath(item?.path || "")
                    onModeRequested: mode => panelContent.requestMode(mode)
                  }
                }
              }

              // 1 — Themes
              WallpaperAppearancePage {
                Layout.fillWidth: true
                Layout.fillHeight: true
                screen: root.screen
                onSettingsRequested: panelContent.openSettingsPanel()
              }

              // 2 — Personalizações (grading + palette)
              WallpaperCustomizePage {
                Layout.fillWidth: true
                Layout.fillHeight: true
                wallpaperPath: panelContent.effectivePreviewWallpaperPath
                screenName: panelContent.currentScreenName
                screen: root.screen
                onPaletteOverrideChanged: scheme => {
                                             if (panelContent.section === "customize") {
                                               panelContent.paletteOverride = scheme;
                                             }
                                           }
              }

              // 3 — Oficina (online providers). Its providers only load/fetch
              // while this page is actually visible.
              WallpaperWorkshopPage {
                id: workshopPage

                Layout.fillWidth: true
                Layout.fillHeight: true
                screenIndex: panelContent.currentScreenIndex
                screenName: panelContent.applyTargetScreenName ?? ""
                query: panelContent.query
                upscalePrompt: upscalePromptItem
                onPreviewRequested: candidate => {
                                         if (panelContent.section === "workshop") {
                                           panelContent.previewCandidate = candidate;
                                         }
                                       }
                onWallhavenQueryChanged: query => {
                                           if (panelContent.query !== query) {
                                             panelContent.query = query;
                                           }
                                         }
                onWallhavenSettingsRequested: anchorItem => {
                                                if (wallhavenSettingsPopup.item) {
                                                  wallhavenSettingsPopup.item.showAt(anchorItem);
                                                }
                                              }
              }

              // 4 — Favoritos
              NBox {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Qt.alpha(HydraColor.mSurfaceContainerLow, 0.86)
                radius: Style.radiusL

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: Style.marginL
                  spacing: Style.marginS

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.marginS

                    NIcon {
                      icon: "heart"
                      pointSize: Style.fontSizeL
                      color: HydraColor.mPrimary
                    }

                    NText {
                      text: I18n.tr("wallpaper.selector.favorites")
                      pointSize: Style.fontSizeL
                      font.weight: Style.fontWeightSemiBold
                      color: HydraColor.mOnSurface
                    }

                    NText {
                      text: I18n.tr("wallpaper.selector.result-count", {
                                      "count": panelContent.favoriteItems.length
                                    })
                      pointSize: Style.fontSizeXS
                      color: HydraColor.mOnSurfaceVariant
                    }

                    Item {
                      Layout.fillWidth: true
                    }
                  }

                  WallpaperLibraryGallery {
                    id: favoritesGallery

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    items: panelContent.section === "favorites" ? panelContent.favoriteItems : []
                    currentIndex: panelContent.favoriteIndex
                    mode: "geometric"
                    showHeader: false
                    emptyTitle: panelContent.emptyTitle
                    emptyBody: panelContent.emptyBody
                    onIndexSelected: index => {
                                       if (!panelContent.selectionSyncHeld && panelContent.section === "favorites") {
                                         panelContent.selectFavoriteIndex(index);
                                       }
                                     }
                    onItemActivated: index => {
                                        if (!panelContent.selectionSyncHeld && panelContent.section === "favorites") {
                                          panelContent.selectFavoriteIndex(index);
                                          panelContent.applyCandidate();
                                        }
                                      }
                    onFavoriteToggled: item => panelContent.toggleFavoritePath(item?.path || "")
                  }
                }
              }

              // 5 — Gerenciar local gallery
              WallpaperManagePage {
                Layout.fillWidth: true
                Layout.fillHeight: true
                targetScreen: panelContent.currentScreen
                filterText: panelContent.query
                upscalePrompt: upscalePromptItem
                onPreviewRequested: candidate => {
                                      if (panelContent.section === "manage") {
                                        panelContent.previewCandidate = candidate;
                                      }
                                    }
              }
            }
          }
        }
      }

      // Right: inspector owns the full height of the selector.
      WallpaperInspector {
          id: inspector

          visible: !panelContent.presentationMode
          Layout.preferredWidth: panelContent.inspectorWidth
          Layout.fillHeight: true

          query: panelContent.query
          currentScreenName: panelContent.currentScreenName
          contentFilterIndex: panelContent.contentFilterIndex
          colorFilter: panelContent.colorFilter
          onlyFavorites: panelContent.onlyFavorites
          galleryMode: panelContent.galleryMode
          galleryExpanded: panelContent.galleryExpanded
          presentationMode: panelContent.presentationMode
          previewIsVideo: panelContent.activeIsVideo
          previewPlaying: panelContent.previewPlaying
          playbackPaused: XWallpaperService.paused
          playbackAvailable: XWallpaperService.available
          isFavorite: panelContent.currentIsFavorite
          canFavorite: panelContent.canFavorite
          applyEnabled: panelContent.applyEnabled
          applying: panelContent.applying
          candidateTitle: panelContent.candidateTitle
          candidateMeta: panelContent.candidateMeta
          candidateHasUrl: panelContent.candidateHasUrl
          candidateIsWallhaven: panelContent.previewCandidate?.source === "wallhaven"
          matchingCount: panelContent.matchingCount
          candidatePath: panelContent.hasSelectableCandidate ? panelContent.effectivePreviewWallpaperPath : ""

        onSearchQueryEdited: query => panelContent.query = query
          onSearchSubmitted: panelContent.submitSearch()
          onMonitorAllRequested: panelContent.selectMonitorAll()
          onMonitorRequested: screenName => panelContent.selectMonitor(screenName)
          onContentFilterSelected: index => {
            if (index === 3) {
              panelContent.openExplore("steam");
            } else {
              panelContent.holdSelectionSync();
              panelContent.contentFilterIndex = index;
            }
          }
          onColorFilterSelected: entry => {
            panelContent.holdSelectionSync();
            panelContent.colorFilter = entry;
          }
          onOnlyFavoritesToggled: enabled => {
            panelContent.holdSelectionSync();
            panelContent.onlyFavorites = enabled;
          }
          onModeRequested: mode => panelContent.requestMode(mode)
          onExpandRequested: panelContent.toggleExpand()
          onPresentationRequested: panelContent.togglePresentation()
          onPlayPauseRequested: panelContent.togglePlayback()
          onFavoriteToggleRequested: panelContent.toggleFavoritePath(panelContent.favoritePath)
          onExploreRequested: panelContent.openExplore("")
          onImportRequested: localWallpaperFilePicker.open()
          onApplyRequested: panelContent.applyCandidate()
          onCancelRequested: {
            panelContent.clearColorPreview();
            root.close();
          }
          onOpenCandidateUrlRequested: {
            const url = panelContent.previewCandidate?.meta?.url;
            if (url) {
              Qt.openUrlExternally(url);
            }
          }
          onFindSimilarRequested: panelContent.findSimilarCandidate()
      }
    }

    // Presentation exit affordance
    NIconButton {
      visible: panelContent.presentationMode
      anchors.top: parent.top
      anchors.margins: Style.marginL
      z: 120
      icon: "minimize"
      tooltipText: I18n.tr("wallpaper.selector.exit-presentation")
      baseSize: Style.baseWidgetSize
      colorBg: Qt.alpha(HydraColor.mSurfaceContainerHigh, 0.85)
      colorFg: HydraColor.mOnSurface
      colorBorder: "transparent"
      colorBorderHover: "transparent"
      onClicked: panelContent.presentationMode = false
    }

    // Low-resolution warning + waifu2x upscale
    WallpaperUpscalePrompt {
      id: upscalePromptItem
    }

    // Explore overlay (owned by the XExplore component); overlays the whole panel
    Component {
      id: exploreComponent

      XExplore {
        screenName: panelContent.applyTargetScreenName || ""
        initialSourceId: panelContent.exploreInitialSourceId
        onCloseRequested: panelContent.closeExplore()
      }
    }

    Loader {
      id: exploreLoader

      anchors.fill: parent
      z: 300
      active: panelContent.exploreOpen
      sourceComponent: exploreComponent
    }

    Rectangle {
      anchors.fill: parent
      z: 301
      visible: panelContent.exploreOpen && exploreLoader.status === Loader.Error
      color: HydraColor.mSurface

      ColumnLayout {
        anchors.centerIn: parent
        spacing: Style.marginM

        NIcon {
          Layout.alignment: Qt.AlignHCenter
          icon: "alert-circle"
          pointSize: Style.fontSizeXXXL
          color: HydraColor.mOnSurfaceVariant
        }

        NText {
          Layout.alignment: Qt.AlignHCenter
          text: I18n.tr("wallpaper.selector.explore-unavailable")
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSurface
        }

        NButton {
          Layout.alignment: Qt.AlignHCenter
          text: I18n.tr("common.close")
          onClicked: panelContent.closeExplore()
        }
      }
    }
  }
}
