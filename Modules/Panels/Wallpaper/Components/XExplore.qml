import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Services.UI
import qs.Widgets

// X-Wallpaper explorer: adaptive sources rail, virtualized results grid,
// source-aware collapsible filters, paging, preview and download/apply flow.
FocusScope {
  id: root

  // Empty means "all monitors", matching the panel's apply target contract.
  property string screenName: ""
  // Source requested when the explorer is opened (e.g. selector Scenes route).
  property string initialSourceId: "wallhaven"

  signal closeRequested

  implicitWidth: 800 * Style.uiScaleRatio
  implicitHeight: 600 * Style.uiScaleRatio
  readonly property real scale: Style.uiScaleRatio
  readonly property bool deckAvailable: typeof XWallpaperService !== "undefined" && XWallpaperService.available
  readonly property var targetScreen: root.screenName === "" ? undefined : root.screenName
  readonly property real railWidth: Math.round(Math.max(150 * root.scale, Math.min(212 * root.scale, root.width * 0.135)))
  readonly property real filterWidth: Math.round(Math.max(226 * root.scale, Math.min(300 * root.scale, root.width * 0.19)))
  readonly property string screenResolution: {
    const screens = Quickshell.screens || [];
    let target = null;
    for (let index = 0; index < screens.length; index++) {
      if (screens[index].name === root.screenName) {
        target = screens[index];
        break;
      }
    }
    if (!target && screens.length > 0) {
      target = screens[0];
    }
    if (!target) {
      return "1920x1080";
    }
    return Math.round(target.width) + "x" + Math.round(target.height);
  }

  // Search/list state
  property string currentSourceId: "wallhaven"
  readonly property int localPageSize: 60
  readonly property int favoritesRev: WallpaperService.favoritesRevision
  property bool _ready: false
  property bool _localRefreshPending: false
  property var results: []
  property bool loading: false
  property bool loadingMore: false
  property string errorMessage: ""
  property bool credentialError: false
  property int currentPage: 1
  property int lastPage: 0
  property int requestSeq: 0
  property string activeRequestSource: ""
  property int activeRequestPage: 1
  property bool pendingAppend: false
  property var queryBySource: ({
    "wallhaven": Settings.data.wallpaper.wallhavenQuery || ""
  })
  property var sourceCounts: ({})
  property var downloadedKeys: ({})
  property bool filtersOpen: true

  // Per-source filter values. Wallhaven mirrors Settings so the existing
  // Wallhaven settings popup and quick filters keep working unchanged.
  property var wallhavenFilters: ({
    "categories": Settings.data.wallpaper.wallhavenCategories || "111",
    "purity": Settings.data.wallpaper.wallhavenPurity || "100",
    "sorting": Settings.data.wallpaper.wallhavenSorting || "relevance",
    "order": Settings.data.wallpaper.wallhavenOrder || "desc",
    "topRange": Settings.data.wallpaper.wallhavenTopRange || "1M",
    "atleast": (Settings.data.wallpaper.wallhavenResolutionMode === "atleast" && Settings.data.wallpaper.wallhavenResolutionWidth && Settings.data.wallpaper.wallhavenResolutionHeight) ? (Settings.data.wallpaper.wallhavenResolutionWidth + "x" + Settings.data.wallpaper.wallhavenResolutionHeight) : "",
    "resolutions": (Settings.data.wallpaper.wallhavenResolutionMode === "exact" && Settings.data.wallpaper.wallhavenResolutionWidth && Settings.data.wallpaper.wallhavenResolutionHeight) ? (Settings.data.wallpaper.wallhavenResolutionWidth + "x" + Settings.data.wallpaper.wallhavenResolutionHeight) : "",
    "ratios": Settings.data.wallpaper.wallhavenRatios || "",
    "colors": Settings.data.wallpaper.wallhavenColors || "",
    "atmost": ""
  })
  property var deckFilters: ({
    "unsplash": {
      "order_by": "relevant",
      "orientation": "",
      "color": "",
      "content_filter": "high"
    },
    "pexels": {
      "orientation": "",
      "size": "",
      "color": ""
    },
    "youtube": {
      "max_duration": 0
    },
    "steam": {
      "days": 7
    }
  })

  // Preview/download state
  property var previewItem: null
  property string previewSourceLabel: ""
  property string previewPath: ""
  property bool downloadBusy: false
  property string downloadItemKey: ""
  property string downloadStatus: ""
  property string downloadError: ""
  property int downloadToken: 0
  property int previewToken: 0
  property var pendingApply: null
  property int applySeq: 0
  property bool _destroyed: false

  // Entrance motion (opacity + vertical offset, 450ms base, reduced motion aware).
  property real reveal: 0

  readonly property var currentFilters: root.currentSourceId === "wallhaven" ? root.wallhavenFilters : (root.deckFilters[root.currentSourceId] || ({}))
  readonly property bool sourceHasFilters: ["wallhaven", "unsplash", "pexels", "youtube", "steam"].indexOf(root.currentSourceId) >= 0
  readonly property bool filtersVisible: root.filtersOpen && root.sourceHasFilters
  readonly property var currentSource: root._sourceDef(root.currentSourceId)
  readonly property string sourceLabel: root.currentSource ? root.currentSource.label : root.currentSourceId
  readonly property bool currentSearchable: root.currentSource ? root.currentSource.searchable === true : true
  readonly property string searchPlaceholder: root.currentSearchable ? root.t("wallpaper.x-explore.search-placeholder", "Buscar em {source}...").replace("{source}", root.sourceLabel) : root.sourceLabel
  readonly property bool hasMore: !root.loading && !root.loadingMore && root.results.length > 0 && (root.lastPage <= 0 || root.currentPage < root.lastPage)
  readonly property var sources: root._buildSources()

  function t(key, fallback) {
    const value = I18n.tr(key);
    return (!I18n.isLoaded || value === key || value.indexOf("!!") === 0) ? fallback : value;
  }

  function _sourceDefs() {
    const locked = root.t("wallpaper.x-explore.locked", "Ative nas configurações");
    return [
      {
        "id": "wallhaven",
        "label": "Wallhaven",
        "icon": "photo",
        "kind": "wallhaven",
        "searchable": true,
        "available": true,
        "reason": ""
      },
      {
        "id": "steam",
        "label": root.t("wallpaper.x-explore.source-steam", "Oficina Steam"),
        "icon": "brand-steam",
        "kind": "deck",
        "searchable": true,
        "available": root.deckAvailable,
        "reason": root.deckAvailable ? "" : locked
      },
      {
        "id": "unsplash",
        "label": "Unsplash",
        "icon": "brand-unsplash",
        "kind": "deck",
        "searchable": true,
        "available": root.deckAvailable,
        "reason": root.deckAvailable ? "" : locked
      },
      {
        "id": "pexels",
        "label": "Pexels",
        "icon": "photo",
        "kind": "deck",
        "searchable": true,
        "available": root.deckAvailable,
        "reason": root.deckAvailable ? "" : locked
      },
      {
        "id": "youtube",
        "label": "YouTube",
        "icon": "brand-youtube",
        "kind": "deck",
        "searchable": true,
        "available": root.deckAvailable,
        "reason": root.deckAvailable ? "" : locked
      },
      {
        "id": "bing",
        "label": root.t("wallpaper.x-explore.source-bing", "Bing Daily"),
        "icon": "brand-bing",
        "kind": "deck",
        "searchable": false,
        "available": root.deckAvailable,
        "reason": root.deckAvailable ? "" : locked
      },
      {
        "id": "moewalls",
        "label": "MoeWalls",
        "icon": "movie",
        "kind": "video",
        "searchable": true,
        "available": true,
        "reason": ""
      },
      {
        "id": "motionbgs",
        "label": "MotionBGS",
        "icon": "video",
        "kind": "video",
        "searchable": true,
        "available": true,
        "reason": ""
      },
      {
        "id": "library",
        "label": root.t("wallpaper.x-explore.source-library", "Biblioteca"),
        "icon": "photo",
        "kind": "local",
        "local": true,
        "searchable": true,
        "available": true,
        "reason": ""
      },
      {
        "id": "favorites",
        "label": root.t("wallpaper.x-explore.source-favorites", "Favoritos"),
        "icon": "heart",
        "kind": "local",
        "local": true,
        "searchable": true,
        "available": true,
        "reason": ""
      }
    ];
  }

  function _buildSources() {
    const defs = root._sourceDefs();
    const output = [];
    for (let index = 0; index < defs.length; index++) {
      const def = defs[index];
      const copy = Object.assign({}, def);
      if (root.sourceCounts[def.id] !== undefined) {
        copy.count = root.sourceCounts[def.id];
      }
      output.push(copy);
    }
    return output;
  }

  function _sourceDef(id) {
    const defs = root._sourceDefs();
    for (let index = 0; index < defs.length; index++) {
      if (defs[index].id === id) {
        return defs[index];
      }
    }
    return null;
  }

  function _setSourceCount(sourceId, count) {
    const next = Object.assign({}, root.sourceCounts);
    next[sourceId] = count;
    root.sourceCounts = next;
  }

  function _defaultDeckFilters(sourceId) {
    switch (sourceId) {
    case "unsplash":
      return {
        "order_by": "relevant",
        "orientation": "",
        "color": "",
        "content_filter": "high"
      };
    case "pexels":
      return {
        "orientation": "",
        "size": "",
        "color": ""
      };
    case "youtube":
      return {
        "max_duration": 0
      };
    case "steam":
      return {
        "days": 7
      };
    default:
      return {};
    }
  }

  function _syncSearchInput() {
    if (!searchInput) {
      return;
    }
    const query = root.queryBySource[root.currentSourceId];
    searchInput.text = query !== undefined && query !== null ? String(query) : "";
  }

  function selectSource(sourceId) {
    root._activateSource(sourceId, false);
  }

  function _activateSource(sourceId, allowUnavailable) {
    const source = root._sourceDef(sourceId);
    if (!source || (!source.available && !allowUnavailable)) {
      return;
    }
    if (sourceId === root.currentSourceId) {
      if (galleryGrid) {
        galleryGrid.forceActiveFocus();
      }
      return;
    }
    root.previewItem = null;
    root.previewPath = "";
    root.previewToken++;
    root.currentSourceId = sourceId;
    root.results = [];
    root.errorMessage = "";
    root.credentialError = false;
    root.loading = false;
    root.loadingMore = false;
    root.currentPage = 1;
    root.lastPage = 0;
    root.activeRequestSource = "";
    root.requestSeq++;
    root._syncSearchInput();
    root.runSearch(1, false, false);
  }

  function _applyInitialSource() {
    const requested = String(root.initialSourceId || "wallhaven");
    const source = root._sourceDef(requested);
    if (!source) {
      return;
    }
    root.currentSourceId = source.id;
    root.results = [];
    root.errorMessage = "";
    root.credentialError = false;
    root.loading = false;
    root.loadingMore = false;
    root.currentPage = 1;
    root.lastPage = 0;
    root.activeRequestSource = "";
    root.requestSeq++;
    root.previewItem = null;
    root.previewPath = "";
    root.previewToken++;
    gridModel.clear();
    if (galleryGrid) {
      galleryGrid.currentIndex = -1;
    }
  }

  // -------------------------------------------------------------------
  // Local sources (library + favorites)
  // -------------------------------------------------------------------
  function _isLocalSource(sourceId) {
    return sourceId === "library" || sourceId === "favorites";
  }

  function _libraryPaths() {
    const names = [];
    if (root.screenName !== "") {
      names.push(root.screenName);
    } else {
      const screens = Quickshell.screens || [];
      for (let index = 0; index < screens.length; index++) {
        if (screens[index] && screens[index].name) {
          names.push(screens[index].name);
        }
      }
    }
    const seen = {};
    const paths = [];
    for (let nameIndex = 0; nameIndex < names.length; nameIndex++) {
      const list = WallpaperService.getWallpapersList(names[nameIndex]) || [];
      for (let index = 0; index < list.length; index++) {
        const path = String(list[index] || "");
        if (path === "" || seen[path]) {
          continue;
        }
        seen[path] = true;
        paths.push(path);
      }
    }
    return paths;
  }

  function _favoritePaths() {
    const seen = {};
    const paths = [];
    const entries = Array.from(Settings.data.wallpaper.favorites || []);
    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index];
      const path = typeof entry === "string" ? entry : String(entry && entry.path ? entry.path : "");
      if (path === "" || seen[path]) {
        continue;
      }
      seen[path] = true;
      paths.push(path);
    }
    return paths;
  }

  function _localEntries(sourceId) {
    const paths = sourceId === "favorites" ? root._favoritePaths() : root._libraryPaths();
    const query = String(root.queryBySource[sourceId] || "").trim().toLowerCase();
    const out = [];
    for (let index = 0; index < paths.length; index++) {
      const path = paths[index];
      const name = String(path).split("/").pop() || path;
      if (query !== "" && name.toLowerCase().indexOf(query) === -1 && path.toLowerCase().indexOf(query) === -1) {
        continue;
      }
      out.push({
                 "path": path,
                 "name": name
               });
    }
    return out;
  }

  function _refreshLocalCounts() {
    root._setSourceCount("library", root._localEntries("library").length);
    root._setSourceCount("favorites", root._localEntries("favorites").length);
  }

  function _handleLocalDataChanged() {
    if (root._destroyed) {
      return;
    }
    root._refreshLocalCounts();
    if (!root._isLocalSource(root.currentSourceId)) {
      return;
    }
    if (root.previewItem !== null) {
      root._localRefreshPending = true;
      return;
    }
    root.runSearch(1, false, false);
  }

  function _runLocalSearch(sourceId, page, append) {
    const all = root._localEntries(sourceId);
    const total = all.length;
    const lastPage = Math.max(1, Math.ceil(total / root.localPageSize));
    const safePage = Math.max(1, Math.min(Number(page) || 1, lastPage));
    const slice = all.slice((safePage - 1) * root.localPageSize, safePage * root.localPageSize);
    root._finishList(sourceId, safePage, append === true, slice, {
      "current_page": safePage,
      "last_page": lastPage
    });
    root._setSourceCount(sourceId, total);
  }

  function submitSearch() {
    const sourceId = root.currentSourceId;
    const query = (searchInput.text || "").trim();
    const nextQueries = Object.assign({}, root.queryBySource);
    nextQueries[sourceId] = query;
    root.queryBySource = nextQueries;
    if (sourceId === "wallhaven") {
      Settings.data.wallpaper.wallhavenQuery = query;
    }
    root.runSearch(1, false, false);
  }

  function runSearch(page, append, force) {
    const sourceId = root.currentSourceId;
    const source = root._sourceDef(sourceId);
    if (!source || (!source.available && source.kind !== "deck")) {
      return;
    }
    const normalizedPage = Math.max(1, Number(page) || 1);
    const seq = ++root.requestSeq;
    root.activeRequestSource = sourceId;
    root.activeRequestPage = normalizedPage;
    root.pendingAppend = append === true;
    root.loading = true;
    root.loadingMore = append === true;
    root.errorMessage = "";
    root.credentialError = false;
    if (!append) {
      root.results = [];
      root.currentPage = 1;
      root.lastPage = 0;
      root.previewItem = null;
      root.previewPath = "";
      root.previewToken++;
      gridModel.clear();
      if (galleryGrid) {
        galleryGrid.currentIndex = -1;
      }
    }

    const query = root.queryBySource[sourceId] || "";
    if (root._isLocalSource(sourceId)) {
      root._runLocalSearch(sourceId, normalizedPage, append === true);
      return;
    }
    if (sourceId === "wallhaven") {
      WallhavenService.syncFromSettings();
      WallhavenService.atmost = root.wallhavenFilters.atmost || "";
      WallhavenService.search(query, normalizedPage, force === true);
      return;
    }
    if (sourceId === "moewalls") {
      MoeWallsService.search(query, normalizedPage);
      return;
    }
    if (sourceId === "motionbgs") {
      MotionBgsService.search(query, normalizedPage);
      return;
    }
    if (!root.deckAvailable) {
      root.loading = false;
      root.loadingMore = false;
      root.activeRequestSource = "";
      root.errorMessage = root.t("wallpaper.x-explore.deck-unavailable", "Deck indisponível.");
      return;
    }
    const params = root._deckListParams(sourceId, query, normalizedPage, seq);
    if (typeof XWallpaperService === "undefined") {
      root.loading = false;
      root.loadingMore = false;
      root.activeRequestSource = "";
      root.errorMessage = root.t("wallpaper.x-explore.deck-unavailable", "Deck indisponível.");
      return;
    }
    XWallpaperService.request("source.list", params, function (result, error) {
      root._handleDeckList(seq, sourceId, normalizedPage, append === true, result, error);
    });
  }

  function _deckListParams(sourceId, query, page, generation) {
    const filters = root.deckFilters[sourceId] || {};
    const params = {
      "source": sourceId,
      "query": query || "",
      "page": page,
      "generation": generation
    };
    if (sourceId === "unsplash") {
      params.order_by = filters.order_by || "relevant";
      params.orientation = filters.orientation || "";
      params.color = filters.color || "";
      params.content_filter = filters.content_filter || "high";
    } else if (sourceId === "pexels") {
      params.orientation = filters.orientation || "";
      params.size = filters.size || "";
      params.color = filters.color || "";
    } else if (sourceId === "youtube") {
      params.max_duration = Number(filters.max_duration) || 0;
    } else if (sourceId === "steam") {
      params.days = Number(filters.days) || 7;
    }
    return params;
  }

  function loadMore() {
    if (!root.hasMore) {
      return;
    }
    const nextPage = root.currentPage + 1;
    if (root.lastPage > 0 && nextPage > root.lastPage) {
      return;
    }
    root.runSearch(nextPage, true, false);
  }

  function retrySearch() {
    if (root._isLocalSource(root.currentSourceId)) {
      root.runSearch(1, false, false);
      return;
    }
    root.runSearch(root.results.length > 0 ? root.currentPage : 1, false, true);
  }

  function applyFilter(key, value) {
    if (root.currentSourceId === "wallhaven") {
      const next = Object.assign({}, root.wallhavenFilters);
      if (key === "atleast" || key === "resolutions") {
        if (value === "") {
          next.atleast = "";
          next.resolutions = "";
          Settings.data.wallpaper.wallhavenResolutionWidth = "";
          Settings.data.wallpaper.wallhavenResolutionHeight = "";
          Settings.data.wallpaper.wallhavenResolutionMode = key === "atleast" ? "atleast" : "exact";
        } else {
          const parts = String(value).split("x");
          next.atleast = key === "atleast" ? String(value) : "";
          next.resolutions = key === "resolutions" ? String(value) : "";
          Settings.data.wallpaper.wallhavenResolutionMode = key === "atleast" ? "atleast" : "exact";
          Settings.data.wallpaper.wallhavenResolutionWidth = parts[0] || "";
          Settings.data.wallpaper.wallhavenResolutionHeight = parts[1] || "";
        }
      } else {
        next[key] = value;
        switch (key) {
        case "categories":
          Settings.data.wallpaper.wallhavenCategories = value;
          break;
        case "purity":
          Settings.data.wallpaper.wallhavenPurity = value;
          break;
        case "sorting":
          Settings.data.wallpaper.wallhavenSorting = value;
          break;
        case "order":
          Settings.data.wallpaper.wallhavenOrder = value;
          break;
        case "topRange":
          Settings.data.wallpaper.wallhavenTopRange = value;
          break;
        case "ratios":
          Settings.data.wallpaper.wallhavenRatios = value;
          break;
        case "colors":
          Settings.data.wallpaper.wallhavenColors = value;
          break;
        default:
          break;
        }
      }
      root.wallhavenFilters = next;
      root.runSearch(1, false, false);
      return;
    }
    const sourceId = root.currentSourceId;
    const current = root.deckFilters[sourceId] || {};
    const nextFilters = Object.assign({}, current);
    nextFilters[key] = value;
    const allFilters = Object.assign({}, root.deckFilters);
    allFilters[sourceId] = nextFilters;
    root.deckFilters = allFilters;
    root.runSearch(1, false, false);
  }

  function resetFilters() {
    if (root.currentSourceId === "wallhaven") {
      Settings.data.wallpaper.wallhavenCategories = "111";
      Settings.data.wallpaper.wallhavenPurity = "100";
      Settings.data.wallpaper.wallhavenSorting = "relevance";
      Settings.data.wallpaper.wallhavenOrder = "desc";
      Settings.data.wallpaper.wallhavenTopRange = "1M";
      Settings.data.wallpaper.wallhavenRatios = "";
      Settings.data.wallpaper.wallhavenColors = "";
      Settings.data.wallpaper.wallhavenResolutionMode = "atleast";
      Settings.data.wallpaper.wallhavenResolutionWidth = "";
      Settings.data.wallpaper.wallhavenResolutionHeight = "";
      root.wallhavenFilters = {
        "categories": "111",
        "purity": "100",
        "sorting": "relevance",
        "order": "desc",
        "topRange": "1M",
        "atleast": "",
        "resolutions": "",
        "ratios": "",
        "colors": "",
        "atmost": ""
      };
      root.runSearch(1, false, false);
      return;
    }
    const sourceId = root.currentSourceId;
    const allFilters = Object.assign({}, root.deckFilters);
    allFilters[sourceId] = root._defaultDeckFilters(sourceId);
    root.deckFilters = allFilters;
    root.runSearch(1, false, false);
  }

  // -------------------------------------------------------------------
  // Result normalization
  // -------------------------------------------------------------------
  function _normalizeList(items, sourceId) {
    const output = [];
    const list = items || [];
    for (let index = 0; index < list.length; index++) {
      const raw = list[index];
      if (!raw) {
        continue;
      }
      let item = null;
      if (sourceId === "wallhaven") {
        const id = raw.id !== undefined && raw.id !== null ? String(raw.id) : "";
        if (id === "") {
          continue;
        }
        item = {
          "key": "wallhaven:" + id,
          "sourceId": "wallhaven",
          "kind": "wallhaven",
          "id": id,
          "title": id,
          "thumb": WallhavenService.getThumbnailUrl(raw, "large"),
          "preview": WallhavenService.getThumbnailUrl(raw, "original"),
          "fullUrl": WallhavenService.getWallpaperUrl(raw),
          "media": "image",
          "videoUrl": "",
          "resolution": raw.resolution || "",
          "fileSize": Number(raw.file_size) || 0,
          "attribution": "",
          "attributionUrl": raw.url || "",
          "trackUrl": "",
          "raw": raw,
          "downloaded": raw.downloaded === true
        };
      } else if (sourceId === "moewalls" || sourceId === "motionbgs") {
        const id = raw.id !== undefined && raw.id !== null ? String(raw.id) : "";
        if (id === "") {
          continue;
        }
        item = {
          "key": sourceId + ":" + id,
          "sourceId": sourceId,
          "kind": "video",
          "id": id,
          "title": String(raw.name || id),
          "thumb": raw.thumb || "",
          "preview": raw.thumb || "",
          "fullUrl": raw.dl || raw.video || "",
          "media": "video",
          "videoUrl": raw.video || raw.dl || "",
          "resolution": raw.resolution || "",
          "fileSize": 0,
          "attribution": "",
          "attributionUrl": "",
          "trackUrl": "",
          "raw": raw,
          "downloaded": false
        };
      } else if (root._isLocalSource(sourceId)) {
        const path = String(raw.path || raw || "");
        if (path === "") {
          continue;
        }
        const isVideo = /\.(webm|mp4|mkv|mov)$/i.test(path);
        const name = String(raw.name || path.split("/").pop() || path);
        item = {
          "key": sourceId + ":" + path,
          "sourceId": sourceId,
          "kind": "local",
          "id": path,
          "path": path,
          "title": name,
          "thumb": isVideo ? "" : path,
          "preview": isVideo ? "" : root._fileUrl(path),
          "fullUrl": "",
          "media": isVideo ? "video" : "image",
          "videoUrl": isVideo ? root._fileUrl(path) : "",
          "resolution": "",
          "fileSize": 0,
          "attribution": "",
          "attributionUrl": "",
          "trackUrl": "",
          "raw": raw,
          "downloaded": false
        };
      } else {
        const id = raw.id !== undefined && raw.id !== null ? String(raw.id) : "";
        if (id === "") {
          continue;
        }
        const fullUrl = String(raw.full_url || "");
        const thumbUrl = String(raw.thumb_url || "");
        const media = (sourceId === "youtube" || sourceId === "steam") ? "video" : "image";
        const previewUrl = (sourceId === "youtube" || sourceId === "steam") ? (thumbUrl !== "" ? thumbUrl : fullUrl) : (fullUrl !== "" ? fullUrl : thumbUrl);
        item = {
          "key": sourceId + ":" + id,
          "sourceId": sourceId,
          "kind": "deck",
          "id": id,
          "title": String(raw.title || id),
          "thumb": thumbUrl,
          "preview": previewUrl,
          "fullUrl": fullUrl,
          "media": media,
          "videoUrl": "",
          "resolution": String(raw.resolution || ""),
          "fileSize": Number(raw.file_size) || 0,
          "attribution": String(raw.attribution || ""),
          "attributionUrl": String(raw.attribution_url || ""),
          "trackUrl": String(raw.track_url || ""),
          "raw": raw,
          "downloaded": raw.downloaded === true
        };
      }
      output.push(item);
    }
    return output;
  }

  function _addedItems(existing, incoming) {
    const seen = {};
    for (let index = 0; index < existing.length; index++) {
      if (existing[index] && existing[index].key) {
        seen[existing[index].key] = true;
      }
    }
    const added = [];
    for (let index = 0; index < incoming.length; index++) {
      const item = incoming[index];
      if (item && item.key && !seen[item.key]) {
        seen[item.key] = true;
        added.push(item);
      }
    }
    return added;
  }

  function _rowFor(item) {
    return {
      "key": item.key,
      "sourceId": item.sourceId,
      "kind": item.kind,
      "id": item.id,
      "path": item.path || "",
      "title": item.title,
      "thumb": item.thumb,
      "media": item.media,
      "downloaded": item.downloaded
    };
  }

  function _appendGridItems(items, replace) {
    if (replace) {
      gridModel.clear();
    }
    for (let index = 0; index < items.length; index++) {
      gridModel.append({
        "entry": root._rowFor(items[index])
      });
    }
    if (replace) {
      if (galleryGrid) {
        galleryGrid.currentIndex = -1;
      }
      Qt.callLater(() => {
        if (galleryGrid) {
          galleryGrid.positionViewAtBeginning();
        }
      });
    }
  }

  function _finishList(sourceId, page, append, list, meta) {
    const normalized = root._normalizeList(list, sourceId);
    const added = append ? root._addedItems(root.results, normalized) : normalized;
    root.results = append ? root.results.concat(added) : normalized;
    root._appendGridItems(added, !append);
    const metaLast = Number(meta && meta.last_page);
    if (append && normalized.length === 0) {
      root.currentPage = Math.max(1, page - 1);
      root.lastPage = root.currentPage;
    } else {
      root.currentPage = Number(meta && meta.current_page) || page;
      root.lastPage = metaLast > 0 ? metaLast : 0;
    }
    root._setSourceCount(sourceId, root.results.length);
    root.loading = false;
    root.loadingMore = false;
    root.activeRequestSource = "";
    root.pendingAppend = false;
  }

  function _handleWallhavenCompleted(list, meta) {
    if (root.activeRequestSource !== "wallhaven") {
      return;
    }
    root._finishList("wallhaven", root.activeRequestPage, root.pendingAppend, list, meta || {});
  }

  function _handleVideoCompleted(sourceId, list, pageSize) {
    if (root.activeRequestSource !== sourceId) {
      return;
    }
    const page = root.activeRequestPage;
    const append = root.pendingAppend;
    const items = list || [];
    const normalized = root._normalizeList(items, sourceId);
    const added = append ? root._addedItems(root.results, normalized) : normalized;
    root.results = append ? root.results.concat(added) : normalized;
    root._appendGridItems(added, !append);
    if (append && items.length === 0) {
      root.currentPage = Math.max(1, page - 1);
      root.lastPage = root.currentPage;
    } else {
      root.currentPage = page;
      root.lastPage = items.length < pageSize ? page : 0;
    }
    root._setSourceCount(sourceId, root.results.length);
    root.loading = false;
    root.loadingMore = false;
    root.activeRequestSource = "";
    root.pendingAppend = false;
  }

  function _handleDeckList(seq, sourceId, page, append, result, error) {
    if (seq !== root.requestSeq || root.activeRequestSource !== sourceId) {
      return;
    }
    if (error && error !== "") {
      root._handleFailure(sourceId, error);
      return;
    }
    const payload = result || {};
    let list = [];
    if (Array.isArray(payload.results)) {
      list = payload.results;
    } else if (Array.isArray(payload.data)) {
      list = payload.data;
    }
    root._finishList(sourceId, page, append, list, {
      "total": 0,
      "current_page": Number(payload.current_page) || page,
      "last_page": Number(payload.last_page) || page
    });
  }

  function _handleFailure(sourceId, error) {
    if (root.activeRequestSource !== sourceId) {
      return;
    }
    const append = root.pendingAppend;
    const message = error && String(error).length > 0 ? String(error) : root.t("wallpaper.x-explore.error-generic", "Falha ao carregar resultados.");
    root.loading = false;
    root.loadingMore = false;
    root.activeRequestSource = "";
    root.pendingAppend = false;
    if (append && root.results.length > 0) {
      root.lastPage = Math.max(1, root.currentPage);
      ToastService.showError(root.sourceLabel, message);
      return;
    }
    root.errorMessage = message;
    root.credentialError = root._looksCredential(message);
  }

  function _looksCredential(error) {
    const text = String(error || "").toLowerCase();
    return /api.?key|access.?key|token|credential|not configured|unauthorized|forbidden|401|403/.test(text);
  }

  Connections {
    target: WallhavenService
    function onSearchCompleted(list, meta) {
      root._handleWallhavenCompleted(list, meta);
    }
    function onSearchFailed(error) {
      root._handleFailure("wallhaven", error);
    }
  }

  Connections {
    target: MoeWallsService
    function onSearchCompleted(list) {
      root._handleVideoCompleted("moewalls", list, MoeWallsService.pageSize || 24);
    }
    function onSearchFailed(error) {
      root._handleFailure("moewalls", error);
    }
  }

  Connections {
    target: MotionBgsService
    function onSearchCompleted(list) {
      root._handleVideoCompleted("motionbgs", list, MotionBgsService.pageSize || 24);
    }
    function onSearchFailed(error) {
      root._handleFailure("motionbgs", error);
    }
  }

  Connections {
    target: WallpaperService
    function onWallpaperConfirmed(screenName, path) {
      root._handleWallpaperConfirmed(String(screenName || ""), String(path || ""));
    }
    function onWallpaperApplyFailed(screenName, path, error) {
      root._handleWallpaperApplyFailed(String(screenName || ""), String(path || ""), String(error || ""));
    }
    function onWallpaperListChanged(screenName, count) {
      root._handleLocalDataChanged();
    }
  }

  function thumbFor(item) {
    if (!item) {
      return "";
    }
    return item.thumb || item.preview || item.fullUrl || "";
  }

  function isBusyFor(item) {
    if (!item) {
      return false;
    }
    if (root.downloadBusy && root.downloadItemKey === item.key) {
      return true;
    }
    return item.sourceId === "wallhaven" && WallhavenService.isDownloading(item.id);
  }

  function isDownloaded(item) {
    if (!item) {
      return false;
    }
    return item.downloaded === true || root.downloadedKeys[item.key] === true;
  }

  // -------------------------------------------------------------------
  // Preview / download / apply
  // -------------------------------------------------------------------
  function openPreview(item) {
    if (!item) {
      return;
    }
    item = root._lookupItem(item);
    root.previewItem = item;
    root.previewSourceLabel = root.sourceLabelFor(item.sourceId);
    root.previewPath = "";
    root.downloadStatus = "";
    root.downloadError = "";
    const token = ++root.previewToken;
    if (item.kind === "deck" && root.deckAvailable) {
      XWallpaperService.request("source.preview", {
        "source": item.sourceId,
        "id": item.id,
        "full_url": item.fullUrl || ""
      }, function (result, error) {
        if (token !== root.previewToken) {
          return;
        }
        if (error && error !== "") {
          return;
        }
        if (result && result.path) {
          root.previewPath = root._fileUrl(String(result.path));
        }
      });
    }
  }

  function closePreview() {
    root.previewItem = null;
    root.previewPath = "";
    root.previewToken++;
    root.downloadStatus = "";
    root.downloadError = "";
    if (galleryGrid) {
      galleryGrid.forceActiveFocus();
    }
    if (root._localRefreshPending && root._isLocalSource(root.currentSourceId)) {
      root._localRefreshPending = false;
      root.runSearch(1, false, false);
    }
  }

  function _fileUrl(path) {
    if (path.indexOf("file://") === 0) {
      return path;
    }
    return "file://" + encodeURI(path);
  }

  function sourceLabelFor(sourceId) {
    const source = root._sourceDef(sourceId);
    return source ? source.label : sourceId;
  }

  function _lookupItem(item) {
    if (!item) {
      return item;
    }
    for (let index = 0; index < root.results.length; index++) {
      if (root.results[index].key === item.key) {
        return root.results[index];
      }
    }
    return item;
  }

  function downloadCurrent(apply) {
    if (!root.previewItem || root.downloadBusy) {
      return;
    }
    const item = root._lookupItem(root.previewItem);
    const key = item.key;
    const screenArg = root.screenName === "" ? undefined : root.screenName;
    const appearance = WallpaperService.wallpaperSelectionAppearance;
    const applyTicket = apply ? WallpaperService.beginApplyIntent(screenArg) : null;
    const token = ++root.downloadToken;
    root.downloadBusy = true;
    root.downloadItemKey = key;
    root.downloadStatus = item.kind === "local"
        ? root.t("wallpaper.x-explore.applying", "Aplicando...")
        : root.t("wallpaper.x-explore.downloading", "Baixando...");
    root.downloadError = "";

    root.resolveDownload(item, function (success, path, error) {
      if (token !== root.downloadToken) {
        return;
      }
      const samePreview = root.previewItem !== null && root.previewItem.key === key;
      if (!success) {
        root.downloadBusy = false;
        root.downloadItemKey = "";
        if (samePreview) {
          root.downloadStatus = "";
          root.downloadError = error || root.t("wallpaper.x-explore.download-failed", "Falha no download.");
        }
        ToastService.showError(item.sourceId === "wallhaven" ? "Wallhaven" : root.sourceLabelFor(item.sourceId), error || root.t("wallpaper.x-explore.download-failed", "Falha no download."));
        return;
      }
      if (!apply) {
        root.downloadBusy = false;
        root.downloadItemKey = "";
        if (item.kind !== "local") {
          root._markDownloaded(item);
        }
        if (samePreview) {
          root.downloadStatus = root.t("wallpaper.x-explore.downloaded", "Baixado");
        }
        ToastService.showNotice(root.sourceLabelFor(item.sourceId), root.t("wallpaper.x-explore.downloaded-toast", "Wallpaper baixado."), "check", 3000);
        return;
      }
      if (applyTicket !== null && !WallpaperService.isApplyIntentCurrent(applyTicket)) {
        root.downloadBusy = false;
        root.downloadItemKey = "";
        return;
      }
      if (item.sourceId === "steam" && item.kind === "deck") {
        root._applySteamItem(item, applyTicket, key, token);
        return;
      }
      const pending = root._beginPendingApply(item, key, token, path, applyTicket, false);
      try {
        WallpaperService.changeWallpaper(path, screenArg, appearance);
      } catch (applyError) {
        root._resolvePendingApply(pending, root.t("wallpaper.x-explore.apply-failed", "Não foi possível aplicar o wallpaper."));
        return;
      }
      if (root.pendingApply === pending) {
        // changeWallpaper() advances the apply intent generation; hold a
        // fresh ticket so a later pick supersedes this confirmation wait.
        pending.ticket = WallpaperService.beginApplyIntent(screenArg);
        root._scheduleApplyNoopCheck(pending);
      }
    });
  }

  function _beginPendingApply(item, key, token, path, ticket, steam) {
    const pending = {
      "id": ++root.applySeq,
      "token": token,
      "item": item,
      "itemKey": key,
      "path": path || "",
      "screenName": root.screenName,
      "ticket": ticket,
      "steam": steam === true
    };
    root.pendingApply = pending;
    return pending;
  }

  function _resolvePendingApply(pending, error) {
    if (!pending || root.pendingApply !== pending) {
      return;
    }
    root.pendingApply = null;
    if (root._destroyed || pending.token !== root.downloadToken) {
      return;
    }
    if (error && error !== "") {
      root.downloadBusy = false;
      root.downloadItemKey = "";
      const samePreview = root.previewItem !== null && root.previewItem.key === pending.itemKey;
      if (samePreview) {
        root.downloadStatus = "";
        root.downloadError = String(error);
      }
      ToastService.showError(root.sourceLabelFor(pending.item.sourceId), String(error));
      return;
    }
    root._finishApplied(pending.item, pending.itemKey, pending.token);
  }

  function _cancelPendingApply(pending) {
    if (!pending || root.pendingApply !== pending) {
      return;
    }
    root.pendingApply = null;
    if (root._destroyed || pending.token !== root.downloadToken) {
      return;
    }
    root.downloadBusy = false;
    root.downloadItemKey = "";
    if (root.previewItem !== null && root.previewItem.key === pending.itemKey) {
      root.downloadStatus = "";
      root.downloadError = "";
    }
  }

  function _localPath(path) {
    if (!path || typeof path !== "string") {
      return "";
    }
    if (path.indexOf("file://") === 0) {
      try {
        return decodeURIComponent(path.substring(7));
      } catch (e) {
        return path.substring(7);
      }
    }
    return path;
  }

  function _samePath(a, b) {
    const left = root._localPath(a);
    return left !== "" && left === root._localPath(b);
  }

  function _matchesPendingTarget(pending, screenName) {
    return pending.screenName === "" || pending.screenName === screenName;
  }

  function _handleWallpaperConfirmed(screenName, path) {
    const pending = root.pendingApply;
    if (root._destroyed || !pending || pending.steam) {
      return;
    }
    if (!root._matchesPendingTarget(pending, screenName) || !root._samePath(pending.path, path)) {
      return;
    }
    root._resolvePendingApply(pending, "");
  }

  function _handleWallpaperApplyFailed(screenName, path, error) {
    const pending = root.pendingApply;
    if (root._destroyed || !pending || pending.steam) {
      return;
    }
    if (!root._matchesPendingTarget(pending, screenName) || !root._samePath(pending.path, path)) {
      return;
    }
    root._resolvePendingApply(pending, error || root.t("wallpaper.x-explore.apply-failed", "Não foi possível aplicar o wallpaper."));
  }

  function _targetScreens() {
    if (root.screenName !== "") {
      return [root.screenName];
    }
    const names = [];
    const screens = Quickshell.screens || [];
    for (let index = 0; index < screens.length; index++) {
      if (screens[index] && screens[index].name) {
        names.push(screens[index].name);
      }
    }
    return names;
  }

  // changeWallpaper() emits no confirmation when the native renderer already
  // holds the requested path (or the Deck path is not involved). Confirm that
  // already-current state on the next tick, but never bypass pending Deck ops.
  function _scheduleApplyNoopCheck(pending) {
    Qt.callLater(function () {
      if (root._destroyed || root.pendingApply !== pending || pending.steam) {
        return;
      }
      const screens = root._targetScreens();
      if (screens.length === 0) {
        return;
      }
      for (let index = 0; index < screens.length; index++) {
        if (WallpaperService.isDeckPending(screens[index])) {
          return;
        }
      }
      for (let index = 0; index < screens.length; index++) {
        if (!root._samePath(WallpaperService.getWallpaper(screens[index]), pending.path)) {
          return;
        }
      }
      root._resolvePendingApply(pending, "");
    });
  }

  function _applySteamItem(item, applyTicket, key, token) {
    if (!root.deckAvailable || typeof XWallpaperService === "undefined") {
      const message = root.t("wallpaper.x-explore.deck-unavailable", "Deck indisponível.");
      root.downloadBusy = false;
      root.downloadItemKey = "";
      const samePreview = root.previewItem !== null && root.previewItem.key === key;
      if (samePreview) {
        root.downloadStatus = "";
        root.downloadError = message;
      }
      ToastService.showError(root.sourceLabelFor(item.sourceId), message);
      return;
    }
    const pending = root._beginPendingApply(item, key, token, "", applyTicket, true);
    XWallpaperService.apply({
      "type": "we",
      "we_id": item.id,
      "output": root.screenName === "" ? "*" : root.screenName,
      "notify": true
    }, function (result, error) {
      if (root._destroyed || root.pendingApply !== pending) {
        return;
      }
      if (error && error !== "") {
        if (String(error).indexOf("superseded") >= 0) {
          root._cancelPendingApply(pending);
          return;
        }
        root._resolvePendingApply(pending, String(error));
        return;
      }
      if (pending.ticket !== null && !WallpaperService.isApplyIntentCurrent(pending.ticket)) {
        root._cancelPendingApply(pending);
        return;
      }
      root._resolvePendingApply(pending, "");
    });
  }

  function _finishApplied(item, key, token) {
    if (token !== root.downloadToken) {
      return;
    }
    root.downloadBusy = false;
    root.downloadItemKey = "";
    if (item.kind !== "local") {
      root._markDownloaded(item);
    }
    const samePreview = root.previewItem !== null && root.previewItem.key === key;
    if (samePreview) {
      root.previewItem = null;
      root.previewPath = "";
      root.previewToken++;
      root.downloadStatus = "";
      root.downloadError = "";
      if (galleryGrid) {
        galleryGrid.forceActiveFocus();
      }
    }
    ToastService.showNotice(root.sourceLabelFor(item.sourceId), root.t("wallpaper.x-explore.applied-toast", "Wallpaper aplicado."), "check", 3000);
  }

  function _markDownloaded(item) {
    const next = Object.assign({}, root.downloadedKeys);
    next[item.key] = true;
    root.downloadedKeys = next;
  }

  function resolveDownload(item, callback) {
    if (item.kind === "local" || root._isLocalSource(item.sourceId)) {
      const path = String(item.path || item.id || "");
      callback(path !== "", path, path === "" ? root.t("wallpaper.x-explore.download-failed", "Falha no download.") : "");
      return;
    }
    if (item.sourceId === "wallhaven") {
      WallhavenService.downloadWallpaper(item.raw, function (success, localPath) {
        callback(success === true && localPath !== "", localPath || "", success ? "" : I18n.tr("wallpaper.wallhaven.download-failed"));
      });
      return;
    }
    if (item.sourceId === "moewalls") {
      MoeWallsService.downloadVideo(item.raw, function (path, error) {
        const ok = path !== undefined && path !== null && path !== "";
        callback(ok, path || "", ok ? "" : (error || I18n.tr("wallpaper.live-video.download-failed")));
      });
      return;
    }
    if (item.sourceId === "motionbgs") {
      MotionBgsService.downloadVideo(item.raw, function (path, error) {
        const ok = path !== undefined && path !== null && path !== "";
        callback(ok, path || "", ok ? "" : (error || I18n.tr("wallpaper.motionbgs.download-failed")));
      });
      return;
    }
    if (item.kind === "deck" && root.deckAvailable) {
      root._downloadDeckSource(item, callback);
      return;
    }
    callback(false, "", root.t("wallpaper.x-explore.download-failed", "Falha no download."));
  }

  ListModel {
    id: gridModel
    dynamicRoles: true
  }

  Timer {
    id: deckPollTimer
    interval: 1200
    repeat: false
    property var pending: null
    onTriggered: {
      const next = pending;
      pending = null;
      if (next) {
        next();
      }
    }
  }

  Timer {
    id: applyWatchTimer
    interval: 120
    repeat: true
    running: root.pendingApply !== null && !root._destroyed
    onTriggered: {
      const pending = root.pendingApply;
      if (!pending) {
        return;
      }
      if (!WallpaperService.isApplyIntentCurrent(pending.ticket)) {
        root._cancelPendingApply(pending);
      }
    }
  }

  function _downloadDeckSource(item, callback) {
    const sourceId = item.sourceId;
    const id = item.id;
    const fullUrl = item.fullUrl || "";
    const trackUrl = item.trackUrl || "";
    if (id === "" || (sourceId !== "steam" && fullUrl === "")) {
      callback(false, "", root.t("wallpaper.x-explore.download-failed", "Falha no download."));
      return;
    }
    const deadline = Date.now() + 180000;
    let startedCount = 0;
    let finished = false;

    function finish(success, path, error) {
      if (finished) {
        return;
      }
      finished = true;
      deckPollTimer.stop();
      deckPollTimer.pending = null;
      callback(success, path || "", error || "");
    }

    function tick() {
      if (finished) {
        return;
      }
      if (Date.now() > deadline) {
        finish(false, "", root.t("wallpaper.x-explore.download-timeout", "Tempo esgotado ao baixar."));
        return;
      }
      const params = {
        "source": sourceId,
        "id": id,
        "full_url": fullUrl
      };
      if (trackUrl !== "") {
        params.track_url = trackUrl;
      }
      XWallpaperService.request("source.download", params, function (result, error) {
        if (finished) {
          return;
        }
        if (error && error !== "") {
          finish(false, "", String(error));
          return;
        }
        const payload = result || {};
        const status = String(payload.status || "");
        if (status === "exists") {
          if (sourceId === "steam") {
            finish(true, "", "");
            return;
          }
          const path = String(payload.path || "");
          if (path !== "") {
            finish(true, path, "");
            return;
          }
          finish(false, "", root.t("wallpaper.x-explore.download-failed", "Falha no download."));
          return;
        }
        if (status === "started") {
          startedCount++;
          if (startedCount > 3) {
            finish(false, "", root.t("wallpaper.x-explore.download-failed", "Falha no download."));
            return;
          }
        } else if (status === "done") {
          const donePath = String(payload.path || "");
          if (sourceId === "steam" || donePath !== "") {
            finish(true, donePath, "");
            return;
          }
        } else if (status !== "in_progress") {
          const fallbackPath = String(payload.path || "");
          if (fallbackPath !== "") {
            finish(true, fallbackPath, "");
            return;
          }
          finish(false, "", root.t("wallpaper.x-explore.download-failed", "Falha no download."));
          return;
        }
        deckPollTimer.pending = tick;
        deckPollTimer.restart();
      });
    }
    tick();
  }

  // -------------------------------------------------------------------
  // Layout
  // -------------------------------------------------------------------
  onInitialSourceIdChanged: {
    if (!root._ready) {
      return;
    }
    const requested = String(root.initialSourceId || "wallhaven");
    const source = root._sourceDef(requested);
    if (!source) {
      return;
    }
    root._activateSource(source.id, true);
  }

  onDeckAvailableChanged: {
    if (!root._ready) {
      return;
    }
    const source = root._sourceDef(root.currentSourceId);
    if (source && source.kind === "deck") {
      root.runSearch(1, false, false);
    }
  }

  onFavoritesRevChanged: root._handleLocalDataChanged()

  Component.onCompleted: {
    root._ready = true;
    root._refreshLocalCounts();
    root._applyInitialSource();
    root._syncSearchInput();
    if (Style.motionEnabled) {
      entranceAnimation.restart();
    } else {
      root.reveal = 1;
    }
    root.runSearch(1, false, false);
    Qt.callLater(() => {
      if (searchInput && searchInput.inputItem) {
        searchInput.inputItem.forceActiveFocus();
      }
    });
  }

  Component.onDestruction: {
    root._destroyed = true;
    root.pendingApply = null;
    root.requestSeq++;
    root.previewToken++;
    root.downloadToken++;
    applyWatchTimer.stop();
    deckPollTimer.stop();
    deckPollTimer.pending = null;
    WallhavenService.atmost = "";
  }

  Keys.onEscapePressed: event => {
    if (root.previewItem !== null) {
      root.closePreview();
    } else {
      root.closeRequested();
    }
    event.accepted = true;
  }

  // Full opaque surface so the selector behind the overlay never shows through.
  Rectangle {
    anchors.fill: parent
    z: 0
    color: HydraColor.mSurface
  }

  // Input shield: blocks clicks and wheel events from reaching the panel below.
  MouseArea {
    anchors.fill: parent
    z: 1
    acceptedButtons: Qt.AllButtons
    hoverEnabled: true
    preventStealing: true
    onWheel: wheel => {
      wheel.accepted = true;
    }
  }

  ParallelAnimation {
    id: entranceAnimation
    NumberAnimation {
      target: root
      property: "reveal"
      from: 0
      to: 1
      duration: Style.animationSlow
      easing.type: Easing.OutCubic
    }
  }

  ColumnLayout {
    id: mainLayout
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM
    z: 2
    opacity: root.reveal
    transform: Translate {
      y: (1 - root.reveal) * 38 * root.scale
    }

    RowLayout {
      id: headerRow
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(40 * root.scale)
      Layout.minimumHeight: Math.round(40 * root.scale)
      Layout.maximumHeight: Math.round(40 * root.scale)
      spacing: Style.marginM

      Item {
        Layout.preferredWidth: root.railWidth
        Layout.minimumWidth: root.railWidth
        Layout.maximumWidth: root.railWidth
        Layout.fillHeight: true

        NText {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.t("wallpaper.x-explore.title", "Explorar")
          pointSize: Style.fontSizeXL
          font.weight: Style.fontWeightBold
          color: HydraColor.mOnSurface
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NTextInput {
          id: searchInput
          Layout.fillWidth: true
          inputIconName: "search"
          placeholderText: root.searchPlaceholder
          inputHeight: Math.round(38 * root.scale)
          showClearButton: root.currentSearchable
          enabled: root.currentSearchable
          onAccepted: root.submitSearch()
          Keys.onDownPressed: event => {
            if (galleryGrid && galleryGrid.count > 0) {
              if (galleryGrid.currentIndex < 0) {
                galleryGrid.currentIndex = 0;
              }
              galleryGrid.forceActiveFocus();
              event.accepted = true;
            } else {
              event.accepted = false;
            }
          }
        }

        NButton {
          text: root.t("wallpaper.x-explore.search", "Buscar")
          icon: "search"
          fontSize: Style.fontSizeS
          enabled: root.currentSource !== null && root.currentSource.available === true && !root.loading
          backgroundColor: HydraColor.mPrimaryContainer
          textColor: HydraColor.mOnPrimaryContainer
          hoverColor: HydraColor.mPrimary
          textHoverColor: HydraColor.mOnPrimary
          onClicked: root.submitSearch()
        }

        NButton {
          visible: root.sourceHasFilters
          text: root.t("wallpaper.x-explore.filters", "Filtros")
          icon: "filter"
          fontSize: Style.fontSizeS
          backgroundColor: root.filtersVisible ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
          textColor: root.filtersVisible ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
          hoverColor: root.filtersVisible ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHighest
          textHoverColor: root.filtersVisible ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
          onClicked: root.filtersOpen = !root.filtersOpen
        }

        NIconButton {
          icon: "close"
          tooltipText: I18n.tr("common.close")
          baseSize: 36
          colorBg: HydraColor.mSurfaceContainerHigh
          colorBgHover: HydraColor.mSurfaceContainerHighest
          colorFg: HydraColor.mOnSurfaceVariant
          colorFgHover: HydraColor.mOnSurface
          colorBorder: "transparent"
          colorBorderHover: "transparent"
          onClicked: root.closeRequested()
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: Math.max(0, mainLayout.height - headerRow.height - mainLayout.spacing)
      Layout.minimumHeight: 0
      spacing: Style.marginM

      NBox {
        Layout.preferredWidth: root.railWidth
        Layout.minimumWidth: root.railWidth
        Layout.maximumWidth: root.railWidth
        Layout.fillHeight: true
        color: HydraColor.mSurfaceContainerLow
        radius: Style.radiusL
        border.width: Style.borderS
        border.color: Qt.alpha(HydraColor.mOutline, 0.25)

        XSourceRail {
          anchors.fill: parent
          anchors.margins: Style.marginS
          model: root.sources
          currentSourceId: root.currentSourceId
          deckAvailable: root.deckAvailable
          onSourceSelected: sourceId => root.selectSource(sourceId)
        }
      }

      NBox {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 220 * root.scale
        color: HydraColor.mSurfaceContainerLow
        radius: Style.radiusL
        border.width: Style.borderS
        border.color: Qt.alpha(HydraColor.mOutline, 0.25)

        ColumnLayout {
          id: resultsColumn
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginS

          RowLayout {
            id: titleRow
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(44 * root.scale)
            Layout.maximumHeight: Math.round(48 * root.scale)
            Layout.minimumHeight: Math.round(32 * root.scale)
            spacing: Style.marginS

            ColumnLayout {
              Layout.fillWidth: true
              Layout.fillHeight: true
              spacing: 0

              NText {
                Layout.fillWidth: true
                text: root.sourceLabel
                pointSize: Style.fontSizeL
                font.weight: Style.fontWeightBold
                color: HydraColor.mOnSurface
                elide: Text.ElideRight
              }

              NText {
                Layout.fillWidth: true
                text: {
                  const count = root.results.length;
                  const suffix = (root.lastPage <= 0 || root.currentPage < root.lastPage) && count > 0 ? "+" : "";
                  return root.t("wallpaper.x-explore.result-count", "{count} resultados").replace("{count}", String(count) + suffix);
                }
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
                elide: Text.ElideRight
              }
            }

            NBusyIndicator {
              visible: root.loading && root.results.length > 0
              running: visible && Style.motionEnabled
              size: Math.round(20 * root.scale)
              color: HydraColor.mOnSurfaceVariant
            }
          }

          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Math.max(80 * root.scale, parent.height - titleRow.height - resultsColumn.spacing - (footerRow.visible ? footerRow.height + resultsColumn.spacing : 0))
            Layout.minimumHeight: 80 * root.scale
            clip: true

            NGridView {
              id: galleryGrid
              anchors.fill: parent
              visible: root.results.length > 0
              model: gridModel
              interactive: true
              reuseItems: true
              cacheBuffer: Math.round(420 * root.scale)
              boundsBehavior: Flickable.StopAtBounds
              keyNavigationEnabled: true
              keyNavigationWraps: false
              highlightFollowsCurrentItem: false
              currentIndex: -1
              topMargin: 0
              bottomMargin: 0
              leftMargin: 0
              rightMargin: 0
              showGradientMasks: false
              verticalPolicy: ScrollBar.AsNeeded

              readonly property real gutter: Style.marginS
              readonly property real minCardWidth: 176 * root.scale
              readonly property int columns: Math.max(1, Math.floor(availableWidth / (minCardWidth + gutter)))
              cellWidth: Math.max(1, Math.floor(availableWidth / columns))
              cellHeight: Math.max(1, Math.round((cellWidth - gutter) * 9 / 16) + gutter)

              onCurrentIndexChanged: {
                if (currentIndex >= 0 && hasActiveFocus) {
                  positionViewAtIndex(currentIndex, GridView.Contain);
                }
              }

              onKeyPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  if (currentIndex >= 0 && currentIndex < root.results.length) {
                    root.openPreview(root.results[currentIndex]);
                  }
                  event.accepted = true;
                  return;
                }
                if (currentIndex < 0 && (event.key === Qt.Key_Down || event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Left)) {
                  if (count > 0) {
                    currentIndex = 0;
                  }
                  event.accepted = true;
                }
              }

              delegate: XExploreCard {
                id: cardDelegate

                required property var entry
                required property int index

                width: galleryGrid.cellWidth - galleryGrid.gutter
                height: galleryGrid.cellHeight - galleryGrid.gutter
                item: entry
                thumb: root.thumbFor(entry)
                current: index === galleryGrid.currentIndex
                busy: root.isBusyFor(entry)
                downloaded: root.isDownloaded(entry)

                onActivated: {
                  galleryGrid.forceActiveFocus();
                  galleryGrid.currentIndex = index;
                  root.openPreview(cardDelegate.entry);
                }
              }
            }

            // Loading (first page)
            ColumnLayout {
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.margin2L, 420 * root.scale)
              spacing: Style.marginM
              visible: root.loading && root.results.length === 0

              NBusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                running: Style.motionEnabled
                size: Math.round(34 * root.scale)
                color: HydraColor.mPrimary
              }

              NText {
                Layout.fillWidth: true
                text: {
                  if (root.activeRequestSource === "wallhaven" && WallhavenService.retrySeconds > 0) {
                    return I18n.tr("wallpaper.wallhaven.retrying", {
                      "seconds": WallhavenService.retrySeconds
                    });
                  }
                  return root.t("wallpaper.x-explore.loading", "Carregando...");
                }
                pointSize: Style.fontSizeM
                color: HydraColor.mOnSurfaceVariant
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
              }
            }

            // Failure / missing credentials
            ColumnLayout {
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.margin2L, 440 * root.scale)
              spacing: Style.marginM
              visible: !root.loading && root.errorMessage !== "" && root.results.length === 0

              NIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: root.credentialError ? "lock" : "alert-circle"
                pointSize: Style.fontSizeXXL
                color: root.credentialError ? HydraColor.mOnSurfaceVariant : HydraColor.mError
              }

              NText {
                Layout.fillWidth: true
                text: root.errorMessage
                pointSize: Style.fontSizeM
                color: HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
              }

              NButton {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.tr("common.retry")
                icon: "refresh"
                fontSize: Style.fontSizeS
                onClicked: root.retrySearch()
              }
            }

            // Empty results
            ColumnLayout {
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.margin2L, 420 * root.scale)
              spacing: Style.marginM
              visible: !root.loading && root.errorMessage === "" && root.results.length === 0

              NIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: root.currentSearchable ? "photo" : "image"
                pointSize: Style.fontSizeXXL
                color: HydraColor.mOnSurfaceVariant
              }

              NText {
                Layout.fillWidth: true
                text: root.t("wallpaper.x-explore.no-results", "Nenhum wallpaper encontrado.")
                pointSize: Style.fontSizeM
                color: HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
              }

              NButton {
                Layout.alignment: Qt.AlignHCenter
                visible: root.sourceHasFilters
                text: root.t("wallpaper.x-explore.reset", "Redefinir")
                icon: "refresh"
                fontSize: Style.fontSizeS
                onClicked: root.resetFilters()
              }
            }
          }

          RowLayout {
            id: footerRow
            Layout.fillWidth: true
            spacing: Style.marginS
            visible: root.results.length > 0 || root.loading

            NText {
              text: {
                const total = root.lastPage > 0 ? String(root.lastPage) : "…";
                return root.t("wallpaper.x-explore.page-of", "Página {page} de {total}").replace("{page}", String(Math.max(1, root.currentPage))).replace("{total}", total);
              }
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
            }

            NText {
              visible: root.loadingMore
              text: root.t("wallpaper.x-explore.loading", "Carregando...")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
            }

            Item {
              Layout.fillWidth: true
            }

            NButton {
              visible: root.hasMore
              text: root.t("wallpaper.x-explore.load-more", "Carregar mais")
              icon: "chevron-down"
              fontSize: Style.fontSizeS
              enabled: !root.loading && !root.loadingMore
              backgroundColor: HydraColor.mSurfaceContainerHigh
              textColor: HydraColor.mOnSurface
              hoverColor: HydraColor.mSurfaceContainerHighest
              textHoverColor: HydraColor.mOnSurface
              onClicked: root.loadMore()
            }
          }
        }
      }

      NBox {
        Layout.preferredWidth: root.filtersVisible ? root.filterWidth : 0
        Layout.minimumWidth: root.filtersVisible ? root.filterWidth : 0
        Layout.maximumWidth: root.filtersVisible ? root.filterWidth : 0
        Layout.fillHeight: true
        visible: root.filtersVisible
        color: HydraColor.mSurfaceContainerLow
        radius: Style.radiusL
        border.width: Style.borderS
        border.color: Qt.alpha(HydraColor.mOutline, 0.25)

        XFilterPane {
          anchors.fill: parent
          anchors.margins: Style.marginM
          sourceId: root.currentSourceId
          filters: root.currentFilters
          screenResolution: root.screenResolution
          onFilterChanged: (key, value) => root.applyFilter(key, value)
          onResetRequested: root.resetFilters()
          onCloseRequested: root.filtersOpen = false
        }
      }
    }
  }

  XPreviewOverlay {
    anchors.fill: parent
    z: 100
    item: root.previewItem
    sourceLabel: root.previewSourceLabel
    previewPath: root.previewPath
    busy: root.downloadBusy
    statusText: root.downloadStatus
    errorText: root.downloadError
    onCloseRequested: root.closePreview()
    onDownloadRequested: root.downloadCurrent(false)
    onApplyRequested: root.downloadCurrent(true)
  }
}
