.pragma library

// Pure helpers for the live workspace/layout/overview/corner guides.

var LAYOUT_MODES = ["scrolling", "dwindle", "master", "stacking"];

var ACTION_LABEL_KEYS = {
  "overview-toggle": "panels.umbriel.picker-description-overview-toggle",
  "overview-open": "panels.umbriel.picker-description-overview-open",
  "overview-close": "panels.umbriel.picker-description-overview-close",
  "workspace-next": "panels.umbriel.picker-description-workspace-next",
  "workspace-previous": "panels.umbriel.picker-description-workspace-previous",
  "workspace-switch": "panels.umbriel.picker-description-workspace-switch",
  "scratchpad-toggle": "panels.umbriel.picker-description-scratchpad-toggle",
  "window-close": "panels.umbriel.picker-description-window-close",
  "window-toggle-floating": "panels.umbriel.picker-description-window-toggle-floating",
  "window-toggle-fullscreen": "panels.umbriel.picker-description-window-toggle-fullscreen",
  "cheatsheet-toggle": "panels.umbriel.picker-description-cheatsheet-toggle"
};

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function trimmed(value) {
  return typeof value === "string" ? value.trim() : "";
}

function layoutMode(value) {
  return LAYOUT_MODES.indexOf(value) >= 0 ? value : "scrolling";
}

function layoutModeLabelKey(value) {
  return "studioRules.layout-mode-" + layoutMode(value);
}

// Summarizes the layout draft's workspace rules without changing them. Named
// entries create workspaces; positional entries only assign behavior to
// whichever workspace sits at that position.
function workspacePlan(draft) {
  const layout = isPlainObject(draft) && isPlainObject(draft.layout) ? draft.layout : {};
  const fallback = layoutMode(layout.mode);
  const list = isPlainObject(draft) && Array.isArray(draft.workspace) ? draft.workspace : [];
  const entries = [];
  let created = 0;
  let assigned = 0;
  for (let index = 0; index < list.length; ++index) {
    const item = isPlainObject(list[index]) ? list[index] : {};
    const named = item.name !== undefined || item.index === undefined;
    const ownLayout = isPlainObject(item.layout) ? item.layout : {};
    const ownMode = typeof ownLayout.mode === "string" && LAYOUT_MODES.indexOf(ownLayout.mode) >= 0
      ? ownLayout.mode
      : "";
    if (named)
      ++created;
    else
      ++assigned;
    entries.push({
      index: index,
      kind: named ? "create" : "assign",
      named: named,
      name: trimmed(item.name),
      position: typeof item.index === "number" ? item.index : 0,
      hasOwnMode: ownMode !== "",
      ownMode: ownMode,
      effectiveMode: ownMode !== "" ? ownMode : fallback,
      output: named ? trimmed(item.home_output) : trimmed(item.output),
      order: named && typeof item.order === "number" ? item.order : null,
      persistent: named ? item.persistent !== false : null
    });
  }
  return {
    defaultMode: fallback,
    created: created,
    assigned: assigned,
    entries: entries
  };
}

// Mirrors umbriel_settings.py: at least two unique printable ASCII keys in
// 0x21..0x7e, compared case-insensitively.
function validateShortcutKeys(value) {
  const text = typeof value === "string" ? value : "";
  const keys = [];
  const seen = {};
  for (let index = 0; index < text.length; ++index) {
    const character = text.charAt(index);
    const code = text.charCodeAt(index);
    if (code < 0x21 || code > 0x7e)
      return { valid: false, error: "printable", keys: keys, duplicate: "" };
    const lower = character.toLowerCase();
    if (Object.prototype.hasOwnProperty.call(seen, lower))
      return { valid: false, error: "duplicate", keys: keys, duplicate: character };
    seen[lower] = true;
    keys.push(character);
  }
  if (text.length < 2)
    return { valid: false, error: "short", keys: keys, duplicate: "" };
  return { valid: true, error: "", keys: keys, duplicate: "" };
}

function keyForWorkspace(value, workspaceNumber) {
  const text = typeof value === "string" ? value : "";
  const index = workspaceNumber - 1;
  return index >= 0 && index < text.length ? text.charAt(index) : "";
}

function actionParts(value) {
  const text = trimmed(value);
  if (text === "")
    return { base: "", argument: "", labelKey: "" };
  const match = text.match(/^(\S+)(?:\s+([\s\S]*))?$/);
  const base = match ? match[1] : text;
  const argument = match && match[2] ? match[2] : "";
  return {
    base: base,
    argument: argument,
    labelKey: Object.prototype.hasOwnProperty.call(ACTION_LABEL_KEYS, base) ? ACTION_LABEL_KEYS[base] : ""
  };
}
