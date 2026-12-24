pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "Chords.js" as Chords

Item {
  id: root

  property bool customOnly: false

  readonly property var s: ShortcutStudioStore
  readonly property bool loaded: !!s.loaded
  readonly property bool busy: !!s.busy
  readonly property bool originalMode: !s.editable && !s.dirty && !String(s.active || "")
  readonly property bool pendingActive: String(s.pending || "") !== ""
  readonly property int remaining: Number(s.remaining || 0)
  readonly property bool sourceChanged: s.sourceChanged === true
  readonly property string modName: String(s.mod || "Super")
  readonly property string unassignedKey: "__unassigned__"

  property string query: ""
  property string category: "Todas"
  property string filter: "all"

  property string profileMode: ""
  property bool editorOpen: false
  property var editingRow: null
  property bool editorNew: false
  property int initialStep: 0
  property var pendingAction: null
  property bool reviewOpen: false
  property bool keyboardOpen: false
  property var hoveredEntry: null

  readonly property var hoveredRow: hoveredEntry ? hoveredEntry.row : null
  readonly property bool pageOpen: root.editorOpen || root.profileMode !== "" || root.reviewOpen || root.keyboardOpen
  readonly property bool chromeVisible: !root.pageOpen && !root.pendingActive
  readonly property bool hasDraftWork: !root.originalMode && root.s.dirty === true
  readonly property string heroChord: {
    if (root.hoveredRow) {
      const chord = Chords.normalize(root.hoveredRow.chord || "");
      if (chord !== "")
        return chord;
    }
    return "Mod+Space";
  }

  readonly property var baselineSource: {
    const base = s.baseline;
    if (Array.isArray(base))
      return base;
    if (base && typeof base === "object") {
      const values = Object.values(base);
      if (values.length > 0 && values[0] && typeof values[0] === "object" && "id" in values[0])
        return values;
    }
    if (Array.isArray(s.original))
      return s.original;
    return [];
  }

  readonly property var categories: {
    const values = ["Todas"];
    const add = value => {
      if (value && values.indexOf(value) === -1)
        values.push(value);
    };
    for (const row of (s.rows || [])) {
      if (!row)
        continue;
      if (root.customOnly && !root.isCustomRow(row))
        continue;
      add(row.category);
    }
    if (!root.customOnly) {
      for (const row of (s.catalog || [])) {
        if (row && row.category)
          add(row.category);
      }
    }
    if (!root.originalMode) {
      for (const row of root.baselineSource) {
        if (!row)
          continue;
        if (root.customOnly && !root.isCustomRow(row))
          continue;
        add(row.category);
      }
    }
    return values;
  }

  readonly property var filterDefs: {
    const defs = [
      { key: "all", name: StudioText.t("All", "Todos") },
      { key: "modified", name: StudioText.t("Modified", "Modificados") },
      { key: "imported", name: StudioText.t("Imported", "Importados") }
    ];
    if (!root.customOnly)
      defs.push({ key: "unassigned", name: StudioText.t("Unassigned", "Sem combinação") });
    defs.push({ key: "conflict", name: StudioText.t("Conflicts", "Conflitos") });
    defs.push({ key: "disabled", name: StudioText.t("Disabled", "Desativados") });
    defs.push({ key: "review", name: StudioText.t("Review", "Revisão") });
    defs.push({ key: "favorite", name: StudioText.t("Favorites", "Favoritos") });
    return defs;
  }

  readonly property var diffs: root.computeDiffs()
  readonly property int changeCount: Math.max(Number(s.changedCount || 0), root.diffs.length)
  readonly property bool hasConflict: s.hasConflicts === true || Object.keys(s.conflicts || {}).length > 0
  readonly property bool canApply: !root.originalMode && s.editable && !root.busy
                                  && s.dirty === true && !root.hasConflict && !root.pendingActive

  readonly property string warningsText: {
    const parts = [];
    if (Array.isArray(s.warnings) && s.warnings.length > 0) {
      for (const warning of s.warnings) {
        if (warning)
          parts.push(String(warning));
      }
    }
    return parts.join(" · ");
  }

  property var _sigKeys: ["label", "category", "chord", "type", "action", "enabled", "source",
                          "custom", "favorite", "repeat", "release", "submap",
                          "allow_when_locked", "allow_when_inhibited", "cooldown_ms",
                          "compact", "conversion", "review"]

  implicitHeight: mainColumn.implicitHeight
  width: parent ? parent.width : 0

  Component.onCompleted: {
    if (typeof s.refresh === "function")
      s.refresh();
  }

  onCategoriesChanged: {
    if (root.categories.indexOf(root.category) === -1)
      root.category = "Todas";
  }

  onCustomOnlyChanged: {
    if (root.customOnly && root.filter === "unassigned")
      root.filter = "all";
    root.reviewOpen = false;
    root.keyboardOpen = false;
    root.editorOpen = false;
    root.profileMode = "";
    root.pendingAction = null;
    root.hoveredEntry = null;
    root.category = "Todas";
  }

  Connections {
    target: root.s

    function onNameChanged() {
      if (nameField && (!nameField.inputItem || !nameField.inputItem.activeFocus)) {
        const value = root.s.name || "";
        if (nameField.text !== value)
          nameField.text = value;
      }
    }

    function onRowsChanged() {
      if (root.hoveredEntry && root.hoveredEntry.row && !root.findRow(root.hoveredEntry.row.id))
        root.hoveredEntry = null;
    }
  }

  Timer {
    id: hoverClear
    interval: 180
    onTriggered: root.hoveredEntry = null
  }

  // ----- helpers -----------------------------------------------------------

  function isCustomRow(row) {
    return !!row && (row.custom === true || row.category === "Personalizados"
                     || String(row.id || "").startsWith("custom."));
  }

  function rowLabel(row) {
    return row ? StudioText.rowName(row) : "";
  }

  function appTitle(id) {
    const apps = (typeof DesktopEntries !== "undefined" && DesktopEntries.applications ? DesktopEntries.applications.values : []) || [];
    for (const app of apps) {
      if (app && app.id === id)
        return String(app.name || app.id);
    }
    return id;
  }

  function actionDisplay(row) {
    if (!row)
      return "";
    const type = String(row.type || "");
    const action = String(row.action || "").trim();
    if (type === "command" && action.indexOf("gtk-launch ") === 0) {
      const id = action.slice("gtk-launch ".length).trim();
      return root.appTitle(id) || root.rowLabel(row) || id;
    }
    return StudioText.actionName(type, action, root.rowLabel(row));
  }

  function baselineMap() {
    const map = {};
    for (const row of root.baselineSource) {
      if (row && row.id)
        map[row.id] = row;
    }
    return map;
  }

  function catalogMap() {
    const map = {};
    for (const row of (root.s.catalog || [])) {
      if (row && row.id)
        map[row.id] = row;
    }
    return map;
  }

  function findRow(id) {
    for (const row of (root.s.rows || [])) {
      if (row && row.id === id)
        return row;
    }
    return null;
  }

  function labelOf(id) {
    const row = root.findRow(id) || root.baselineMap()[id] || root.catalogMap()[id];
    return row ? root.rowLabel(row) : String(id || "");
  }

  function fieldValue(row, key) {
    if (!row)
      return "";
    if (key === "chord") {
      const raw = String(row.chord || "");
      return Chords.normalize(raw) || raw;
    }
    const value = row[key];
    if (typeof value === "boolean")
      return value ? "1" : "0";
    if (value === undefined || value === null)
      return "";
    return String(value);
  }

  function signature(row) {
    const values = [];
    for (const key of root._sigKeys)
      values.push(root.fieldValue(row, key));
    return values.join("\u0001");
  }

  function isModified(row, base) {
    if (!row || root.originalMode)
      return false;
    const map = base || root.baselineMap();
    const original = map[row.id];
    if (!original)
      return true;
    return root.signature(row) !== root.signature(original);
  }

  function isImported(row) {
    if (!row)
      return false;
    const source = String(row.source || "").toLowerCase();
    return /import|legacy|migrat|extern/.test(source);
  }

  function rowTypeLabel(type) {
    if (type === "hydra")
      return StudioText.t("Hydra", "Hydra");
    if (type === "umbriel")
      return StudioText.t("Umbriel", "Umbriel");
    if (type === "command")
      return StudioText.t("Command", "Comando");
    return String(type || "");
  }

  function ipcHint(row) {
    if (!row)
      return "";
    const parts = [];
    const ipc = root.s.ipc || {};
    for (const target of Object.keys(ipc)) {
      const methods = ipc[target];
      if (!Array.isArray(methods))
        continue;
      for (const method of methods) {
        if (String(row.action || "").indexOf(method) !== -1
            || String(row.conversion || "").indexOf(method) !== -1)
          parts.push("ipc " + target + " " + method);
      }
    }
    return parts.join(" ");
  }

  function rowMeta(row) {
    if (!row)
      return "";
    const parts = [];
    const label = root.rowLabel(row);
    const action = root.actionDisplay(row);
    if (action !== "" && action.toLowerCase() !== label.toLowerCase())
      parts.push(action);
    if (row.enabled !== false)
      parts.push(StudioText.t("Active", "Ativo"));
    else if (String(row.chord || "") !== "")
      parts.push(StudioText.t("Disabled", "Desativado"));
    if (row.submap)
      parts.push(StudioText.t("Submap", "Submapa") + ": " + String(row.submap));
    return parts.join(" · ");
  }

  function matchesQuery(row, meta, query) {
    if (query === "")
      return true;
    const chord = String(row.chord || "");
    const parts = [
      row.id, row.label, root.rowLabel(row), row.category,
      StudioText.category(row.category || ""),
      chord, Chords.normalize(chord), StudioText.chord(chord, root.modName),
      row.type, row.action, root.actionDisplay(row),
      StudioText.keywords(String(row.type || ""), String(row.action || "")),
      row.source, row.release, row.submap, row.conversion, row.issue,
      meta, root.ipcHint(row)
    ];
    return parts.join(" ").toLowerCase().indexOf(query) !== -1;
  }

  function conflictText(conflictId) {
    if (!conflictId)
      return "";
    return StudioText.t("Conflicts with", "Conflita com") + ": " + root.labelOf(conflictId)
           + " · " + StudioText.t("Replacing disables the other shortcut.", "Substituir desativa o outro atalho.");
  }

  function buildModel() {
    const rows = Array.isArray(root.s.rows) ? root.s.rows : [];
    const catalog = Array.isArray(root.s.catalog) ? root.s.catalog : [];
    const conflicts = root.s.conflicts || {};
    const base = root.baselineMap();
    const query = root.query.trim().toLowerCase();
    const model = [];

    if (root.filter === "unassigned" && !root.customOnly) {
      const present = {};
      for (const row of rows) {
        if (row && row.id)
          present[row.id] = true;
      }
      const candidates = [];
      for (const row of rows) {
        if (!row || !row.id)
          continue;
        if (Chords.normalize(row.chord || "") !== "")
          continue;
        candidates.push(row);
      }
      for (const item of catalog) {
        if (!item || !item.id || present[item.id])
          continue;
        const row = Object.assign({}, item);
        if (row.enabled === undefined)
          row.enabled = false;
        candidates.push(row);
      }
      const group = [];
      for (const row of candidates) {
        if (root.category !== "Todas" && row.category !== root.category)
          continue;
        const meta = root.rowMeta(row);
        if (!root.matchesQuery(row, meta, query))
          continue;
        group.push({
          header: false,
          row: row,
          section: root.unassignedKey,
          meta: meta,
          modified: false,
          restorable: false,
          conflict: false,
          imported: false,
          issueText: "",
          unassigned: true
        });
      }
      if (group.length > 0) {
        model.push({
          header: true,
          section: root.unassignedKey,
          sectionDisplay: StudioText.t("Unassigned actions", "Ações sem combinação"),
          count: group.length,
          unassigned: true
        });
        for (const entry of group)
          model.push(entry);
      }
      return model;
    }

    const groups = {};
    const order = [];
    for (const cat of root.categories) {
      if (cat === "Todas")
        continue;
      groups[cat] = [];
      order.push(cat);
    }
    const fallback = [];
    for (const row of rows) {
      if (!row || !row.id)
        continue;
      if (root.customOnly && !root.isCustomRow(row))
        continue;
      if (root.category !== "Todas" && row.category !== root.category)
        continue;
      const modified = root.isModified(row, base);
      const conflictId = conflicts[row.id] || "";
      const conflict = conflictId !== "";
      const issueText = conflict ? root.conflictText(conflictId) : String(row.issue || "");
      if (root.filter === "modified" && !modified)
        continue;
      if (root.filter === "imported" && !root.isImported(row))
        continue;
      if (root.filter === "conflict" && !conflict && !row.issue)
        continue;
      if (root.filter === "disabled" && row.enabled !== false)
        continue;
      if (root.filter === "review" && row.review !== true)
        continue;
      if (root.filter === "favorite" && row.favorite !== true)
        continue;
      const meta = root.rowMeta(row);
      if (!root.matchesQuery(row, meta, query))
        continue;
      const entry = {
        header: false,
        row: row,
        section: String(row.category || ""),
        meta: meta,
        modified: modified,
        restorable: Object.prototype.hasOwnProperty.call(base, row.id)
                    || (!root.isCustomRow(row) && Object.prototype.hasOwnProperty.call(root.catalogMap(), row.id)),
        conflict: conflict,
        imported: root.isImported(row),
        issueText: issueText,
        unassigned: false
      };
      if (Object.prototype.hasOwnProperty.call(groups, entry.section))
        groups[entry.section].push(entry);
      else
        fallback.push(entry);
    }

    for (const cat of order) {
      const group = groups[cat] || [];
      const orphaned = group.length === 0
                       && (root.filter === "all" || root.filter === "modified")
                       && (root.category === "Todas" || root.category === cat)
                       && root.categoryHasOrphans(cat);
      if (group.length === 0 && !orphaned)
        continue;
      model.push({
        header: true,
        section: cat,
        sectionDisplay: StudioText.category(cat),
        count: group.length,
        unassigned: false
      });
      for (const entry of group)
        model.push(entry);
    }
    if (fallback.length > 0) {
      const cat = fallback[0].section;
      model.push({
        header: true,
        section: cat,
        sectionDisplay: StudioText.category(cat),
        count: fallback.length,
        unassigned: false
      });
      for (const entry of fallback)
        model.push(entry);
    }
    return model;
  }

  function rowSummary(row) {
    if (!row)
      return "";
    const parts = [];
    const label = root.rowLabel(row);
    const action = root.actionDisplay(row);
    const chord = String(row.chord || "") !== ""
                  ? StudioText.chord(String(row.chord || ""), root.modName)
                  : "";
    parts.push(chord !== "" ? chord : StudioText.t("No shortcut", "Sem combinação"));
    parts.push(row.enabled !== false ? StudioText.t("Active", "Ativo") : StudioText.t("Disabled", "Desativado"));
    if (row.category)
      parts.push(StudioText.category(row.category));
    if (label !== "")
      parts.push(label);
    if (action !== "" && action.toLowerCase() !== label.toLowerCase())
      parts.push(action);
    if (row.favorite === true)
      parts.push(StudioText.t("Favorite", "Favorito"));
    if (row.review === true)
      parts.push(StudioText.t("Needs review", "Revisão"));
    if (row.repeat === true)
      parts.push(StudioText.t("Repeat while held", "Repetir enquanto pressionado"));
    if (row.submap)
      parts.push(StudioText.t("Submap", "Submapa") + ": " + String(row.submap));
    if (row.release)
      parts.push(StudioText.t("On release", "Ao soltar") + ": " + String(row.release));
    if (row.allow_when_locked === true)
      parts.push(StudioText.t("Allow when locked", "Permitir quando bloqueado"));
    if (row.allow_when_inhibited === true)
      parts.push(StudioText.t("Allow when inhibited", "Permitir quando inibido"));
    if (Number(row.cooldown_ms || 0) > 0)
      parts.push(StudioText.t("Cooldown", "Intervalo mínimo") + ": " + Number(row.cooldown_ms || 0) + " ms");
    if (row.compact === true)
      parts.push(StudioText.t("Compact form", "Forma compacta"));
    if (row.conversion)
      parts.push(StudioText.t("IPC conversion", "Conversão IPC") + ": " + String(row.conversion));
    if (row.custom === true)
      parts.push(StudioText.t("Custom", "Personalizado"));
    if (row.source)
      parts.push(StudioText.t("Source", "Origem") + ": " + String(row.source));
    return parts.join(" · ");
  }

  function computeDiffs() {
    if (root.originalMode)
      return [];
    const base = root.baselineMap();
    const rows = Array.isArray(root.s.rows) ? root.s.rows : [];
    const seen = {};
    const result = [];
    for (const row of rows) {
      if (!row || !row.id)
        continue;
      seen[row.id] = true;
      const original = base[row.id];
      if (!original) {
        result.push({
          id: row.id,
          label: root.rowLabel(row),
          category: StudioText.category(row.category || ""),
          kind: "added",
          title: StudioText.t("Added", "Adicionado"),
          oldText: "",
          newText: root.rowSummary(row),
          consequence: StudioText.t("The new shortcut becomes available when applied.", "O novo atalho fica disponível ao aplicar.")
        });
        continue;
      }
      if (root.signature(row) !== root.signature(original)) {
        result.push({
          id: row.id,
          label: root.rowLabel(row),
          category: StudioText.category(row.category || ""),
          kind: "modified",
          title: StudioText.t("Modified", "Modificado"),
          oldText: root.rowSummary(original),
          newText: root.rowSummary(row),
          consequence: StudioText.t("Replaces the previous setting when applied.", "Substitui a configuração anterior ao aplicar.")
        });
      }
    }
    for (const id of Object.keys(base)) {
      if (seen[id])
        continue;
      const original = base[id];
      result.push({
        id: id,
        label: root.rowLabel(original),
        category: StudioText.category(original.category || ""),
        kind: "removed",
        title: StudioText.t("Removed", "Removido"),
        oldText: root.rowSummary(original),
        newText: "",
        consequence: StudioText.t("The shortcut is removed when applied.", "O atalho é removido ao aplicar.")
      });
    }
    return result;
  }

  function categoryHasOrphans(cat) {
    if (root.originalMode || !cat)
      return false;
    const base = root.baselineMap();
    for (const id of Object.keys(base)) {
      if (base[id] && base[id].category === cat && !root.findRow(id))
        return true;
    }
    return false;
  }

  function categoryHasChanges(cat) {
    if (root.originalMode || !cat)
      return false;
    const base = root.baselineMap();
    const rows = Array.isArray(root.s.rows) ? root.s.rows : [];
    const seen = {};
    for (const row of rows) {
      if (!row || row.category !== cat)
        continue;
      seen[row.id] = true;
      if (root.isModified(row, base))
        return true;
    }
    for (const id of Object.keys(base)) {
      if (base[id] && base[id].category === cat && !seen[id])
        return true;
    }
    return false;
  }

  function nextCustomId() {
    let max = -1;
    const all = (root.s.rows || []).concat(root.s.catalog || []);
    for (const row of all) {
      if (!row || !String(row.id || "").startsWith("custom."))
        continue;
      const number = Number(String(row.id).slice(7));
      if (Number.isFinite(number) && number > max)
        max = number;
    }
    return "custom." + (max + 1);
  }

  function newRowTemplate() {
    return {
      id: "",
      label: "",
      category: "Personalizados",
      chord: "",
      type: "command",
      action: "",
      enabled: false,
      source: "user",
      custom: true,
      favorite: false,
      repeat: false,
      release: "",
      submap: "",
      allow_when_locked: false,
      allow_when_inhibited: false,
      cooldown_ms: 0,
      compact: false,
      issue: "",
      conversion: "",
      review: false
    };
  }

  // ----- actions -----------------------------------------------------------

  function withEditable(action) {
    if (!root.loaded || root.busy)
      return;
    if (root.originalMode) {
      root.pendingAction = action;
      root.profileMode = "consent";
      return;
    }
    action();
  }

  function openProfiles(mode) {
    if (!root.loaded || root.busy)
      return;
    root.editorOpen = false;
    root.keyboardOpen = false;
    root.reviewOpen = false;
    root.pendingAction = null;
    root.profileMode = mode;
  }

  function handleProfilesStarted() {
    const action = root.pendingAction;
    root.pendingAction = null;
    root.profileMode = "";
    if (typeof action === "function")
      Qt.callLater(action);
  }

  function handleProfilesClosed() {
    root.pendingAction = null;
    root.profileMode = "";
  }

  function startNewGated() {
    root.withEditable(function() {
      root.profileMode = "";
      root.keyboardOpen = false;
      root.editingRow = root.newRowTemplate();
      root.editorNew = true;
      root.initialStep = 0;
      root.editorOpen = true;
      root.reviewOpen = false;
      root.hoveredEntry = null;
    });
  }

  function requestEdit(row, unassigned, initialStep) {
    root.withEditable(function() {
      root.profileMode = "";
      root.keyboardOpen = false;
      const current = unassigned ? row : (root.findRow(row.id) || row);
      root.editingRow = Object.assign({}, current);
      root.editorNew = !root.findRow(current.id);
      root.initialStep = Math.max(0, Number(initialStep || 0));
      root.editorOpen = true;
      root.reviewOpen = false;
      root.hoveredEntry = null;
    });
  }

  function acceptEdit(item, resolution) {
    if (!item) {
      root.cancelEdit();
      return;
    }
    const row = Object.assign({}, item);
    if (!row.id)
      row.id = root.nextCustomId();
    if (row.custom === undefined)
      row.custom = root.isCustomRow(row) || (root.editorNew && !root.findRow(row.id));
    root.s.update(row, resolution || "");
    root.editorOpen = false;
    root.editingRow = null;
    root.editorNew = false;
  }

  function cancelEdit() {
    root.editorOpen = false;
    root.editingRow = null;
    root.editorNew = false;
  }

  function toggleFavorite(row) {
    root.withEditable(function() {
      const current = root.findRow(row.id);
      if (!current)
        return;
      const updated = Object.assign({}, current, { favorite: current.favorite !== true });
      root.s.update(updated, "");
    });
  }

  function toggleEnabled(row, next) {
    root.withEditable(function() {
      const current = root.findRow(row.id);
      if (!current)
        return;
      const enabled = next !== undefined ? !!next : current.enabled === false;
      if (enabled && !Chords.normalize(current.chord || "")) {
        root.editingRow = Object.assign({}, current);
        root.editorNew = false;
        root.initialStep = 1;
        root.editorOpen = true;
        return;
      }
      const updated = Object.assign({}, current, { enabled: enabled });
      root.s.update(updated, "");
    });
  }

  function removeRow(row) {
    root.withEditable(function() {
      if (!root.findRow(row.id))
        return;
      root.s.remove(row.id);
    });
  }

  function restoreRow(row) {
    root.withEditable(function() {
      const current = root.findRow(row.id) || row;
      const base = root.baselineMap()[current.id];
      if (base) {
        root.s.update(Object.assign({}, base), "");
        return;
      }
      const fallback = root.catalogMap()[current.id];
      if (fallback && !root.isCustomRow(current)) {
        root.s.update(Object.assign({}, fallback), "");
        return;
      }
      if (root.findRow(current.id))
        root.s.remove(current.id);
    });
  }

  function restoreCategory(cat) {
    root.withEditable(function() {
      const base = root.baselineMap();
      const catalog = root.catalogMap();
      const rows = Array.isArray(root.s.rows) ? root.s.rows : [];
      const result = [];
      const handled = {};
      for (const row of rows) {
        if (!row || row.category !== cat) {
          if (row)
            result.push(row);
          continue;
        }
        handled[row.id] = true;
        if (base[row.id]) {
          result.push(Object.assign({}, base[row.id]));
          continue;
        }
        if (catalog[row.id] && !root.isCustomRow(row)) {
          result.push(Object.assign({}, catalog[row.id]));
          continue;
        }
      }
      for (const id of Object.keys(base)) {
        const original = base[id];
        if (original && original.category === cat && !handled[id])
          result.push(Object.assign({}, original));
      }
      root.s.setRows(result);
    });
  }

  function discardDraft() {
    root.s.discard();
    root.reviewOpen = false;
    root.hoveredEntry = null;
  }

  function applyDraft() {
    if (!root.canApply) {
      if (root.hasConflict)
        root.filter = "conflict";
      return;
    }
    root.s.apply();
  }

  function confirmPending() {
    if (root.busy || String(root.s.pending || "") === "")
      return;
    root.s.request("confirm", { token: root.s.pending });
  }

  function rollbackPending() {
    if (root.busy || String(root.s.pending || "") === "")
      return;
    root.s.request("rollback", { token: root.s.pending });
  }

  function openKeyboard() {
    if (!root.loaded || root.busy)
      return;
    root.keyboardOpen = true;
    root.editorOpen = false;
    root.reviewOpen = false;
    root.profileMode = "";
  }

  function handleKeyboardChosen(value) {
    const chord = Chords.normalize(value || "");
    root.keyboardOpen = false;
    if (chord === "" || !root.loaded || root.busy)
      return;
    for (const row of (root.s.rows || [])) {
      if (row && row.enabled !== false && Chords.normalize(row.chord || "") === chord) {
        root.requestEdit(row, false);
        return;
      }
    }
    for (const row of (root.s.catalog || [])) {
      if (!row || row.enabled === false || Chords.normalize(row.chord || "") !== chord)
        continue;
      const existing = root.findRow(row.id);
      if (existing) {
        root.requestEdit(existing, false);
        return;
      }
      root.requestEdit(row, true);
      return;
    }
    root.withEditable(function() {
      root.profileMode = "";
      const row = root.newRowTemplate();
      row.chord = chord;
      row.enabled = true;
      root.editingRow = row;
      root.editorNew = true;
      root.initialStep = 0;
      root.editorOpen = true;
      root.reviewOpen = false;
      root.hoveredEntry = null;
    });
  }

  function onRowHover(entry, hovered) {
    if (hovered) {
      hoverClear.stop();
      root.hoveredEntry = entry;
      return;
    }
    if (!root.hoveredEntry || !entry || !root.hoveredEntry.row || !entry.row
        || root.hoveredEntry.row.id === entry.row.id)
      hoverClear.restart();
  }

  function statusText() {
    if (root.pendingActive)
      return StudioText.t("Confirm", "Confirmar") + " " + root.remaining + "s";
    if (root.originalMode)
      return StudioText.t("Original", "Original");
    if (root.hasDraftWork)
      return StudioText.t("Draft · not applied", "Rascunho · não aplicado");
    if (root.s.live === true)
      return StudioText.t("Live", "Ativo");
    return StudioText.t("Not applied", "Não aplicado");
  }

  function statusInk() {
    if (root.pendingActive)
      return HydraColor.mTertiary;
    if (root.originalMode)
      return HydraColor.mOnSurfaceVariant;
    if (root.hasDraftWork)
      return HydraColor.mOnSurfaceVariant;
    if (root.s.live === true)
      return HydraColor.mPrimary;
    return HydraColor.mOnSurfaceVariant;
  }

  function statusBackground() {
    if (root.pendingActive)
      return Qt.alpha(HydraColor.mTertiary, 0.16);
    if (root.s.live === true && !root.originalMode && !root.hasDraftWork)
      return Qt.alpha(HydraColor.mPrimary, 0.14);
    return HydraColor.mSurfaceContainerHigh;
  }

  function subtitleText() {
    if (root.originalMode)
      return "";
    return StudioText.t("Compositor and shell shortcuts. Modifier key:", "Atalhos do compositor e do shell. Tecla modificadora:")
           + " " + StudioText.chord("Mod", root.modName);
  }

  // ----- layout ------------------------------------------------------------

  ColumnLayout {
    id: mainColumn
    anchors.fill: parent
    anchors.leftMargin: Style.marginM
    anchors.rightMargin: Style.marginM
    anchors.topMargin: Style.marginS
    anchors.bottomMargin: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.chromeVisible
      spacing: Style.marginM

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: StudioText.t("Shortcuts", "Atalhos")
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          elide: Text.ElideRight
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: root.subtitleText() !== ""
            text: root.subtitleText()
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            maximumLineCount: 2
          }

          Rectangle {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: statusRow.implicitWidth + Style.marginS * 2
            implicitHeight: statusRow.implicitHeight + Style.marginXS
            radius: height / 2
            color: root.statusBackground()
            border.width: Style.borderS
            border.color: Qt.alpha(root.statusInk(), 0.3)

            RowLayout {
              id: statusRow
              anchors.centerIn: parent
              spacing: Style.marginXS

              Rectangle {
                implicitWidth: Math.round(7 * Style.uiScaleRatio)
                implicitHeight: implicitWidth
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                radius: width / 2
                color: root.statusInk()
              }

              NText {
                text: root.statusText()
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightSemiBold
                color: root.statusInk()
                elide: Text.ElideNone
              }
            }
          }
        }
      }

      NButton {
        Layout.alignment: Qt.AlignVCenter
        text: StudioText.t("New shortcut", "Novo atalho")
        icon: "add"
        fontSize: Style.fontSizeM
        iconSize: Style.fontSizeM
        fontWeight: Style.fontWeightSemiBold
        luminous: true
        tooltipText: StudioText.t("Create a shortcut", "Criar um atalho")
        enabled: root.loaded && !root.busy
        onClicked: root.startNewGated()
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginXS
      visible: root.loaded && !root.customOnly

      NButton {
        text: StudioText.t("Profiles", "Perfis")
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        outlined: true
        luminous: true
        enabled: root.loaded && !root.busy
        onClicked: root.openProfiles("profiles")
      }

      NButton {
        text: StudioText.t("History", "Histórico")
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        outlined: true
        luminous: true
        enabled: root.loaded && !root.busy
        onClicked: root.openProfiles("history")
      }

      NButton {
        text: StudioText.t("Sources", "Fontes")
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        outlined: true
        luminous: true
        enabled: root.loaded && !root.busy
        onClicked: root.openProfiles("sources")
      }

      NButton {
        text: StudioText.t("Import", "Importar")
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        outlined: true
        luminous: true
        enabled: root.loaded && !root.busy
        onClicked: root.openProfiles("import")
      }
    }

    NKeyscape {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.preferredHeight: Math.round(135 * Style.uiScaleRatio)
      visible: root.chromeVisible && root.loaded
      chord: root.heroChord
      mod: root.modName
      onKeyboardRequested: root.openKeyboard()
    }

    NText {
      Layout.fillWidth: true
      visible: !root.loaded && String(root.s.error || "") !== ""
      text: root.s.error || ""
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: !root.loaded && root.busy
      text: StudioText.t("Loading shortcuts…", "Carregando atalhos…")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
    }

    NText {
      Layout.fillWidth: true
      visible: root.loaded && String(root.s.error || "") !== ""
      text: root.s.error || ""
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS
      visible: root.loaded && !root.pageOpen && !root.pendingActive
               && (root.originalMode || root.warningsText !== "" || root.sourceChanged || root.hasConflict)

      Rectangle {
        Layout.fillWidth: true
        visible: root.originalMode
        implicitHeight: originalRow.implicitHeight + Style.marginM * 2
        radius: Luminous.radius
        color: Qt.alpha(Luminous.accent, 0.08)
        border.width: Style.borderS
        border.color: Qt.alpha(Luminous.accent, 0.32)

        RowLayout {
          id: originalRow
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.marginM
          anchors.rightMargin: Style.marginM
          spacing: Style.marginM

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: StudioText.t("Original profile. Create your own profile to customize shortcuts.",
                               "Perfil original. Crie seu próprio perfil para personalizar os atalhos.")
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NButton {
            text: StudioText.t("Create profile", "Criar perfil")
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            fontWeight: Style.fontWeightSemiBold
            luminous: true
            enabled: root.loaded && !root.busy
            onClicked: root.openProfiles("consent")
          }
        }
      }

      Rectangle {
        Layout.fillWidth: true
        visible: !root.originalMode && (root.warningsText !== "" || root.sourceChanged || root.hasConflict)
        implicitHeight: warningsRow.implicitHeight + Style.marginM * 2
        radius: Luminous.radius
        color: root.hasConflict ? Qt.alpha(HydraColor.mError, 0.08) : Qt.alpha(HydraColor.mTertiary, 0.08)
        border.width: Style.borderS
        border.color: root.hasConflict ? Qt.alpha(HydraColor.mError, 0.35) : Qt.alpha(HydraColor.mTertiary, 0.32)

        RowLayout {
          id: warningsRow
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.marginM
          anchors.rightMargin: Style.marginM
          spacing: Style.marginS

          NIcon {
            icon: "warning"
            pointSize: Style.fontSizeM
            color: root.hasConflict ? HydraColor.mError : HydraColor.mTertiary
            Layout.alignment: Qt.AlignVCenter
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: {
              const parts = [];
              if (root.warningsText !== "")
                parts.push(root.warningsText);
              if (root.sourceChanged)
                parts.push(StudioText.t("Source files changed outside the Studio.", "Arquivos de origem alterados fora do Studio."));
              if (root.hasConflict)
                parts.push(StudioText.t("There are shortcut conflicts to resolve before applying.", "Há conflitos de combinação para resolver antes de aplicar."));
              return parts.join(" · ");
            }
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NButton {
            visible: root.hasConflict
            text: StudioText.t("Review", "Revisar")
            fontSize: Style.fontSizeXS
            iconSize: Style.fontSizeXS
            fontWeight: Style.fontWeightMedium
            outlined: true
            luminous: true
            enabled: root.loaded && !root.busy
            onClicked: root.filter = "conflict"
          }

          NButton {
            visible: root.sourceChanged
            text: StudioText.t("Refresh", "Recarregar")
            fontSize: Style.fontSizeXS
            iconSize: Style.fontSizeXS
            fontWeight: Style.fontWeightMedium
            outlined: true
            luminous: true
            enabled: root.loaded && !root.busy
            onClicked: root.s.refresh()
          }
        }
      }
    }

    ShortcutToolbar {
      Layout.fillWidth: true
      visible: root.chromeVisible
      categories: root.categories
      category: root.category
      filters: root.filterDefs
      filter: root.filter
      busy: root.busy || !root.loaded
      onSearchEdited: text => root.query = text
      onCategorySelected: value => root.category = value
      onFilterSelected: value => root.filter = value
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: root.pendingActive ? 60 : 120
      clip: true

      Item {
        id: listHost
        anchors.fill: parent
        visible: !root.pageOpen

        ListView {
          id: list
          anchors.fill: parent
          clip: true
          spacing: 0
          boundsBehavior: Flickable.StopAtBounds
          reuseItems: true
          cacheBuffer: 600
          model: root.buildModel()

          ScrollBar.vertical: ScrollBar {
            id: listScroll
            policy: ScrollBar.AsNeeded
            width: Math.round(6 * Style.uiScaleRatio)
            contentItem: Rectangle {
              implicitWidth: Math.round(6 * Style.uiScaleRatio)
              radius: width / 2
              color: listScroll.pressed ? HydraColor.mOnSurfaceVariant : Qt.alpha(HydraColor.mOnSurfaceVariant, 0.35)
            }
            background: null
          }

          delegate: Item {
            id: delegateRoot
            required property var modelData

            width: ListView.view ? ListView.view.width : 0
            implicitHeight: modelData.header === true ? (headerRow.implicitHeight + Style.marginM) : rowItem.implicitHeight

            Item {
              id: headerItem
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              visible: delegateRoot.modelData.header === true
              implicitHeight: headerRow.implicitHeight + Style.marginM

              RowLayout {
                id: headerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: Style.marginM
                anchors.rightMargin: Style.marginM
                spacing: Style.marginS

                NText {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  text: delegateRoot.modelData.sectionDisplay !== undefined
                        ? String(delegateRoot.modelData.sectionDisplay)
                        : String(delegateRoot.modelData.section || "")
                  pointSize: Style.fontSizeS
                  font.weight: Style.fontWeightSemiBold
                  color: HydraColor.mOnSurfaceVariant
                  elide: Text.ElideRight
                }

                NText {
                  visible: Number(delegateRoot.modelData.count || 0) > 0
                  text: String(delegateRoot.modelData.count || 0)
                  pointSize: Style.fontSizeXS
                  color: HydraColor.mOnSurfaceVariant
                }

                NButton {
                  visible: !delegateRoot.modelData.unassigned && !root.originalMode
                           && root.categoryHasChanges(String(delegateRoot.modelData.section || ""))
                  text: StudioText.t("Restore category", "Restaurar categoria")
                  fontSize: Style.fontSizeXS
                  iconSize: Style.fontSizeXS
                  fontWeight: Style.fontWeightMedium
                  outlined: true
                  luminous: true
                  enabled: !root.busy
                  onClicked: root.restoreCategory(String(delegateRoot.modelData.section || ""))
                }
              }
            }

            ShortcutListRow {
              id: rowItem
              anchors.left: parent.left
              anchors.right: parent.right
              visible: delegateRoot.modelData.header !== true
              row: delegateRoot.modelData.row || ({})
              mod: String(root.s.mod || "Super")
              meta: delegateRoot.modelData.meta || ""
              modified: delegateRoot.modelData.modified === true
              restorable: delegateRoot.modelData.restorable === true
              conflict: delegateRoot.modelData.conflict === true
              imported: delegateRoot.modelData.imported === true
              issueText: delegateRoot.modelData.issueText || ""
              unassigned: delegateRoot.modelData.unassigned === true
              busy: root.busy || !root.loaded
              customOnly: root.customOnly
              originalMode: root.originalMode
              onEditRequested: root.requestEdit(delegateRoot.modelData.row, delegateRoot.modelData.unassigned === true, 0)
              onChordEditRequested: root.requestEdit(delegateRoot.modelData.row, delegateRoot.modelData.unassigned === true, 1)
              onBehaviorEditRequested: root.requestEdit(delegateRoot.modelData.row, delegateRoot.modelData.unassigned === true, 2)
              onFavoriteRequested: root.toggleFavorite(delegateRoot.modelData.row)
              onToggleRequested: next => root.toggleEnabled(delegateRoot.modelData.row, next)
              onRemoveRequested: root.removeRow(delegateRoot.modelData.row)
              onRestoreRequested: root.restoreRow(delegateRoot.modelData.row)
              onHoverChanged: hovered => root.onRowHover(delegateRoot.modelData, hovered)
            }
          }
        }

        NText {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.marginL
          anchors.rightMargin: Style.marginL
          visible: list.count === 0 && root.loaded && !root.busy
          horizontalAlignment: Text.AlignHCenter
          text: root.filter === "unassigned"
                ? StudioText.t("Every available action already has a shortcut.", "Todas as ações disponíveis já têm uma combinação.")
                : StudioText.t("No shortcuts match the current search and filters.", "Nenhum atalho corresponde à busca e aos filtros atuais.")
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

      }

      Item {
        id: reviewHost
        anchors.fill: parent
        visible: root.reviewOpen

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginS

            NButton {
              text: StudioText.t("Back", "Voltar")
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeS
              fontWeight: Style.fontWeightMedium
              outlined: true
              luminous: true
              onClicked: root.reviewOpen = false
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("Differences to apply", "Diferenças a aplicar")
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              elide: Text.ElideRight
            }
          }

          ShortcutListDiff {
            Layout.fillWidth: true
            Layout.fillHeight: true
            diffs: root.diffs
          }
        }
      }

      Item {
        id: keyboardHost
        anchors.fill: parent
        visible: root.keyboardOpen

        ColumnLayout {
          anchors.fill: parent
          spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginS

            NButton {
              text: StudioText.t("Back", "Voltar")
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeS
              fontWeight: Style.fontWeightMedium
              outlined: true
              luminous: true
              onClicked: root.keyboardOpen = false
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("Shortcut keyboard map", "Mapa de teclado das combinações")
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              elide: Text.ElideRight
            }
          }

          NScrollView {
            id: keyboardScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ColumnLayout {
              width: keyboardScroll.availableWidth
              spacing: Style.marginS

              NVirtualKeyboard {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                chord: ""
                mod: String(root.s.mod || "Super")
                rows: root.s.rows || []
                submap: ""
                onChosen: value => root.handleKeyboardChosen(value)
              }

              Item {
                Layout.preferredHeight: Style.marginM
              }
            }
          }
        }
      }

      NScrollView {
        id: pageScroll
        anchors.fill: parent
        visible: root.profileMode !== ""
        clip: true

        ColumnLayout {
          width: pageScroll.availableWidth
          spacing: 0

          Loader {
            id: profilesLoader
            Layout.fillWidth: true
            active: root.profileMode !== ""
            visible: active
            sourceComponent: Component {
              ShortcutProfiles {
                mode: root.profileMode
                onClosed: root.handleProfilesClosed()
                onStarted: root.handleProfilesStarted()
              }
            }
          }

          Item {
            Layout.preferredHeight: Style.marginM
          }
        }
      }

      Loader {
        id: editorLoader
        anchors.fill: parent
        visible: root.editorOpen
        active: root.editorOpen
        z: 1
        sourceComponent: Component {
          ShortcutEditor {
            row: root.editingRow
            customOnly: root.customOnly
            initialStep: root.initialStep
            onAccepted: function(item, resolution) {
              root.acceptEdit(item, resolution);
            }
            onCancelled: root.cancelEdit()
          }
        }
      }
    }

    Rectangle {
      id: actionBar
      Layout.fillWidth: true
      visible: root.pendingActive || (root.chromeVisible && root.hasDraftWork)
      implicitHeight: barLayout.implicitHeight + Style.marginM * 2
      radius: Luminous.radius
      color: Luminous.surface
      border.width: Style.borderS
      border.color: Luminous.outline

      ColumnLayout {
        id: barLayout
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginS

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.pendingActive
          spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NIcon {
              icon: "warning"
              pointSize: Style.fontSizeM
              color: HydraColor.mTertiary
              Layout.alignment: Qt.AlignTop
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: StudioText.t("Applied provisionally. Confirm within", "Aplicado provisoriamente. Confirme em")
                    + " " + root.remaining + "s "
                    + StudioText.t("or the change is rolled back.", "ou a alteração será revertida.")
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              color: HydraColor.mOnSurface
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            NButton {
              text: StudioText.t("Confirm", "Confirmar")
              icon: "check"
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeS
              fontWeight: Style.fontWeightSemiBold
              luminous: true
              enabled: !root.busy && String(root.s.pending || "") !== ""
              onClicked: root.confirmPending()
            }

            NButton {
              text: StudioText.t("Cancel", "Cancelar")
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeS
              fontWeight: Style.fontWeightSemiBold
              luminous: true
              backgroundColor: HydraColor.mError
              textColor: HydraColor.mOnError
              hoverColor: HydraColor.mError
              textHoverColor: HydraColor.mOnError
              enabled: !root.busy && String(root.s.pending || "") !== ""
              onClicked: root.rollbackPending()
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: !root.pendingActive && root.hasDraftWork
          spacing: Style.marginM

          NTextInput {
            id: nameField
            Layout.preferredWidth: Math.min(300 * Style.uiScaleRatio, Math.max(140, root.width * 0.4))
            Layout.maximumWidth: 320 * Style.uiScaleRatio
            minimumInputWidth: 120
            label: ""
            description: ""
            placeholderText: StudioText.t("Profile name", "Nome do perfil")
            showClearButton: false
            enabled: root.s.editable
            text: root.s.name || ""
            onEditingFinished: {
              const value = nameField.text.trim();
              if (value === "") {
                nameField.text = root.s.name || "";
              } else if (value !== (root.s.name || "")) {
                root.s.name = value;
              }
            }
          }

          Item {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
          }

          NText {
            text: root.changeCount > 0
                  ? StudioText.t("Changes:", "Alterações:") + " " + root.changeCount
                  : (root.s.dirty === true ? StudioText.t("Unsaved changes", "Alterações não salvas")
                                           : StudioText.t("No changes", "Sem alterações"))
            pointSize: Style.fontSizeS
            font.weight: root.s.dirty === true ? Style.fontWeightSemiBold : Style.fontWeightMedium
            color: root.s.dirty === true ? Luminous.accent : HydraColor.mOnSurfaceVariant
            Layout.alignment: Qt.AlignVCenter
            elide: Text.ElideNone
          }
        }

        Flow {
          Layout.fillWidth: true
          visible: !root.pendingActive && root.hasDraftWork
          spacing: Style.marginS

          NButton {
            text: StudioText.t("Undo", "Desfazer")
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            luminous: true
            enabled: !root.busy && root.s.canUndo === true
            onClicked: root.s.undo()
          }

          NButton {
            text: StudioText.t("Redo", "Refazer")
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            luminous: true
            enabled: !root.busy && root.s.canRedo === true
            onClicked: root.s.redo()
          }

          NButton {
            text: StudioText.t("Discard", "Descartar")
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            luminous: true
            enabled: !root.busy && root.s.dirty === true
            onClicked: root.discardDraft()
          }

          NButton {
            text: StudioText.t("Review differences", "Revisar diferenças")
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            luminous: true
            enabled: !root.busy && root.changeCount > 0
            onClicked: root.reviewOpen = true
          }

          NButton {
            text: StudioText.t("Apply", "Aplicar")
            icon: "check"
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            fontWeight: Style.fontWeightSemiBold
            luminous: true
            enabled: root.canApply
            tooltipText: root.hasConflict
                         ? StudioText.t("Resolve the conflicts before applying.", "Resolva os conflitos antes de aplicar.")
                         : ""
            onClicked: root.applyDraft()
          }
        }
      }
    }
  }
}
