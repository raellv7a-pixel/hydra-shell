pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import qs.Services.Power
import qs.Services.System
import "../../Modules/Panels/Settings/Tabs/Umbriel/UmbrielFieldSchema.js" as Schema
import "../../Modules/Panels/Settings/Tabs/Umbriel/UmbrielOutputSchema.js" as OutputSchema

Singleton {
  id: root

  property var searchIndex: []
  property var _staticIndex: []
  property var _studioEntries: []
  property var _studioByLabelKey: ({})
  property var _enCorpus: null
  property var _ptCorpus: null
  property bool _enCorpusRequested: false
  property bool _ptCorpusRequested: false
  property bool _enCorpusDone: false
  property bool _ptCorpusDone: false
  property int studioIndexRevision: 0
  property string studioRevealKey: ""

  FileView {
    id: indexFile
    path: Quickshell.shellDir + "/Assets/settings-search-index.json"
    watchChanges: false
    printErrors: false

    onLoaded: {
      try {
        root._staticIndex = JSON.parse(text());
      } catch (e) {
        root._staticIndex = [];
      }
      root._rebuildSearchIndex();
      root._scheduleStudioRebuild();
    }
  }

  FileView {
    id: enCorpusFile
    path: ""
    watchChanges: false
    printErrors: false

    onLoaded: {
      try {
        root._enCorpus = JSON.parse(text());
      } catch (e) {
        root._enCorpus = {};
      }
      root._enCorpusDone = true;
      root._scheduleStudioRebuild();
    }
    onLoadFailed: function (error) {
      root._enCorpus = root._enCorpus || ({});
      root._enCorpusDone = true;
      root._scheduleStudioRebuild();
    }
  }

  FileView {
    id: ptCorpusFile
    path: ""
    watchChanges: false
    printErrors: false

    onLoaded: {
      try {
        root._ptCorpus = JSON.parse(text());
      } catch (e) {
        root._ptCorpus = {};
      }
      root._ptCorpusDone = true;
      root._scheduleStudioRebuild();
    }
    onLoadFailed: function (error) {
      root._ptCorpus = root._ptCorpus || ({});
      root._ptCorpusDone = true;
      root._scheduleStudioRebuild();
    }
  }

  Timer {
    id: studioRebuildTimer
    interval: 0
    repeat: false
    onTriggered: root._rebuildStudioEntries()
  }

  Connections {
    target: I18n
    function onTranslationsLoaded() {
      root._scheduleStudioRebuild();
    }
    function onLanguageChanged(newLanguage) {
      root._scheduleStudioRebuild();
    }
    function onFallbackTranslationsChanged() {
      root._scheduleStudioRebuild();
    }
  }

  Connections {
    target: UmbrielStudioStore
    function onOptionsChanged() {
      root._scheduleStudioRebuild();
    }
    function onLoadedChanged() {
      root._scheduleStudioRebuild();
    }
  }

  Connections {
    target: CompositorService
    function onIsUmbrielChanged() {
      root._ensureStudioStore();
      root._scheduleStudioRebuild();
    }
  }

  Component.onCompleted: {
    root._ensureStudioStore();
    root._scheduleStudioRebuild();
  }

  readonly property var _roots: ({
                                   "CompositorService": CompositorService,
                                   "Settings": Settings,
                                   "Quickshell": Quickshell,
                                   "IdleService": IdleService,
                                   "SystemStatService": SystemStatService,
                                   "SoundService": SoundService
                                 })

  readonly property var _animationWindowEvents: ({
                                                    "border": true,
                                                    "dim_unfocused": true,
                                                    "dialogs": true,
                                                    "layers": true
                                                  })

  readonly property var _animationWorkspaceEvents: ({
                                                      "workspaces": true,
                                                      "overview": true,
                                                      "scratchpad": true
                                                    })

  function isEntryVisible(entry) {
    if (!entry.visibleWhen || entry.visibleWhen.length === 0)
      return true;
    for (let i = 0; i < entry.visibleWhen.length; i++) {
      if (!_evalCondition(entry.visibleWhen[i]))
        return false;
    }
    return true;
  }

  function studioTargetForKey(key) {
    const labelKey = String(key === undefined || key === null ? "" : key);
    if (labelKey === "")
      return null;
    return root._studioByLabelKey[labelKey] || null;
  }

  function syncStudioHighlight(labelKey) {
    root.studioRevealKey = String(labelKey || "");
  }

  function settingsContentFor(item) {
    let current = item ? item.parent : null;
    while (current) {
      if (typeof current.highlightLabelKey === "string" && typeof current.navigateToResult === "function")
        return current;
      current = current.parent;
    }
    return null;
  }

  function _ensureStudioStore() {
    if (typeof CompositorService === "undefined" || !CompositorService.isUmbriel)
      return;
    if (typeof UmbrielStudioStore === "undefined")
      return;
    if (!UmbrielStudioStore.loaded && !UmbrielStudioStore.busy &&
        (!UmbrielStudioStore.options || UmbrielStudioStore.options.length === 0))
      UmbrielStudioStore.refresh();
  }

  function _scheduleStudioRebuild() {
    studioRebuildTimer.restart();
  }

  function _ensureCorpus() {
    if (!root._enCorpusRequested) {
      root._enCorpusRequested = true;
      enCorpusFile.path = Quickshell.shellDir + "/Assets/Translations/en.json";
    }
    if (!root._ptCorpusRequested) {
      root._ptCorpusRequested = true;
      ptCorpusFile.path = Quickshell.shellDir + "/Assets/Translations/pt.json";
    }
  }

  function _rebuildStudioEntries() {
    if (typeof UmbrielStudioStore === "undefined")
      return;
    const options = UmbrielStudioStore.options || [];
    if (options.length === 0) {
      const hadEntries = root._studioEntries.length > 0 || Object.keys(root._studioByLabelKey).length > 0;
      root._ensureStudioStore();
      if (hadEntries) {
        root._studioEntries = [];
        root._studioByLabelKey = ({});
        root.studioRevealKey = "";
        root.studioIndexRevision += 1;
        root._rebuildSearchIndex();
      }
      return;
    }
    if (!I18n.isLoaded)
      return;
    root._ensureCorpus();
    if (!root._enCorpusDone || !root._ptCorpusDone)
      return;

    const data = root._buildStudioData(options);
    root._studioEntries = data.entries;
    root._studioByLabelKey = data.lookup;
    root._installStudioTranslations(data.translations);
    root.studioIndexRevision += 1;
    root._rebuildSearchIndex();
  }

  function _buildStudioData(options) {
    const entries = [];
    const lookup = ({});
    const translations = ({});
    const seenPaths = ({});

    for (let i = 0; i < options.length; ++i) {
      const option = options[i];
      if (!option || typeof option.path !== "string")
        continue;
      const path = option.path;
      if (seenPaths[path])
        continue;
      if (OutputSchema.EXCLUDED_TYPES.indexOf(option.type) !== -1)
        continue;
      if (path.endsWith("[]") || (path.includes("<name>") && !path.startsWith("output.<name>.")))
        continue;
      const route = root._routeForPath(path);
      if (!route || !route.tabLabel)
        continue;
      seenPaths[path] = true;

      const field = root._fieldTerms(path, route);
      const token = root._stablePathToken(path);
      const labelKey = "panels.umbriel.studioSearch.entries." + token + ".label";
      const descriptionKey = "panels.umbriel.studioSearch.entries." + token + ".search";
      const entry = {
        "labelKey": labelKey,
        "descriptionKey": descriptionKey,
        "widget": "UmbrielFieldEditor",
        "tab": root._tabIndexForLabel(route.tabLabel),
        "tabLabel": route.tabLabel,
        "subTab": route.subTab === undefined ? null : route.subTab,
        "sectionLabel": route.sectionLabel || "",
        "visibleWhen": ["CompositorService.isUmbriel"]
      };
      if (route.subTabLabel)
        entry.subTabLabel = route.subTabLabel;
      if (route.group)
        entry.group = route.group;

      entries.push(entry);
      lookup[labelKey] = { "path": path };
      translations[token] = {
        "label": field.labelText,
        "search": root._buildSearchCorpus(path, field, route, option.format)
      };
    }

    return {
      "entries": entries,
      "lookup": lookup,
      "translations": translations
    };
  }

  function _routeForPath(path) {
    // Only add fields rendered by a schema editor. Curated pages and controls
    // already have static destinations with their actual translated labels.
    const head = path.split(".")[0];
    switch (head) {
    case "animation":
      return root._animationRoute(path);
    case "appearance":
      if (path === "appearance.title_bar.buttons")
        return null;
      if (path.indexOf("appearance.shadow.") === 0 || path.indexOf("appearance.blur.") === 0)
        return root._standaloneRoute("settings.sidebar.effects", "common.appearance");
      return root._standaloneRoute("settings.sidebar.decoration", "common.appearance");
    case "colors":
      if (path === "colors.border" || path.startsWith("colors.border."))
        return null;
      return root._standaloneRoute("settings.sidebar.decoration", "common.appearance");
    case "effects":
      return root._standaloneRoute("settings.sidebar.effects", "common.appearance");
    case "layout":
      if (path === "layout.mode")
        return null;
      return root._standaloneRoute("settings.sidebar.layout", "settings.sidebar.windows");
    case "workspace[]":
      if (!path.startsWith("workspace[].layout.") || path === "workspace[].layout.mode")
        return null;
      return root._standaloneRoute("settings.sidebar.layout", "settings.sidebar.windows");
    case "scratchpad[]":
      if (!path.startsWith("scratchpad[].layout."))
        return null;
      return root._standaloneRoute("settings.sidebar.pads", "settings.sidebar.windows");
    case "window_rule[]":
      return root._standaloneRoute("studio.tab-rules", "settings.sidebar.windows");
    case "layer_rule[]":
      return root._standaloneRoute("settings.sidebar.layers", "panels.umbriel.title");
    case "input":
      return root._inputRoute(path);
    case "general":
      if (path === "general.autostart")
        return null;
      return root._standaloneRoute("panels.umbriel.general.tab", "panels.umbriel.title");
    case "environment":
      return root._standaloneRoute("panels.umbriel.general.tab", "panels.umbriel.title");
    case "output":
      return root._outputRoute(path);
    default:
      return null;
    }
  }

  function _animationRoute(path) {
    let groupKey = "general";
    let subTab = 0;
    let subTabLabel = "settings.sidebar.motion-general";

    if (path.startsWith("animation.beziers.") || path.startsWith("animation.springs."))
      return null;
    if (path.indexOf("animation.windows_drag.") === 0) {
      groupKey = "windows";
      subTab = 2;
      subTabLabel = "settings.sidebar.motion-windows";
    } else {
      const second = path.split(".")[1] || "";
      if (second.indexOf("windows_") === 0 || root._animationWindowEvents[second]) {
        groupKey = "windows";
        subTab = 2;
        subTabLabel = "settings.sidebar.motion-windows";
      } else if (root._animationWorkspaceEvents[second]) {
        groupKey = "workspaces";
        subTab = 3;
        subTabLabel = "settings.sidebar.motion-workspaces";
      }
    }

    return root._groupedRoute("settings.sidebar.animations", "common.appearance",
                              groupKey, subTab, subTabLabel);
  }

  function _inputRoute(path) {
    // X11 access is indexed by its Permissions control, not the cursor page.
    if (path === "input.x11_input_allow" || path.startsWith("input.focus.") ||
        path.startsWith("input.touchpad.gestures.") || path === "input.touchpad.gestures" ||
        path === "input.tablet.map_to_output" || path === "input.touch.map_to_output" ||
        path === "input.device[].name" || /^input\.keyboard\.(layout|variant|model|options)$/.test(path) ||
        path.startsWith("input.mouse.scroll_factor."))
      return null;
    if (path.indexOf("input.keyboard.") === 0)
      return root._standaloneRoute("settings.sidebar.keyboard", "settings.sidebar.input");
    if (path.indexOf("input.mouse.") === 0)
      return root._standaloneRoute("settings.sidebar.mouse", "settings.sidebar.input");
    if (path.indexOf("input.touchpad.") === 0)
      return root._standaloneRoute("settings.sidebar.touchpad", "settings.sidebar.input");
    if (path.indexOf("input.cursor.") === 0)
      return root._standaloneRoute("settings.sidebar.cursor", "settings.sidebar.input");
    if (path.indexOf("input.tablet.") === 0 || path.indexOf("input.touch.") === 0 ||
        path.indexOf("input.device[].") === 0)
      return root._standaloneRoute("settings.sidebar.special", "settings.sidebar.input");
    return root._standaloneRoute("settings.sidebar.cursor", "settings.sidebar.input");
  }

  function _outputRoute(path) {
    const prefix = "output.<name>.";
    if (path.indexOf(prefix) !== 0)
      return null;
    const field = path.slice(prefix.length);
    return OutputSchema.ADVANCED_KEYS.indexOf(field) !== -1 ? root._displayAdvancedRoute() : null;
  }

  function _displayAdvancedRoute() {
    const entries = root._staticIndex || [];
    const displayTab = "panels.display.title";
    for (let i = 0; i < entries.length; ++i) {
      const entry = entries[i];
      if (!entry || entry.tabLabel !== displayTab || !entry.group)
        continue;
      const labelKey = entry.subTabLabel || "";
      if (entry.group === "advanced" || entry.group === "studio" ||
          labelKey === "settings.sidebar.advanced" ||
          labelKey === "panels.umbriel.output-studio.tab-label" ||
          root._mentionsAdvanced(root._lookupActive(labelKey) || root._lookupCorpus(labelKey))) {
        return root._groupedRoute(displayTab, entry.sectionLabel || "settings.sidebar.media",
                                  entry.group, entry.subTab, labelKey);
      }
    }
    for (let i = 0; i < entries.length; ++i) {
      const entry = entries[i];
      if (!entry || !entry.tabLabel || entry.tabLabel === displayTab)
        continue;
      const key = entry.tabLabel;
      if (key.indexOf("display") === -1 && key !== "settings.sidebar.advanced")
        continue;
      if (key.indexOf("advanced") === -1 && key.indexOf("output") === -1 &&
          !root._mentionsAdvanced(root._lookupActive(key) || root._lookupCorpus(key)))
        continue;
      return root._routeFromEntry(entry);
    }
    return null;
  }

  function _standaloneRoute(tabLabel, fallbackSection) {
    return {
      "tabLabel": tabLabel,
      "sectionLabel": root._sectionForTab(tabLabel, fallbackSection),
      "subTab": null,
      "subTabLabel": null,
      "group": ""
    };
  }

  function _groupedRoute(tabLabel, fallbackSection, groupKey, fallbackSubTab, fallbackSubTabLabel) {
    const entries = root._staticIndex || [];
    for (let i = 0; i < entries.length; ++i) {
      const entry = entries[i];
      if (!entry || entry.tabLabel !== tabLabel)
        continue;
      if (entry.group !== groupKey && entry.subTabLabel !== fallbackSubTabLabel)
        continue;
      return {
        "tabLabel": tabLabel,
        "sectionLabel": entry.sectionLabel || root._sectionForTab(tabLabel, fallbackSection),
        "subTab": entry.subTab === undefined ? fallbackSubTab : entry.subTab,
        "subTabLabel": entry.subTabLabel || fallbackSubTabLabel,
        "group": entry.group || groupKey
      };
    }
    return {
      "tabLabel": tabLabel,
      "sectionLabel": root._sectionForTab(tabLabel, fallbackSection),
      "subTab": fallbackSubTab,
      "subTabLabel": fallbackSubTabLabel,
      "group": groupKey || ""
    };
  }

  function _routeFromEntry(entry) {
    return {
      "tabLabel": entry.tabLabel,
      "sectionLabel": entry.sectionLabel || root._sectionForTab(entry.tabLabel, ""),
      "subTab": entry.subTab === undefined ? null : entry.subTab,
      "subTabLabel": entry.subTabLabel || null,
      "group": entry.group || ""
    };
  }

  function _sectionForTab(tabLabel, fallback) {
    const entries = root._staticIndex || [];
    for (let i = 0; i < entries.length; ++i) {
      const entry = entries[i];
      if (entry && entry.tabLabel === tabLabel && entry.sectionLabel)
        return entry.sectionLabel;
    }
    return fallback;
  }

  function _tabIndexForLabel(tabLabel) {
    const entries = root._staticIndex || [];
    for (let i = 0; i < entries.length; ++i) {
      const entry = entries[i];
      if (entry && entry.tabLabel === tabLabel && typeof entry.tab === "number")
        return entry.tab;
    }
    return -1;
  }

  function _mentionsAdvanced(text) {
    const value = String(text || "").toLowerCase();
    return value.indexOf("advanced") !== -1 || value.indexOf("avan\u00e7ad") !== -1 ||
           value.indexOf("avancad") !== -1;
  }

  function _fieldTerms(path, route) {
    const tokens = Schema.pathTokens(path);
    const leafRaw = path.split(".").pop() || "";
    const leaf = leafRaw.replace(/\[\]$/g, "").replace(/<name>/g, "");
    const humanLeaf = Schema.humanize(leaf) || root._lookupActive("panels.umbriel.studioSearch.fallbackLabel") ||
      "Field";
    const override = root._routeFieldOverride(route, path);

    let labelKey = override.labelKey || "";
    if (labelKey === "") {
      for (let i = 0; i < tokens.length; ++i) {
        const candidate = "studioFields.labels." + tokens[i];
        if (I18n.hasTranslation(candidate)) {
          labelKey = candidate;
          break;
        }
      }
    }
    const labelText = labelKey !== "" ? (I18n.tr(labelKey) || root._lookupActive(labelKey)) : humanLeaf;

    let descriptionKey = override.descriptionKey || "";
    if (descriptionKey === "") {
      for (let i = 0; i < tokens.length; ++i) {
        const candidate = "studioFields.descriptions." + tokens[i];
        if (I18n.hasTranslation(candidate)) {
          descriptionKey = candidate;
          break;
        }
      }
    }
    let descriptionText = "";
    if (descriptionKey !== "")
      descriptionText = I18n.tr(descriptionKey) || root._lookupActive(descriptionKey);
    else if (I18n.hasTranslation("studioFields.ui.fieldFallbackDescription"))
      descriptionText = I18n.tr("studioFields.ui.fieldFallbackDescription", { "field": labelText });
    else
      descriptionText = root._lookupActive("panels.umbriel.studioSearch.fallbackDescription") || "";

    const enLabel = root._firstTokenTranslation(root._enCorpus, "studioFields.labels.", tokens) || humanLeaf;
    const ptLabel = root._firstTokenTranslation(root._ptCorpus, "studioFields.labels.", tokens) || humanLeaf;
    const enDescription = root._firstTokenTranslation(root._enCorpus, "studioFields.descriptions.", tokens) || "";
    const ptDescription = root._firstTokenTranslation(root._ptCorpus, "studioFields.descriptions.", tokens) || "";

    return {
      "tokens": tokens,
      "labelText": labelText,
      "descriptionText": descriptionText,
      "enLabel": enLabel,
      "ptLabel": ptLabel,
      "enDescription": enDescription,
      "ptDescription": ptDescription
    };
  }

  function _routeFieldOverride(route, path) {
    if (!route || route.tabLabel !== "panels.display.title" || route.group !== "studio")
      return {};
    const prefix = "output.<name>.";
    if (path.indexOf(prefix) !== 0)
      return {};
    const relative = path.slice(prefix.length);
    const base = "panels.umbriel.output-studio.field-";
    if (relative === "layout.mode")
      return { labelKey: base + "layout-mode", descriptionKey: base + "layout-mode-description" };
    if (relative === "layout.scrolling.default_extent_fraction")
      return { labelKey: base + "default-extent-label", descriptionKey: base + "default-extent-description" };
    if (relative === "workspaces")
      return { descriptionKey: base + "workspaces-description" };
    return {};
  }

  function _firstTokenTranslation(table, prefix, tokens) {
    if (!table)
      return "";
    for (let i = 0; i < tokens.length; ++i) {
      const value = root._lookup(table, prefix + tokens[i]);
      if (value !== "")
        return value;
    }
    return "";
  }

  function _buildSearchCorpus(path, field, route, format) {
    const terms = [];
    const seen = ({});
    function add(value) {
      if (value === undefined || value === null)
        return;
      const text = String(value).replace(/\s+/g, " ").trim();
      if (text === "")
        return;
      const key = text.toLowerCase();
      if (seen[key])
        return;
      seen[key] = true;
      terms.push(text);
    }

    add(field.labelText);
    add(field.descriptionText);
    // Named curves have static controls. Inline curves share those controls,
    // but their search destination must remain the containing event editor.
    if (format === "curve") {
      for (const suffix of ["ControlPoint1X", "ControlPoint1Y", "ControlPoint2X", "ControlPoint2Y", "SpringDamping", "SpringStiffness"])
        add(root._lookupActive("studioFields.ui.curve" + suffix));
    }
    add(path);
    add(path.replace(/<name>/g, "name"));
    add(path.replace(/<name>/g, ""));
    add(path.replace(/\[\]/g, ""));
    add(path.replace(/[.\[\]<>_\-]+/g, " "));
    for (let i = 0; i < field.tokens.length; ++i) {
      const token = field.tokens[i];
      add(token);
      add(token.replace(/_/g, " "));
    }
    add(field.enLabel);
    add(field.ptLabel);
    add(field.enDescription);
    add(field.ptDescription);
    if (route && route.tabLabel) {
      const tabText = root._lookupActive(route.tabLabel);
      if (tabText !== "")
        add(tabText);
    }
    return terms.join(" ");
  }

  function _stablePathToken(path) {
    const text = String(path || "");
    let token = text.replace(/[^A-Za-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
    let hash = 2166136261;
    for (let i = 0; i < text.length; ++i) {
      hash ^= text.charCodeAt(i);
      hash = Math.imul(hash, 16777619) >>> 0;
    }
    if (token === "")
      token = "field";
    return token + "_" + hash.toString(36);
  }

  function _installStudioTranslations(entries) {
    if (!I18n.translations || typeof I18n.translations !== "object" || Array.isArray(I18n.translations))
      I18n.translations = ({});
    root._installEntries(I18n.translations, entries);
    if (I18n.fallbackTranslations && typeof I18n.fallbackTranslations === "object" &&
        !Array.isArray(I18n.fallbackTranslations) && Object.keys(I18n.fallbackTranslations).length > 0)
      root._installEntries(I18n.fallbackTranslations, entries);
  }

  function _installEntries(table, entries) {
    let node = table;
    const path = ["panels", "umbriel", "studioSearch"];
    for (let i = 0; i < path.length; ++i) {
      const key = path[i];
      if (!node[key] || typeof node[key] !== "object" || Array.isArray(node[key]))
        node[key] = ({});
      node = node[key];
    }
    node.entries = entries;
  }

  function _rebuildSearchIndex() {
    const base = root._staticIndex || [];
    const dynamic = root._studioEntries || [];
    if (dynamic.length === 0) {
      root.searchIndex = base;
      return;
    }
    const dynamicLabels = ({});
    for (let i = 0; i < dynamic.length; ++i) {
      const entry = dynamic[i];
      dynamicLabels[root._entrySignature(entry, true)] = true;
    }
    const combined = [];
    for (let i = 0; i < base.length; ++i) {
      const entry = base[i];
      if (dynamicLabels[root._entrySignature(entry, true)])
        continue;
      combined.push(entry);
    }
    for (let i = 0; i < dynamic.length; ++i)
      combined.push(dynamic[i]);
    root.searchIndex = combined;
  }

  function _entrySignature(entry, useInjected) {
    if (!entry)
      return "";
    const label = root._entryLabel(entry, useInjected);
    const tabLabel = String(entry.tabLabel || "");
    const group = String(entry.group || "");
    const subTabLabel = String(entry.subTabLabel || "");
    return tabLabel + "|" + group + "|" + subTabLabel + "|" + label.toLowerCase().replace(/\s+/g, " ").trim();
  }

  function _entryLabel(entry, useInjected) {
    const key = String(entry && entry.labelKey ? entry.labelKey : "");
    if (key === "")
      return "";
    let value = root._lookupActive(key);
    if (value !== "")
      return value;
    if (useInjected) {
      // Dynamic entries have their label injected into the active table before merging.
      value = root._lookup(I18n.translations, key);
      if (value !== "")
        return value;
    }
    return root._lookupCorpus(key);
  }

  function _lookupActive(key) {
    const active = root._lookup(I18n.translations, key);
    if (active !== "")
      return active;
    return root._lookup(I18n.fallbackTranslations, key);
  }

  function _lookupCorpus(key) {
    const en = root._lookup(root._enCorpus, key);
    if (en !== "")
      return en;
    return root._lookup(root._ptCorpus, key);
  }

  function _lookup(table, key) {
    if (!table || !key)
      return "";
    const parts = String(key).split(".");
    let value = table;
    for (let i = 0; i < parts.length; ++i) {
      if (!value || typeof value !== "object" || !(parts[i] in value))
        return "";
      value = value[parts[i]];
    }
    return typeof value === "string" ? value : "";
  }

  function _resolveValue(path) {
    const parts = path.split(".");
    const rootObj = _roots[parts[0]];
    if (rootObj === undefined)
      return undefined;

    let obj = rootObj;
    for (let i = 1; i < parts.length; i++) {
      if (obj === undefined || obj === null)
        return undefined;
      let key = parts[i];
      if (key.endsWith("?"))
        key = key.slice(0, -1);
      obj = obj[key];
    }
    return obj;
  }

  function _splitAnd(expr) {
    const parts = [];
    let depth = 0;
    let current = "";
    for (let i = 0; i < expr.length; i++) {
      const ch = expr[i];
      if (ch === "(")
        depth++;
      else if (ch === ")")
        depth--;
      else if (depth === 0 && ch === "&" && i + 1 < expr.length && expr[i + 1] === "&") {
        parts.push(current);
        current = "";
        i++;
        continue;
      }
      current += ch;
    }
    parts.push(current);
    return parts;
  }

  function _evalCondition(expr) {
    expr = expr.trim();

    // Strip outer parentheses
    if (expr.startsWith("(") && expr.endsWith(")")) {
      let depth = 0;
      let allWrapped = true;
      for (let i = 0; i < expr.length - 1; i++) {
        if (expr[i] === "(")
          depth++;
        else if (expr[i] === ")")
          depth--;
        if (depth === 0) {
          allWrapped = false;
          break;
        }
      }
      if (allWrapped)
        return _evalCondition(expr.slice(1, -1));
    }

    // AND: all parts must be true
    if (expr.includes("&&")) {
      const parts = _splitAnd(expr);
      if (parts.length > 1) {
        for (let i = 0; i < parts.length; i++) {
          if (!_evalCondition(parts[i]))
            return false;
        }
        return true;
      }
    }

    // Negation
    if (expr.startsWith("!"))
      return !_evalCondition(expr.slice(1).trim());

    // Literal false
    if (expr === "false")
      return false;

    // Strip nullish coalescing fallback
    const nullishMatch = expr.match(/^(.+?)\s*\?\?\s*(?:false|true)\s*$/);
    if (nullishMatch)
      return _evalCondition(nullishMatch[1]);

    // === comparison
    let m = expr.match(/^(.+?)\s*===\s*"([^"]*)"\s*$/);
    if (m)
      return _resolveValue(m[1].trim()) === m[2];

    // !== comparison
    m = expr.match(/^(.+?)\s*!==\s*"([^"]*)"\s*$/);
    if (m)
      return _resolveValue(m[1].trim()) !== m[2];

    // > comparison
    m = expr.match(/^(.+?)\s*>\s*(\d+)\s*$/);
    if (m)
      return _resolveValue(m[1].trim()) > parseInt(m[2]);

    // Simple property path — resolve and return truthiness
    const val = _resolveValue(expr);
    if (val !== undefined)
      return !!val;

    // Unrecognized expression — assume visible
    return true;
  }
}
