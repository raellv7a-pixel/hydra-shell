pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldEffects.js" as Effects
import "UmbrielFieldSchema.js" as Schema

UmbrielStudioPage {
  id: page
  ownershipPaths: ["appearance.shadow", "appearance.blur", "effects"]

  readonly property var draft: store.draft || ({})
  readonly property var overrides: Schema.appearanceOverrides(page.draft)
  readonly property bool editableNow: store.loaded && !store.busy

  property string catalogSystemDir: "/usr/share/umbriel/effects"
  property bool catalogLoading: false
  property string catalogError: ""
  property var catalogInstalled: []
  property var catalogBundled: []
  property var catalogExternal: []
  property var catalogDiagnostics: []
  property string kindFilter: "all"
  property string searchQuery: ""
  property string selectedEntryKey: ""
  property string selectedSlot: ""
  property string noticeText: ""
  property bool noticeError: false
  property var undoEntries: []
  property string undoSelectionKey: ""
  property bool testing: false
  property string testError: ""
  property string testEntryKey: ""
  property string testedPayload: ""
  property var testResult: null
  property real previewPhase: 0
  property real previewPaletteBrightness: 1.0

  readonly property var draftPresetsMap: Effects.presetMap(page.draft)
  readonly property var draftEntries: {
    const map = page.draftPresetsMap;
    const out = [];
    const names = Object.keys(map).sort();
    for (const name of names) {
      const raw = map[name];
      if (!raw || typeof raw !== "object" || Array.isArray(raw)) continue;
      const kind = String(raw.kind || "");
      if (kind === "") continue;
      const shader = typeof raw.shader === "string" ? raw.shader : "";
      out.push({
        key: "draft|" + name,
        name: name,
        kind: kind,
        source: "draft",
        sourcePath: "",
        shader: shader,
        shaderExists: null,
        summary: "",
        preset: Effects.clonePresetDefinition(raw, shader)
      });
    }
    return out;
  }
  readonly property var allEntries: {
    const out = [];
    for (const entry of page.catalogInstalled) out.push(entry);
    for (const entry of page.catalogBundled) out.push(entry);
    for (const entry of page.catalogExternal) out.push(entry);
    for (const entry of page.draftEntries) out.push(entry);
    return out;
  }
  readonly property var kindFilterModel: {
    const items = [{ key: "all", name: I18n.tr("panels.umbriel.effectsLibrary.kindFilterAll") }];
    for (const kind of Effects.PRESET_KINDS)
      items.push({ key: kind, name: page.kindLabel(kind) });
    return items;
  }
  readonly property var filteredEntries: {
    const query = String(page.searchQuery || "").trim().toLowerCase();
    const kind = page.kindFilter;
    const out = [];
    for (const entry of page.allEntries) {
      if (!entry || !entry.name) continue;
      if (kind !== "all" && entry.kind !== kind) continue;
      if (query !== "") {
        const haystack = [
          entry.name, entry.kind, entry.source, entry.summary, entry.shader, entry.sourcePath,
          page.kindLabel(entry.kind), page.sourceLabel(entry.source)
        ].join(" ").toLowerCase();
        if (haystack.indexOf(query) === -1) continue;
      }
      out.push(entry);
    }
    return out;
  }
  readonly property var selectedEntry: {
    const entries = page.filteredEntries;
    if (!entries || entries.length === 0) return null;
    for (const entry of entries) {
      if (entry && entry.key === page.selectedEntryKey) return entry;
    }
    return entries[0];
  }
  readonly property var selectedPreset: page.selectedEntry
    ? (page.selectedEntry.preset || ({})) : ({})
  readonly property string selectedKind: page.selectedEntry
    ? String(page.selectedEntry.kind || "") : ""
  readonly property bool selectedPalette: page.selectedPreset.palette === true
  readonly property real previewSpeed: {
    const value = Number(page.selectedPreset.speed ?? 1);
    return Number.isFinite(value) ? Math.max(0.1, Math.min(10, value)) : 1;
  }
  readonly property bool previewAnimated: page.selectedKind === "border"
    ? page.selectedPreset.animated !== false : true
  readonly property real previewPadding: {
    const value = Number(page.selectedPreset.padding ?? 0);
    return Number.isFinite(value) ? Math.max(0, Math.min(1024, value)) : 0;
  }
  readonly property real previewRadius: {
    const value = Number(page.selectedPreset.radius ?? 0);
    return Number.isFinite(value) ? Math.max(0, Math.min(4096, value)) : 0;
  }
  readonly property var previewLight: page.selectedPreset.light &&
    typeof page.selectedPreset.light === "object" && !Array.isArray(page.selectedPreset.light)
    ? page.selectedPreset.light : null
  readonly property real previewLightSpread: {
    if (!page.previewLight) return 0;
    const value = Number(page.previewLight.spread ?? 80);
    return Number.isFinite(value) ? Math.max(1, Math.min(256, value)) : 80;
  }
  readonly property real previewLightIntensity: {
    if (!page.previewLight) return 0;
    const value = Number(page.previewLight.intensity ?? 1);
    return Number.isFinite(value) ? Math.max(0, Math.min(4, value)) : 1;
  }
  readonly property bool previewWindowVisible: !Window.window || Window.window.visible
  readonly property bool previewMotionEnabled: Luminous.motion && page.visible &&
    page.previewWindowVisible && page.selectedEntry !== null && page.previewAnimated &&
    page.inViewport(previewStage)

  function inViewport(item) {
    const viewport = page.scrollView.contentItem;
    if (!viewport || !item.visible || item.height <= 0) return false;
    // Read each layout offset so both reflow and scrolling update the binding.
    let top = 0;
    let current = item;
    while (current && current !== viewport) {
      top += current.y;
      current = current.parent;
    }
    return current === viewport && top < viewport.height && top + item.height > 0;
  }
  readonly property real galleryCardWidth: {
    const width = Math.max(0, page.width);
    if (width <= 0) return Math.round(260 * Style.uiScaleRatio);
    const gap = Style.marginM;
    const columns = width >= Math.round(720 * Style.uiScaleRatio)
      ? 3 : (width >= Math.round(440 * Style.uiScaleRatio) ? 2 : 1);
    return Math.max(0, Math.min(width, Math.floor((width - gap * (columns - 1)) / columns)));
  }
  readonly property var selectedSlotOptions: {
    if (!page.selectedEntry) return [];
    return Effects.compatibleSlots(page.selectedKind).map(slot => ({
      key: slot.key,
      path: slot.path,
      name: page.slotLabel(slot.key)
    }));
  }
  readonly property string effectiveSlot: {
    const options = page.selectedSlotOptions;
    if (options.length === 0) return "";
    for (const option of options) {
      if (option.key === page.selectedSlot) return option.key;
    }
    return options[0].key;
  }
  readonly property string effectiveSlotPath: page.effectiveSlot !== ""
    ? Effects.slotPath(page.effectiveSlot) : ""
  readonly property var selectedPlan: page.planFor(page.selectedEntry)
  readonly property bool selectedSlotLocked: page.effectiveSlotPath !== "" &&
    Effects.pathIsLocked(page.store, page.effectiveSlotPath)
  readonly property string selectedSlotOwner: page.selectedSlotLocked
    ? Effects.ownerForPath(page.store, page.effectiveSlotPath) : ""
  readonly property string blockedOwner: {
    const plan = page.selectedPlan;
    if (plan && !plan.existsSame && plan.locked)
      return plan.owner || I18n.tr("panels.umbriel.effectsLibrary.externalOwnerFallback");
    if (page.selectedSlotLocked)
      return page.selectedSlotOwner || I18n.tr("panels.umbriel.effectsLibrary.externalOwnerFallback");
    return "";
  }
  readonly property string blockedMessage: page.blockedOwner !== ""
    ? I18n.tr("panels.umbriel.effectsLibrary.managedNote", { "owner": page.blockedOwner })
    : ""
  readonly property bool canImport: page.selectedEntry !== null && page.selectedPlan !== null &&
    page.editableNow && !page.selectedPlan.locked && !page.selectedPlan.existsSame
  readonly property bool canApply: page.selectedEntry !== null && page.selectedPlan !== null &&
    page.editableNow && page.effectiveSlotPath !== "" && !page.selectedSlotLocked &&
    (page.selectedPlan.existsSame || !page.selectedPlan.locked)
  readonly property bool canUndo: page.editableNow && page.undoEntries.length > 0
  readonly property string importButtonLabel: {
    const plan = page.selectedPlan;
    if (!plan) return I18n.tr("panels.umbriel.effectsLibrary.importButton");
    if (plan.existsSame) return I18n.tr("panels.umbriel.effectsLibrary.alreadyInDraft");
    if (plan.conflict || plan.name !== plan.baseName)
      return I18n.tr("panels.umbriel.effectsLibrary.importAsButton", { "name": plan.name });
    return I18n.tr("panels.umbriel.effectsLibrary.importButton");
  }
  readonly property string applyButtonLabel: {
    const plan = page.selectedPlan;
    if (plan && plan.existsSame)
      return I18n.tr("panels.umbriel.effectsLibrary.applyButton");
    return I18n.tr("panels.umbriel.effectsLibrary.importAndApply");
  }
  readonly property var detailBadges: {
    const badges = [];
    const plan = page.selectedPlan;
    if (plan && plan.conflict)
      badges.push({ key: "conflict", text: I18n.tr("panels.umbriel.effectsLibrary.statusConflict"), error: false });
    else if (plan && plan.existsSame)
      badges.push({ key: "draft", text: I18n.tr("panels.umbriel.effectsLibrary.statusInDraft"), error: false });
    if (page.blockedOwner !== "")
      badges.push({
        key: "owned",
        text: I18n.tr("panels.umbriel.effectsLibrary.managedNote", { "owner": page.blockedOwner }),
        error: true
      });
    return badges;
  }
  readonly property var parameterRows: {
    const entry = page.selectedEntry;
    if (!entry) return [];
    const preset = page.entryPreset(entry);
    const kind = String(entry.kind || preset.kind || "");
    const rows = [];
    rows.push({
      key: "kind",
      label: I18n.tr("panels.umbriel.effectsLibrary.paramKind"),
      value: page.kindLabel(kind),
      error: false
    });
    const shader = String(preset.shader || entry.shader || "");
    const shaderMissing = shader === "" || page.entryShaderMissing(entry);
    rows.push({
      key: "shader",
      label: I18n.tr("panels.umbriel.effectsLibrary.paramShader"),
      value: shader === ""
        ? I18n.tr("panels.umbriel.effectsLibrary.paramShaderNone")
        : (entry.shaderExists === false
            ? I18n.tr("panels.umbriel.effectsLibrary.shaderMissingPath", { "path": shader })
            : shader),
      error: shaderMissing
    });
    if (kind === "border") {
      rows.push({
        key: "padding",
        label: I18n.tr("panels.umbriel.effectsLibrary.paramPadding"),
        value: String(Math.round(Number(preset.padding ?? 0))) + " px",
        error: false
      });
      rows.push({
        key: "speed",
        label: I18n.tr("panels.umbriel.effectsLibrary.paramSpeed"),
        value: Number(preset.speed ?? 1).toFixed(1) + "×",
        error: false
      });
      rows.push({
        key: "animated",
        label: I18n.tr("panels.umbriel.effectsLibrary.paramAnimated"),
        value: preset.animated === false
          ? I18n.tr("panels.umbriel.effectsLibrary.paramOff")
          : I18n.tr("panels.umbriel.effectsLibrary.paramOn"),
        error: false
      });
      if (typeof preset.overlay === "string" && preset.overlay !== "") {
        rows.push({
          key: "overlay",
          label: I18n.tr("panels.umbriel.effectsLibrary.paramOverlay"),
          value: preset.overlay,
          error: false
        });
      }
      const light = preset.light;
      if (light && typeof light === "object" && !Array.isArray(light)) {
        rows.push({
          key: "light",
          label: I18n.tr("panels.umbriel.effectsLibrary.paramLight"),
          value: I18n.tr("panels.umbriel.effectsLibrary.paramLightSummary", {
            "spread": String(Math.round(Number(light.spread ?? 80))) + " px",
            "intensity": Number(light.intensity ?? 1).toFixed(2),
            "threshold": Number(light.threshold ?? 0.5).toFixed(2)
          }),
          error: false
        });
      } else {
        rows.push({
          key: "light",
          label: I18n.tr("panels.umbriel.effectsLibrary.paramLight"),
          value: I18n.tr("panels.umbriel.effectsLibrary.paramOff"),
          error: false
        });
      }
    }
    if (kind === "cursor") {
      const radius = Math.round(Number(preset.radius ?? 0));
      rows.push({
        key: "radius",
        label: I18n.tr("panels.umbriel.effectsLibrary.paramRadius"),
        value: radius === 0
          ? I18n.tr("panels.umbriel.effectsLibrary.paramWholeOutput")
          : String(radius) + " px",
        error: false
      });
    }
    return rows;
  }
  readonly property bool testMatchesSelection: page.selectedEntry !== null &&
    page.testEntryKey === page.selectedEntry.key &&
    page.testedPayload === JSON.stringify(page.testPayloadFor(page.selectedEntry))
  readonly property var visibleTestResult: page.testMatchesSelection ? page.testResult : null
  readonly property bool visibleTestError: page.testError !== "" && page.testMatchesSelection

  function kindLabel(kind) {
    const key = "studioFields.choices." + String(kind || "").replace(/[^A-Za-z0-9_-]/g, "_");
    if (I18n.hasTranslation(key)) return I18n.tr(key);
    return Schema.humanize(kind);
  }

  function sourceLabel(source) {
    if (source === "installed") return I18n.tr("panels.umbriel.effectsLibrary.sourceInstalled");
    if (source === "bundled") return I18n.tr("panels.umbriel.effectsLibrary.sourceBundled");
    if (source === "external") return I18n.tr("panels.umbriel.effectsLibrary.sourceExternal");
    return I18n.tr("panels.umbriel.effectsLibrary.sourceDraft");
  }

  function slotLabel(slotKey) {
    if (slotKey === "screen_cast") return I18n.tr("panels.umbriel.effectsLibrary.slotScreenCast");
    if (slotKey === "window") return I18n.tr("panels.umbriel.effectsLibrary.slotWindow");
    if (slotKey === "screen") return I18n.tr("panels.umbriel.effectsLibrary.slotScreen");
    if (slotKey === "cursor") return I18n.tr("panels.umbriel.effectsLibrary.slotCursor");
    return I18n.tr("panels.umbriel.effectsLibrary.slotBorder");
  }

  function entryIcon(kind) {
    if (kind === "border") return "border-style";
    if (kind === "window") return "window";
    if (kind === "backdrop") return "layers-subtract";
    if (kind === "screen") return "device-desktop";
    if (kind === "cursor") return "mouse";
    if (kind === "animation") return "sparkles";
    return "sparkles";
  }

  function entryAccent(kind) {
    if (kind === "border") return HydraColor.mPrimary;
    if (kind === "window") return HydraColor.mSecondary;
    if (kind === "backdrop") return HydraColor.mTertiary;
    if (kind === "screen") return HydraColor.mSecondary;
    if (kind === "cursor") return HydraColor.mTertiary;
    return HydraColor.mPrimary;
  }

  function previewPaletteColor(base) {
    if (!page.selectedPalette) return base;
    const value = Number(page.previewPaletteBrightness);
    const factor = Number.isFinite(value) ? Math.max(0.5, Math.min(1.5, value)) : 1;
    if (Math.abs(factor - 1) < 0.001) return base;
    return factor > 1 ? Qt.lighter(base, factor) : Qt.darker(base, 1 / factor);
  }

  function entryPreset(entry) {
    return entry && entry.preset && typeof entry.preset === "object" ? entry.preset : ({});
  }

  function entrySummary(entry) {
    const summary = entry ? String(entry.summary || "") : "";
    if (summary.trim() !== "") return summary;
    if (!entry) return "";
    return entry.source === "bundled" ? I18n.tr("panels.umbriel.effectsLibrary.summaryFallback")
      : page.sourceLabel(entry.source) + " · " + page.kindLabel(entry.kind);
  }

  function entryShaderMissing(entry) {
    if (!entry) return false;
    const shader = String(entry.shader || (entry.preset && entry.preset.shader) || "");
    if (shader === "") return true;
    return entry.shaderExists === false;
  }

  function entryBadges(entry) {
    const badges = [];
    if (!entry) return badges;
    const preset = page.entryPreset(entry);
    if (preset.palette === true)
      badges.push({ key: "palette", text: I18n.tr("panels.umbriel.effectsLibrary.badgePalette"), error: false });
    const existing = page.draftPresetFor(entry.name);
    if (entry.source !== "draft" && existing !== undefined) {
      if (Effects.samePresetDefinition(existing, preset))
        badges.push({ key: "draft", text: I18n.tr("panels.umbriel.effectsLibrary.statusInDraft"), error: false });
      else
        badges.push({ key: "conflict", text: I18n.tr("panels.umbriel.effectsLibrary.statusConflict"), error: false });
    }
    if (page.entryShaderMissing(entry))
      badges.push({ key: "shader", text: I18n.tr("panels.umbriel.effectsLibrary.badgeMissingShader"), error: true });
    return badges;
  }

  function normalizeCatalogEntry(raw, source) {
    if (!raw || typeof raw !== "object") return null;
    const name = String(raw.name || "").trim();
    const kind = String(raw.kind || "").trim();
    if (name === "" || kind === "") return null;
    const sourcePreset = Object.assign({}, raw.preset && typeof raw.preset === "object" ? raw.preset : ({}));
    if (!sourcePreset.kind) sourcePreset.kind = kind;
    const shader = String(raw.shader || sourcePreset.shader || "");
    if (!sourcePreset.shader && shader !== "") sourcePreset.shader = shader;
    const preset = Effects.clonePresetDefinition(sourcePreset, shader);
    return {
      key: source + "|" + kind + "|" + name + "|" + String(raw.sourcePath || ""),
      name: name,
      kind: kind,
      source: source,
      sourcePath: String(raw.sourcePath || ""),
      shader: String(raw.shader || preset.shader || ""),
      shaderExists: raw.shaderExists === true ? true : (raw.shaderExists === false ? false : null),
      summary: String(raw.summary || ""),
      preset: preset
    };
  }

  function normalizeCatalogList(rawList, source) {
    const out = [];
    if (!Array.isArray(rawList)) return out;
    for (const raw of rawList) {
      const entry = page.normalizeCatalogEntry(raw, source);
      if (entry) out.push(entry);
    }
    return out;
  }

  function refreshCatalog() {
    if (page.catalogLoading) return;
    page.catalogLoading = true;
    page.catalogError = "";
    catalogProcess.running = true;
  }

  function handleCatalogExit(code) {
    page.catalogLoading = false;
    const rawText = String(catalogOutput.text || "");
    const errorText = String(catalogErrorOutput.text || "").trim();
    let payload = null;
    try {
      payload = rawText.trim() !== "" ? JSON.parse(rawText) : null;
    } catch (error) {
      payload = null;
    }
    if (!payload || typeof payload !== "object" || payload.ok === false || code !== 0) {
      let message = payload && payload.error ? String(payload.error) : errorText;
      if (message === "") message = I18n.tr("panels.umbriel.effectsLibrary.errorGeneric");
      page.catalogError = I18n.tr("panels.umbriel.effectsLibrary.scanFailed", { "error": message });
      return;
    }
    page.catalogInstalled = page.normalizeCatalogList(payload.installed, "installed");
    page.catalogBundled = page.normalizeCatalogList(payload.bundled, "bundled");
    page.catalogExternal = page.normalizeCatalogList(payload.external, "external");
    page.catalogDiagnostics = (Array.isArray(payload.diagnostics) ? payload.diagnostics : [])
      .map(item => {
        if (!item || typeof item !== "object") return null;
        const message = String(item.message || "").trim();
        if (message === "") return null;
        return {
          severity: item.severity === "error" ? "error" : "warning",
          source: String(item.source || item.file || ""),
          message: message
        };
      })
      .filter(item => item !== null);
    page.catalogSystemDir = String(payload.systemDir || "/usr/share/umbriel/effects");
    page.catalogError = "";
  }

  function draftValueAt(path) {
    let current = page.draft;
    const parts = String(path || "").split(".").filter(part => part !== "");
    for (const part of parts) {
      if (!current || typeof current !== "object" || !Object.prototype.hasOwnProperty.call(current, part))
        return undefined;
      current = current[part];
    }
    return current;
  }

  function draftPresetFor(name) {
    const key = String(name || "");
    if (!Object.prototype.hasOwnProperty.call(page.draftPresetsMap, key)) return undefined;
    const value = page.draftPresetsMap[key];
    return value && typeof value === "object" && !Array.isArray(value) ? value : undefined;
  }

  function freeImportName(base) {
    const names = Effects.presetNames(page.draft).concat(Effects.poolNames(page.draft));
    for (const entry of page.catalogExternal) {
      if (entry && entry.name) names.push(String(entry.name));
    }
    return Effects.uniquePresetName(base, names, page.store);
  }

  function planFor(entry) {
    if (!entry) return null;
    const candidate = Effects.clonePresetDefinition(
      entry.preset && typeof entry.preset === "object"
        ? entry.preset : ({ kind: entry.kind, shader: entry.shader }),
      String(entry.shader || "")
    );
    if (!candidate.kind) candidate.kind = String(entry.kind || "");
    if (!candidate.shader && entry.shader) candidate.shader = String(entry.shader);
    const existing = page.draftPresetFor(entry.name);
    const same = existing !== undefined && Effects.samePresetDefinition(existing, candidate);
    const name = same ? entry.name : page.freeImportName(entry.name);
    const presetPath = "effects.preset." + name;
    const locked = Effects.pathIsLocked(page.store, presetPath);
    const owner = locked ? Effects.ownerForPath(page.store, presetPath) : "";
    return {
      entryKey: entry.key,
      name: name,
      baseName: String(entry.name || ""),
      existsSame: same,
      conflict: existing !== undefined && !same,
      locked: locked,
      owner: owner,
      presetPath: presetPath,
      source: entry.source
    };
  }

  function setNotice(text, isError) {
    page.noticeText = String(text || "");
    page.noticeError = isError === true;
  }

  function rollbackActions(actions) {
    if (!Array.isArray(actions)) return;
    for (let index = actions.length - 1; index >= 0; index--) {
      const item = actions[index];
      if (item) page.store.set(item.path, item.value);
    }
  }

  function importSelected(apply) {
    const entry = page.selectedEntry;
    const plan = page.selectedPlan;
    if (!entry || !plan) return;
    if (!page.editableNow) {
      page.setNotice(I18n.tr("panels.umbriel.effectsLibrary.notEditable"), true);
      return;
    }
    const needsImport = !plan.existsSame;
    const slotKey = apply ? page.effectiveSlot : "";
    const slotPath = slotKey !== "" ? Effects.slotPath(slotKey) : "";
    if (needsImport && plan.locked) {
      page.setNotice(I18n.tr("panels.umbriel.effectsLibrary.ownedActionError", {
        "path": plan.presetPath,
        "owner": plan.owner || I18n.tr("panels.umbriel.effectsLibrary.externalOwnerFallback")
      }), true);
      page.undoEntries = [];
      page.undoSelectionKey = "";
      return;
    }
    if (apply && slotPath === "") {
      page.setNotice(I18n.tr("panels.umbriel.effectsLibrary.applyNoSlot"), true);
      return;
    }
    if (apply && Effects.pathIsLocked(page.store, slotPath)) {
      page.setNotice(I18n.tr("panels.umbriel.effectsLibrary.ownedActionError", {
        "path": slotPath,
        "owner": Effects.ownerForPath(page.store, slotPath) ||
          I18n.tr("panels.umbriel.effectsLibrary.externalOwnerFallback")
      }), true);
      page.undoEntries = [];
      page.undoSelectionKey = "";
      return;
    }
    const actions = [];
    const previousSelection = page.selectedEntry ? page.selectedEntry.key : "";
    if (needsImport) {
      const value = Effects.clonePresetDefinition(
        entry.preset && typeof entry.preset === "object"
          ? entry.preset : ({ kind: entry.kind, shader: entry.shader }),
        String(entry.shader || "")
      );
      if (!value.kind) value.kind = String(entry.kind || "");
      if (!value.shader && entry.shader) value.shader = String(entry.shader);
      actions.push({ path: plan.presetPath, value: page.draftValueAt(plan.presetPath) });
      page.store.set(plan.presetPath, value);
      if (String(page.store.error || "") !== "") {
        const failure = String(page.store.error || "") ||
          I18n.tr("panels.umbriel.effectsLibrary.errorGeneric");
        page.rollbackActions(actions);
        page.setNotice(failure, true);
        page.undoEntries = [];
        page.undoSelectionKey = "";
        return;
      }
    }
    if (apply) {
      const previousSlot = page.draftValueAt(slotPath);
      if (previousSlot !== plan.name) {
        actions.push({ path: slotPath, value: previousSlot });
        page.store.set(slotPath, plan.name);
        if (String(page.store.error || "") !== "") {
          const failure = String(page.store.error || "") ||
            I18n.tr("panels.umbriel.effectsLibrary.errorGeneric");
          page.rollbackActions(actions);
          page.setNotice(failure, true);
          page.undoEntries = [];
          page.undoSelectionKey = "";
          return;
        }
      }
    }
    if (actions.length === 0) {
      page.setNotice(apply && page.effectiveSlot !== ""
        ? I18n.tr("panels.umbriel.effectsLibrary.appliedNotice", {
            "name": plan.name,
            "slot": page.slotLabel(page.effectiveSlot)
          })
        : I18n.tr("panels.umbriel.effectsLibrary.alreadyInDraft"), false);
      return;
    }
    page.undoEntries = actions;
    page.undoSelectionKey = previousSelection;
    if (needsImport)
      page.selectedEntryKey = "draft|" + plan.name;
    let message = "";
    if (apply && needsImport) {
      message = I18n.tr("panels.umbriel.effectsLibrary.importedAppliedNotice", {
        "name": plan.name,
        "slot": page.slotLabel(slotKey)
      });
    } else if (apply) {
      message = I18n.tr("panels.umbriel.effectsLibrary.appliedNotice", {
        "name": plan.name,
        "slot": page.slotLabel(slotKey)
      });
    } else {
      message = I18n.tr("panels.umbriel.effectsLibrary.importedNotice", { "name": plan.name });
    }
    page.setNotice(message, false);
  }

  function undo() {
    if (!page.editableNow) {
      page.setNotice(I18n.tr("panels.umbriel.effectsLibrary.notEditable"), true);
      return;
    }
    const entries = Array.isArray(page.undoEntries) ? page.undoEntries : [];
    if (entries.length === 0) return;
    for (let index = entries.length - 1; index >= 0; index--) {
      const item = entries[index];
      if (!item) continue;
      page.store.set(item.path, item.value);
      if (String(page.store.error || "") !== "") {
        page.setNotice(String(page.store.error), true);
        page.undoEntries = [];
        page.undoSelectionKey = "";
        return;
      }
    }
    const previousSelection = page.undoSelectionKey || "";
    page.undoEntries = [];
    page.undoSelectionKey = "";
    page.selectedEntryKey = previousSelection;
    page.setNotice(I18n.tr("panels.umbriel.effectsLibrary.undoneNotice"), false);
  }

  function testPayloadFor(entry) {
    const preset = Effects.clonePresetDefinition(
      page.entryPreset(entry),
      String(entry.shader || (entry.preset && entry.preset.shader) || "")
    );
    if (!preset.kind) preset.kind = String(entry.kind || "");
    if (!preset.shader && entry.shader) preset.shader = String(entry.shader);
    return {
      name: String(entry.name || "preview"),
      preset: preset,
      slot: page.effectiveSlot || ""
    };
  }

  function runTest() {
    const entry = page.selectedEntry;
    if (!entry || page.testing) return;
    page.testing = true;
    page.testError = "";
    page.testResult = null;
    page.testEntryKey = entry.key;
    page.testedPayload = JSON.stringify(page.testPayloadFor(entry));
    testProcess.command = [
      "python3",
      Quickshell.shellDir + "/Scripts/python/umbriel_effects.py",
      "test",
      page.testedPayload
    ];
    testProcess.running = true;
  }

  function normalizeDiagnostic(item) {
    if (!item || typeof item !== "object") return null;
    return {
      severity: item.severity === "error" ? "error" : "warning",
      message: String(item.message || ""),
      file: String(item.file || ""),
      line: typeof item.line === "number" ? item.line : 0,
      column: typeof item.column === "number" ? item.column : 0
    };
  }

  function handleTestExit(code) {
    page.testing = false;
    const stdoutText = String(testOutput.text || "");
    const stderrText = String(testErrorOutput.text || "").trim();
    let payload = null;
    try {
      payload = stdoutText.trim() !== "" ? JSON.parse(stdoutText) : null;
    } catch (error) {
      payload = null;
    }
    if (payload && typeof payload === "object" && payload.ok === true) {
      const diagnostics = (Array.isArray(payload.diagnostics) ? payload.diagnostics : [])
        .map(item => page.normalizeDiagnostic(item))
        .filter(item => item !== null && item.message !== "");
      page.testResult = {
        valid: payload.valid === true,
        diagnostics: diagnostics,
        checked: payload.checked && typeof payload.checked === "object" ? payload.checked : ({})
      };
      page.testError = "";
      return;
    }
    let message = payload && payload.error ? String(payload.error) : "";
    if (message === "")
      message = stderrText !== "" ? stderrText : I18n.tr("panels.umbriel.effectsLibrary.errorGeneric");
    page.testResult = null;
    page.testError = I18n.tr("panels.umbriel.effectsLibrary.testError", { "error": message });
  }

  function diagnosticLocation(diagnostic) {
    if (!diagnostic) return "";
    const parts = [];
    if (diagnostic.line > 0)
      parts.push("L" + diagnostic.line + (diagnostic.column > 0 ? ":" + diagnostic.column : ""));
    if (diagnostic.file !== "" && diagnostic.file !== "candidate.toml")
      parts.push(diagnostic.file);
    return parts.join(" · ");
  }

  NumberAnimation {
    id: previewAnimation
    target: page
    property: "previewPhase"
    from: 0
    to: 1
    duration: Math.max(450, Math.round(1500 / page.previewSpeed))
    loops: Animation.Infinite
    running: page.previewMotionEnabled
  }

  Process {
    id: catalogProcess
    command: [
      "python3",
      Quickshell.shellDir + "/Scripts/python/umbriel_effects.py",
      "catalog"
    ]
    stdout: StdioCollector { id: catalogOutput }
    stderr: StdioCollector { id: catalogErrorOutput }
    onExited: code => page.handleCatalogExit(code)
  }

  Process {
    id: testProcess
    command: []
    stdout: StdioCollector { id: testOutput }
    stderr: StdioCollector { id: testErrorOutput }
    onExited: code => page.handleTestExit(code)
  }

  Component.onCompleted: page.refreshCatalog()
  Component.onDestruction: {
    if (catalogProcess.running) catalogProcess.running = false;
    if (testProcess.running) testProcess.running = false;
  }

  function tableFrom(object, name) {
    const table = object && object[name];
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function appearanceObject() {
    const table = page.draft.appearance;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function appearanceTable(name) {
    return page.tableFrom(page.appearanceObject(), name);
  }

  function effectsObject() {
    const table = page.draft.effects;
    return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
  }

  function setPath(path, value) {
    page.store.set(path, value);
  }

  function withOverrideNote(baseKey, count) {
    let text = I18n.tr(baseKey);
    if (count > 0)
      text += " " + I18n.tr("studioFields.ui.overridesInRules", { "count": String(count) });
    return text;
  }

  function openRules() {
    if (page.store)
      page.store.openPage("rules");
  }

  UmbrielFieldOverrideNotice {
    Layout.fillWidth: true
    overrides: page.overrides
    onOpenRules: page.openRules()
  }

  UmbrielLookPreview {
    Layout.fillWidth: true
    draft: page.draft
    options: page.store.options
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.shadowTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.shadowDescription", page.overrides.shadow)
    icon: "shadow"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "appearance.shadow"
      values: page.appearanceTable("shadow")
      onEdited: (key, value) => page.setPath("appearance.shadow." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.appearance.blurTitle")
    description: page.withOverrideNote("studioFields.ui.appearance.blurDescription", page.overrides.blur)
    icon: "blur"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "appearance.blur"
      values: page.appearanceTable("blur")
      onEdited: (key, value) => page.setPath("appearance.blur." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.effects.activeTitle")
    description: I18n.tr("studioFields.ui.effects.activeDescription")
    icon: "sparkles"

    UmbrielStudioFields {
      Layout.fillWidth: true
      path: "effects"
      values: page.effectsObject()
      exclude: ["preset", "pool"]
      onEdited: (key, value) => page.setPath("effects." + key, value)
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.umbriel.effectsLibrary.title")
    description: I18n.tr("panels.umbriel.effectsLibrary.description")
    icon: "sparkles"

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginL

      GridLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        columns: page.width >= Math.round(560 * Style.uiScaleRatio) ? 2 : 1
        columnSpacing: Style.marginM
        rowSpacing: Style.marginM

        NTextInput {
          id: librarySearch
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          label: I18n.tr("panels.umbriel.effectsLibrary.searchLabel")
          placeholderText: I18n.tr("panels.umbriel.effectsLibrary.searchPlaceholder")
          inputIconName: "search"
          showClearButton: true
          onTextChanged: page.searchQuery = text
        }

        NComboBox {
          Layout.fillWidth: true
          Layout.minimumWidth: Math.round(170 * Style.uiScaleRatio)
          label: I18n.tr("panels.umbriel.effectsLibrary.kindFilterLabel")
          description: ""
          model: page.kindFilterModel
          currentKey: page.kindFilter
          onSelected: key => { page.kindFilter = key; }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: page.catalogLoading
        spacing: Style.marginM

        NBusyIndicator {
          running: page.catalogLoading
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.effectsLibrary.scanning")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: page.catalogError !== ""
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: page.catalogError
          color: HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: Accessible.AlertMessage
        }

        NButton {
          text: I18n.tr("panels.umbriel.effectsLibrary.retry")
          icon: "refresh"
          outlined: true
          enabled: !page.catalogLoading
          onClicked: page.refreshCatalog()
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: page.catalogDiagnostics.length > 0
        spacing: Style.marginXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.effectsLibrary.diagnosticsSkippedTitle")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Repeater {
          model: page.catalogDiagnostics
          delegate: NText {
            required property var modelData
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: (modelData.source !== "" ? modelData.source + " — " : "") + modelData.message
            color: modelData.severity === "error" ? HydraColor.mError : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeXS
            wrapMode: Text.WrapAnywhere
            elide: Text.ElideNone
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: page.allEntries.length > 0
          text: I18n.tr("panels.umbriel.effectsLibrary.resultCount", {
            "shown": String(page.filteredEntries.length),
            "total": String(page.allEntries.length)
          })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Item {
          Layout.fillWidth: true
          visible: page.allEntries.length === 0
        }

        NButton {
          text: I18n.tr("panels.umbriel.effectsLibrary.refresh")
          icon: "refresh"
          outlined: true
          enabled: !page.catalogLoading
          onClicked: page.refreshCatalog()
        }
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !page.catalogLoading && page.catalogError === "" && page.allEntries.length === 0
        text: I18n.tr("panels.umbriel.effectsLibrary.noInstalled", { "path": page.catalogSystemDir })
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: page.allEntries.length > 0 && page.filteredEntries.length === 0
        text: I18n.tr("panels.umbriel.effectsLibrary.noMatches")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        id: galleryFlow
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginM
        visible: page.filteredEntries.length > 0

        Repeater {
          model: page.filteredEntries
          delegate: Rectangle {
            id: entryCard
            required property var modelData
            readonly property var entry: entryCard.modelData
            readonly property bool selected: page.selectedEntry !== null &&
              page.selectedEntry.key === entryCard.entry.key
            readonly property bool hovered: cardHover.hovered

            width: page.galleryCardWidth
            height: entryCardContent.implicitHeight + Style.margin2M
            implicitHeight: height
            radius: Luminous.radius
            color: entryCard.selected
              ? HydraColor.blend(Luminous.surface, Luminous.accent, 0.10)
              : (entryCard.hovered ? Luminous.hover : Luminous.surface)
            border.width: entryCard.selected || entryCard.activeFocus ? Style.borderM : Style.borderS
            border.color: entryCard.activeFocus
              ? Luminous.accent
              : (entryCard.selected ? Luminous.accent : Luminous.outline)
            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.checkable: true
            Accessible.checked: entryCard.selected
            Accessible.name: I18n.tr("panels.umbriel.effectsLibrary.cardAria", {
              "name": entryCard.entry.name,
              "kind": page.kindLabel(entryCard.entry.kind),
              "source": page.sourceLabel(entryCard.entry.source)
            })
            Accessible.description: page.entrySummary(entryCard.entry)
            Accessible.onPressAction: page.selectedEntryKey = entryCard.entry.key

            Behavior on color {
              enabled: Luminous.motion
              ColorAnimation {
                duration: Luminous.fast
                easing.type: Easing.OutCubic
              }
            }

            HoverHandler {
              id: cardHover
              blocking: false
            }

            Keys.onReturnPressed: page.selectedEntryKey = entryCard.entry.key
            Keys.onEnterPressed: page.selectedEntryKey = entryCard.entry.key
            Keys.onSpacePressed: page.selectedEntryKey = entryCard.entry.key

            MouseArea {
              anchors.fill: parent
              hoverEnabled: false
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                entryCard.forceActiveFocus();
                page.selectedEntryKey = entryCard.entry.key;
              }
            }

            ColumnLayout {
              id: entryCardContent
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.marginM
              spacing: Style.marginS

              UmbrielEffectThumb {
                id: thumb
                inViewport: page.inViewport(thumb)
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: Math.round(56 * Style.uiScaleRatio)
                entry: entryCard.entry
                paletteBrightness: page.previewPaletteBrightness
              }

              RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginS

                NIcon {
                  icon: page.entryIcon(entryCard.entry.kind)
                  color: page.entryAccent(entryCard.entry.kind)
                  pointSize: Style.fontSizeL
                  Layout.alignment: Qt.AlignTop
                  Accessible.ignored: true
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: Style.marginXXS

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: entryCard.entry.name
                    color: HydraColor.mOnSurface
                    pointSize: Style.fontSizeM
                    font.weight: Style.fontWeightSemiBold
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: page.kindLabel(entryCard.entry.kind) + " · " +
                      page.sourceLabel(entryCard.entry.source)
                    color: HydraColor.mOnSurfaceVariant
                    pointSize: Style.fontSizeS
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }
                }

                NIcon {
                  visible: entryCard.selected
                  icon: "check"
                  color: Luminous.accent
                  pointSize: Style.fontSizeM
                  Layout.alignment: Qt.AlignTop
                  Accessible.ignored: true
                }
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: page.entrySummary(entryCard.entry)
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideRight
                maximumLineCount: 3
              }

              Flow {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginXS
                visible: page.entryBadges(entryCard.entry).length > 0

                Repeater {
                  model: page.entryBadges(entryCard.entry)
                  delegate: Rectangle {
                    id: cardBadge
                    required property var modelData
                    readonly property string label: modelData.text
                    readonly property bool error: modelData.error === true

                    width: badgeLabel.implicitWidth + Style.margin2XS
                    height: badgeLabel.implicitHeight + Style.margin2XXS
                    radius: Style.radiusS
                    color: cardBadge.error
                      ? Qt.alpha(HydraColor.mError, 0.14)
                      : Qt.alpha(HydraColor.mPrimary, 0.12)

                    NText {
                      id: badgeLabel
                      anchors.centerIn: parent
                      text: cardBadge.label
                      color: cardBadge.error ? HydraColor.mError : HydraColor.mPrimary
                      pointSize: Style.fontSizeXS
                      font.weight: Style.fontWeightMedium
                      wrapMode: Text.NoWrap
                      Accessible.ignored: true
                    }
                  }
                }
              }
            }
          }
        }
      }

      Rectangle {
        id: galleryDetail
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: page.selectedEntry !== null
        implicitHeight: detailContent.implicitHeight + Style.margin2L
        radius: Luminous.radius
        color: Luminous.surface
        border.width: Style.borderS
        border.color: Luminous.outline

        ColumnLayout {
          id: detailContent
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.marginL
          spacing: Style.marginL

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginM

            NIcon {
              icon: page.entryIcon(page.selectedKind)
              color: page.entryAccent(page.selectedKind)
              pointSize: Style.fontSizeXL
              Layout.alignment: Qt.AlignTop
              Accessible.ignored: true
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: page.selectedEntry ? page.selectedEntry.name : ""
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeL
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                Accessible.role: Accessible.Heading
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: page.selectedEntry
                  ? page.kindLabel(page.selectedEntry.kind) + " · " +
                    page.sourceLabel(page.selectedEntry.source) +
                    (page.selectedEntry.sourcePath !== ""
                      ? " · " + page.selectedEntry.sourcePath : "")
                  : ""
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WrapAnywhere
                elide: Text.ElideNone
              }

              Repeater {
                model: page.detailBadges
                delegate: NText {
                  required property var modelData
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  text: modelData.text
                  color: modelData.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeS
                  font.weight: modelData.error ? Style.fontWeightMedium : Style.fontWeightRegular
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
              }
            }
          }

          Rectangle {
            id: previewStage
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredHeight: Math.round(184 * Style.uiScaleRatio)
            radius: Math.max(0, Luminous.radius - Style.borderS)
            clip: true
            readonly property real mockWidth: Math.min(width * 0.48, Math.round(190 * Style.uiScaleRatio))
            readonly property real mockHeight: Math.min(height * 0.56, mockWidth * 0.64)
            readonly property real mockRadius: Math.round(10 * Style.uiScaleRatio)
            color: HydraColor.mSurfaceContainerLowest
            gradient: Gradient {
              GradientStop {
                position: 0
                color: HydraColor.blend(HydraColor.mSurfaceContainerLow,
                  page.previewPaletteColor(page.entryAccent(page.selectedKind)), 0.16)
              }
              GradientStop {
                position: 1
                color: HydraColor.blend(HydraColor.mSurfaceContainerLow,
                  page.previewPaletteColor(HydraColor.mTertiary), 0.08)
              }
            }
            border.width: Style.borderS
            border.color: Luminous.outline
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("panels.umbriel.effectsLibrary.illustrativeAria", {
              "name": page.selectedEntry ? page.selectedEntry.name : ""
            })
            Accessible.description: I18n.tr("panels.umbriel.effectsLibrary.illustrativeCaption")

            Row {
              anchors.top: parent.top
              anchors.right: parent.right
              anchors.margins: Style.marginM
              spacing: Style.marginXS
              visible: page.selectedPalette
              Accessible.ignored: true

              Rectangle {
                width: Math.round(8 * Style.uiScaleRatio)
                height: width
                radius: width / 2
                color: page.selectedPalette
                  ? page.previewPaletteColor(HydraColor.mPrimary) : HydraColor.mPrimary
              }
              Rectangle {
                width: Math.round(8 * Style.uiScaleRatio)
                height: width
                radius: width / 2
                color: page.selectedPalette
                  ? page.previewPaletteColor(HydraColor.mSecondary) : HydraColor.mSecondary
              }
              Rectangle {
                width: Math.round(8 * Style.uiScaleRatio)
                height: width
                radius: width / 2
                color: page.selectedPalette
                  ? page.previewPaletteColor(HydraColor.mTertiary) : HydraColor.mTertiary
              }
              Rectangle {
                width: Math.round(8 * Style.uiScaleRatio)
                height: width
                radius: width / 2
                color: HydraColor.mError
              }
            }

            Rectangle {
              visible: page.selectedKind === "border"
              anchors.centerIn: parent
              readonly property real extra: Math.max(Math.round(8 * Style.uiScaleRatio),
                Math.min(previewStage.width * 0.14,
                  Math.round((12 + page.previewPadding * 0.2) * Style.uiScaleRatio)))
              width: previewStage.mockWidth + extra * 2
              height: previewStage.mockHeight + extra * 2
              radius: previewStage.mockRadius + extra
              color: "transparent"
              border.width: Math.max(1, Math.round((page.previewLight
                ? 3 + Math.min(10, page.previewLightSpread * 0.05) : 3) * Style.uiScaleRatio))
              border.color: Qt.alpha(page.previewPaletteColor(HydraColor.mPrimary), page.previewLight
                ? Math.min(0.75, 0.10 + 0.14 * page.previewPhase *
                    Math.max(0.25, page.previewLightIntensity))
                : 0.18 + 0.22 * page.previewPhase)
              Accessible.ignored: true
            }

            Rectangle {
              visible: page.selectedKind === "backdrop"
              anchors.centerIn: parent
              width: previewStage.mockWidth * 1.18
              height: previewStage.mockHeight * 1.18
              radius: previewStage.mockRadius + Math.round(8 * Style.uiScaleRatio)
              color: Qt.alpha(page.previewPaletteColor(HydraColor.mSecondaryContainer),
                0.28 + 0.16 * page.previewPhase)
              Accessible.ignored: true
            }

            Rectangle {
              id: mockWindow
              visible: page.selectedKind === "border" || page.selectedKind === "window" ||
                page.selectedKind === "backdrop"
              anchors.centerIn: parent
              width: previewStage.mockWidth
              height: previewStage.mockHeight
              radius: previewStage.mockRadius
              color: page.selectedKind === "backdrop"
                ? Qt.alpha(HydraColor.mSurfaceContainerHigh,
                    0.55 + 0.18 * Math.sin(page.previewPhase * Math.PI))
                : HydraColor.mSurfaceContainerHigh
              border.width: page.selectedKind === "border"
                ? Math.max(2, Math.round(3 * Style.uiScaleRatio)) : Style.borderS
              border.color: page.selectedKind === "border"
                ? page.previewPaletteColor(HydraColor.mPrimary) : HydraColor.mOutline
              Accessible.ignored: true

              Column {
                visible: page.selectedKind === "window"
                anchors.centerIn: parent
                spacing: Math.round(5 * Style.uiScaleRatio)

                Repeater {
                  model: 5
                  delegate: Rectangle {
                    required property int index
                    width: Math.max(0, previewStage.mockWidth * 0.72)
                    height: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                    radius: height / 2
                    color: page.previewPaletteColor(HydraColor.mPrimary)
                    opacity: 0.18 + 0.62 * (0.5 + 0.5 * Math.sin(
                      (page.previewPhase + index * 0.17) * Math.PI * 2))
                  }
                }
              }

              Column {
                visible: page.selectedKind === "backdrop"
                anchors.centerIn: parent
                spacing: Math.round(6 * Style.uiScaleRatio)

                Repeater {
                  model: 3
                  delegate: Rectangle {
                    required property int index
                    width: Math.round(previewStage.mockWidth * (0.62 - index * 0.12))
                    height: Math.max(2, Math.round(3 * Style.uiScaleRatio))
                    radius: height / 2
                    color: HydraColor.mOnSurface
                    opacity: 0.18 + 0.12 * (0.5 + 0.5 * Math.sin(
                      (page.previewPhase + index * 0.25) * Math.PI * 2))
                  }
                }
              }
            }

            Rectangle {
              visible: page.selectedKind === "screen"
              anchors.fill: parent
              anchors.margins: Math.round(12 * Style.uiScaleRatio)
              radius: Math.max(0, previewStage.radius - Style.borderS)
              color: "transparent"
              border.width: Math.round(22 * Style.uiScaleRatio)
              border.color: Qt.alpha(HydraColor.mSurfaceContainerLowest, 0.62)
              Accessible.ignored: true
            }

            Rectangle {
              visible: page.selectedKind === "screen"
              anchors.centerIn: parent
              width: Math.max(0, Math.min(previewStage.width * 0.46,
                Math.round(220 * Style.uiScaleRatio)))
              height: Math.max(0, previewStage.height * 0.44)
              radius: Math.round(8 * Style.uiScaleRatio)
              color: Qt.alpha(HydraColor.mSurfaceContainerHigh, 0.72)
              border.width: Style.borderS
              border.color: Qt.alpha(page.previewPaletteColor(HydraColor.mPrimary), 0.35)
              Accessible.ignored: true
            }

            Item {
              visible: page.selectedKind === "cursor"
              anchors.fill: parent

              Rectangle {
                anchors.centerIn: parent
                width: page.previewRadius > 0
                  ? Math.min(parent.width * 0.54,
                      Math.max(Math.round(56 * Style.uiScaleRatio),
                        Math.round((page.previewRadius * 0.55 + 20) * Style.uiScaleRatio)))
                  : parent.width * 0.62
                height: width
                radius: width / 2
                color: Qt.alpha(page.previewPaletteColor(HydraColor.mPrimary),
                  0.10 + 0.08 * page.previewPhase)
                border.width: Math.max(2, Math.round(2 * Style.uiScaleRatio))
                border.color: Qt.alpha(page.previewPaletteColor(HydraColor.mPrimary),
                  0.32 + 0.18 * page.previewPhase)
                Accessible.ignored: true
              }

              Repeater {
                model: 4
                delegate: Rectangle {
                  required property int index
                  readonly property real phase: (index + 1) / 5
                  x: parent.width * (0.46 - phase * 0.28) - width / 2
                  y: parent.height * (0.54 + phase * 0.22) - height / 2
                  width: Math.max(4, Math.round((12 - phase * 7) * Style.uiScaleRatio))
                  height: width
                  radius: width / 2
                  color: page.previewPaletteColor(HydraColor.mTertiary)
                  opacity: (0.35 + 0.4 * (1 - phase)) *
                    (0.65 + 0.35 * Math.sin((page.previewPhase + phase) * Math.PI * 2))
                }
              }

              Rectangle {
                anchors.centerIn: parent
                width: Math.round(10 * Style.uiScaleRatio)
                height: width
                radius: width / 2
                color: HydraColor.mOnSurface
                border.width: Style.borderM
                border.color: page.previewPaletteColor(HydraColor.mPrimary)
                Accessible.ignored: true
              }
            }

            Item {
              visible: page.selectedKind === "animation"
              anchors.fill: parent

              Rectangle {
                x: parent.width * 0.14
                y: parent.height * 0.24
                width: Math.max(0, parent.width * 0.3)
                height: parent.height * 0.52
                radius: Style.radiusS
                color: HydraColor.mSurfaceContainerHigh
                border.width: Style.borderS
                border.color: HydraColor.mOutline
                Accessible.ignored: true
              }

              Rectangle {
                x: parent.width * 0.56
                y: parent.height * 0.24
                width: Math.max(0, parent.width * 0.3)
                height: parent.height * 0.52
                radius: Style.radiusS
                color: HydraColor.mSurfaceContainerHigh
                border.width: Style.borderS
                border.color: HydraColor.mOutline
                Accessible.ignored: true
              }

              Rectangle {
                x: parent.width * 0.14
                y: parent.height * 0.24
                width: Math.max(0, parent.width * 0.72 * page.previewPhase)
                height: parent.height * 0.52
                radius: Style.radiusS
                color: Qt.alpha(page.previewPaletteColor(HydraColor.mPrimaryContainer), 0.78)
                Accessible.ignored: true
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            Rectangle {
              Layout.alignment: Qt.AlignTop
              implicitWidth: illustrativeBadgeLabel.implicitWidth + Style.margin2S
              implicitHeight: illustrativeBadgeLabel.implicitHeight + Style.margin2XXS
              radius: Style.radiusS
              color: Qt.alpha(HydraColor.mPrimary, 0.12)

              NText {
                id: illustrativeBadgeLabel
                anchors.centerIn: parent
                text: I18n.tr("panels.umbriel.effectsLibrary.illustrativeBadge")
                color: HydraColor.mPrimary
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.NoWrap
                Accessible.ignored: true
              }
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr("panels.umbriel.effectsLibrary.illustrativeCaption")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          UmbrielEffectsTryOn {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            entry: page.selectedEntry
            kind: page.selectedKind
            slot: page.effectiveSlot
            slotLocked: page.selectedSlotLocked
            slotOwner: page.selectedSlotOwner
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr("panels.umbriel.effectsLibrary.parametersTitle")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
              Accessible.role: Accessible.Heading
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXS

              Repeater {
                model: page.parameterRows
                delegate: RowLayout {
                  id: parameterRow
                  required property var modelData
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: Style.marginM

                  NText {
                    Layout.preferredWidth: Math.min(Math.round(160 * Style.uiScaleRatio),
                      Math.max(0, galleryDetail.width * 0.38))
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignTop
                    text: parameterRow.modelData.label
                    color: HydraColor.mOnSurfaceVariant
                    pointSize: Style.fontSizeS
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: parameterRow.modelData.value
                    color: parameterRow.modelData.error
                      ? HydraColor.mError : HydraColor.mOnSurface
                    pointSize: Style.fontSizeS
                    font.weight: parameterRow.modelData.error
                      ? Style.fontWeightMedium : Style.fontWeightRegular
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideNone
                  }
                }
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr("panels.umbriel.effectsLibrary.paletteTitle")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
              Accessible.role: Accessible.Heading
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: page.selectedPalette
                ? I18n.tr("panels.umbriel.effectsLibrary.paletteEnabled")
                : I18n.tr("panels.umbriel.effectsLibrary.paletteDisabled")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NValueSlider {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.selectedPalette
              label: I18n.tr("panels.umbriel.effectsTryOn.paletteBrightnessLabel")
              description: I18n.tr("panels.umbriel.effectsTryOn.paletteBrightnessDescription")
              from: 0.5
              to: 1.5
              stepSize: 0.05
              value: page.previewPaletteBrightness
              defaultValue: 1.0
              showReset: true
              text: Math.round(value * 100) + "%"
              onMoved: value => page.previewPaletteBrightness = Number(value)
            }

            RowLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.selectedPalette
              spacing: Style.marginS
              Accessible.role: Accessible.Grouping
              Accessible.name: I18n.tr("panels.umbriel.effectsLibrary.paletteColorsLabel")

              Rectangle {
                Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: page.selectedPalette
                  ? page.previewPaletteColor(HydraColor.mPrimary) : HydraColor.mPrimary
                border.width: Style.borderS
                border.color: Luminous.outline
                Accessible.ignored: true
              }
              Rectangle {
                Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: page.selectedPalette
                  ? page.previewPaletteColor(HydraColor.mSecondary) : HydraColor.mSecondary
                border.width: Style.borderS
                border.color: Luminous.outline
                Accessible.ignored: true
              }
              Rectangle {
                Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: page.selectedPalette
                  ? page.previewPaletteColor(HydraColor.mTertiary) : HydraColor.mTertiary
                border.width: Style.borderS
                border.color: Luminous.outline
                Accessible.ignored: true
              }
              Rectangle {
                Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                color: HydraColor.mError
                border.width: Style.borderS
                border.color: Luminous.outline
                Accessible.ignored: true
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: I18n.tr("panels.umbriel.effectsLibrary.paletteColorsLabel")
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeXS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                Accessible.ignored: true
              }
            }
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: page.noticeText !== ""
            implicitHeight: noticeRow.implicitHeight + Style.margin2M
            radius: Luminous.radius
            color: page.noticeError
              ? Qt.alpha(HydraColor.mError, 0.12)
              : Qt.alpha(Luminous.accent, 0.08)
            border.width: Style.borderS
            border.color: page.noticeError
              ? Qt.alpha(HydraColor.mError, 0.45)
              : Qt.alpha(Luminous.accent, 0.32)

            RowLayout {
              id: noticeRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.marginM
              spacing: Style.marginM

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: page.noticeText
                color: page.noticeError ? HydraColor.mError : HydraColor.mOnSurface
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                Accessible.role: page.noticeError ? Accessible.AlertMessage : Accessible.StaticText
              }

              NButton {
                visible: page.undoEntries.length > 0
                text: I18n.tr("panels.umbriel.effectsLibrary.undo")
                icon: "restore"
                outlined: true
                enabled: page.canUndo
                onClicked: page.undo()
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NComboBox {
              visible: page.selectedSlotOptions.length > 0
              Layout.fillWidth: true
              Layout.minimumWidth: Math.round(190 * Style.uiScaleRatio)
              label: I18n.tr("panels.umbriel.effectsLibrary.applySlotLabel")
              description: ""
              model: page.selectedSlotOptions
              currentKey: page.effectiveSlot
              onSelected: key => { page.selectedSlot = key; }
            }

            Flow {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              NButton {
                text: page.importButtonLabel
                icon: page.selectedPlan && page.selectedPlan.existsSame ? "check" : "plus"
                outlined: true
                enabled: page.canImport
                onClicked: page.importSelected(false)
              }

              NButton {
                visible: page.selectedSlotOptions.length > 0
                text: page.applyButtonLabel
                icon: page.selectedPlan && page.selectedPlan.existsSame ? "check" : "plus"
                outlined: true
                enabled: page.canApply
                onClicked: page.importSelected(true)
              }
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.selectedSlotOptions.length === 0 && page.selectedEntry !== null
              text: I18n.tr("panels.umbriel.effectsLibrary.applyNoSlot")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.selectedPlan !== null &&
                (page.selectedPlan.conflict ||
                  page.selectedPlan.name !== page.selectedPlan.baseName)
              text: page.selectedPlan
                ? I18n.tr("panels.umbriel.effectsLibrary.nameConflictNote", {
                    "name": page.selectedPlan.name
                  })
                : ""
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.blockedMessage !== ""
              text: page.blockedMessage
              color: HydraColor.mError
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr("panels.umbriel.effectsLibrary.testTitle")
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
              Accessible.role: Accessible.Heading
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr("panels.umbriel.effectsLibrary.testHint")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            RowLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginM

              NButton {
                text: page.testing
                  ? I18n.tr("panels.umbriel.effectsLibrary.testing")
                  : I18n.tr("panels.umbriel.effectsLibrary.testButton")
                icon: "list-check"
                outlined: true
                enabled: !page.testing && page.selectedEntry !== null
                onClicked: page.runTest()
              }

              NBusyIndicator {
                running: page.testing
                visible: page.testing
                size: Math.round(Style.baseWidgetSize * 0.5 * Style.uiScaleRatio)
              }
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.visibleTestError
              text: page.testError
              color: HydraColor.mError
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
              Accessible.role: Accessible.AlertMessage
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: page.visibleTestResult !== null
              implicitHeight: testResultContent.implicitHeight + Style.margin2M
              radius: Math.max(0, Luminous.radius - Style.borderS)
              color: HydraColor.mSurfaceContainerLow
              border.width: Style.borderS
              border.color: page.visibleTestResult && page.visibleTestResult.valid
                ? Qt.alpha(HydraColor.mPrimary, 0.45)
                : Qt.alpha(HydraColor.mError, 0.45)

              ColumnLayout {
                id: testResultContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.marginM
                spacing: Style.marginS

                RowLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: Style.marginS

                  NIcon {
                    icon: page.visibleTestResult && page.visibleTestResult.valid
                      ? "check" : "alert-circle"
                    color: page.visibleTestResult && page.visibleTestResult.valid
                      ? HydraColor.mPrimary : HydraColor.mError
                    pointSize: Style.fontSizeM
                    Layout.alignment: Qt.AlignTop
                    Accessible.ignored: true
                  }

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: page.visibleTestResult && page.visibleTestResult.valid
                      ? I18n.tr("panels.umbriel.effectsLibrary.testSuccess")
                      : I18n.tr("panels.umbriel.effectsLibrary.testFailed")
                    color: HydraColor.mOnSurface
                    pointSize: Style.fontSizeS
                    font.weight: Style.fontWeightMedium
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  visible: page.visibleTestResult !== null &&
                    page.visibleTestResult.diagnostics.length > 0
                  spacing: Style.marginXS

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: I18n.tr("panels.umbriel.effectsLibrary.testDiagnosticsTitle")
                    color: HydraColor.mOnSurface
                    pointSize: Style.fontSizeS
                    font.weight: Style.fontWeightSemiBold
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  Repeater {
                    model: page.visibleTestResult ? page.visibleTestResult.diagnostics : []
                    delegate: RowLayout {
                      id: diagnosticRow
                      required property var modelData
                      Layout.fillWidth: true
                      Layout.minimumWidth: 0
                      spacing: Style.marginS

                      NIcon {
                        icon: diagnosticRow.modelData.severity === "error"
                          ? "alert-circle" : "info"
                        color: diagnosticRow.modelData.severity === "error"
                          ? HydraColor.mError : HydraColor.mTertiary
                        pointSize: Style.fontSizeS
                        Layout.alignment: Qt.AlignTop
                        Accessible.ignored: true
                      }

                      ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Style.marginXXS

                        NText {
                          Layout.fillWidth: true
                          Layout.minimumWidth: 0
                          text: diagnosticRow.modelData.message
                          color: HydraColor.mOnSurface
                          pointSize: Style.fontSizeS
                          wrapMode: Text.WrapAnywhere
                          elide: Text.ElideNone
                        }

                        NText {
                          Layout.fillWidth: true
                          Layout.minimumWidth: 0
                          visible: page.diagnosticLocation(diagnosticRow.modelData) !== ""
                          text: page.diagnosticLocation(diagnosticRow.modelData)
                          color: HydraColor.mOnSurfaceVariant
                          pointSize: Style.fontSizeXS
                          wrapMode: Text.WrapAnywhere
                          elide: Text.ElideNone
                        }
                      }
                    }
                  }
                }

                NText {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  text: I18n.tr("panels.umbriel.effectsLibrary.testTempNote")
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeXS
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
              }
            }
          }
        }
      }
    }
  }
  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.effects.presetsTitle")
    description: I18n.tr("studioFields.ui.effects.presetsDescription")
    icon: "sparkles"

    UmbrielFieldEffectPresets {
      Layout.fillWidth: true
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("studioFields.ui.effects.poolsTitle")
    description: I18n.tr("studioFields.ui.effects.poolsDescription")
    icon: "stack-2"

    UmbrielFieldEffectPools {
      Layout.fillWidth: true
    }
  }
}
