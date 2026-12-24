.pragma library

// Pure diff and risk classification for the global pending-changes bar.
// Everything is derived from committed/draft snapshots so the summary and
// confirmation stay identical regardless of which Settings page is open.

var STUDIO_AREAS = {
  "areas": {
    "layout": "settings.sidebar.layout",
    "workspace": "settings.sidebar.layout",
    "window_rule": "studio.tab-rules",
    "layer_rule": "settings.sidebar.layers",
    "scratchpad": "settings.sidebar.pads",
    "animation": "settings.sidebar.animations",
    "colors": "settings.sidebar.decoration",
    "effects": "settings.sidebar.effects",
    "global_shortcuts": "studio.tab-permissions",
    "security_context_rule": "studio.tab-permissions",
    "keybinds": "settings.sidebar.pads",
    "general": {
      "autostart": "panels.umbriel.pending.area.commands",
      "default": "panels.umbriel.pending.area.general"
    },
    "events": {
      "default": "panels.umbriel.pending.area.commands"
    },
    "environment": "panels.umbriel.pending.area.environment",
    "drm": "panels.umbriel.pending.area.drm",
    "output": "panels.umbriel.pending.area.output",
    "appearance": {
      "shadow": "settings.sidebar.effects",
      "blur": "settings.sidebar.effects",
      "default": "settings.sidebar.decoration"
    },
    "input": {
      "keyboard": "settings.sidebar.keyboard",
      "mouse": "settings.sidebar.mouse",
      "touchpad": "settings.sidebar.touchpad",
      "cursor": "settings.sidebar.cursor",
      "tablet": "settings.sidebar.special",
      "touch": "settings.sidebar.special",
      "device": "settings.sidebar.special",
      "default": "settings.sidebar.cursor"
    }
  }
};

var RISK_MESSAGE_KEYS = {
  "commands": "panels.umbriel.pending.risk.commands",
  "drm": "panels.umbriel.pending.risk.drm",
  "environment": "panels.umbriel.pending.risk.environment",
  "restart": "panels.umbriel.pending.risk.restart"
};

function studioAreaLabels() {
  return STUDIO_AREAS;
}

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function canonical(value) {
  if (Array.isArray(value))
    return "[" + value.map(canonical).join(",") + "]";
  if (isPlainObject(value)) {
    const keys = Object.keys(value).sort();
    const parts = [];
    for (const key of keys)
      parts.push(JSON.stringify(key) + ":" + canonical(value[key]));
    return "{" + parts.join(",") + "}";
  }
  if (value === undefined)
    return "undefined";
  return JSON.stringify(value);
}

function collectLeaves(value, prefix, out) {
  if (isPlainObject(value)) {
    const keys = Object.keys(value);
    if (keys.length === 0) {
      if (prefix.length > 0)
        out.push({ path: prefix, value: value });
      return;
    }
    for (const key of keys)
      collectLeaves(value[key], prefix.concat([key]), out);
    return;
  }
  if (prefix.length > 0)
    out.push({ path: prefix, value: value });
}

function leafMap(value) {
  const map = {};
  if (!isPlainObject(value))
    return map;
  const leaves = [];
  collectLeaves(value, [], leaves);
  for (const leaf of leaves)
    map[JSON.stringify(leaf.path)] = leaf;
  return map;
}

function changedLeaves(before, after) {
  const left = leafMap(before);
  const right = leafMap(after);
  const keys = {};
  for (const key of Object.keys(left))
    keys[key] = true;
  for (const key of Object.keys(right))
    keys[key] = true;
  const changes = [];
  for (const key of Object.keys(keys).sort()) {
    const oldLeaf = left[key];
    const newLeaf = right[key];
    const oldValue = oldLeaf ? oldLeaf.value : undefined;
    const newValue = newLeaf ? newLeaf.value : undefined;
    if (canonical(oldValue) === canonical(newValue))
      continue;
    changes.push({
      path: newLeaf ? newLeaf.path : oldLeaf.path,
      before: oldValue,
      after: newValue
    });
  }
  return changes;
}

function areaLabelKey(areasMap, path) {
  if (!isPlainObject(areasMap) || path.length === 0)
    return "";
  const domain = path[0];
  if (!Object.prototype.hasOwnProperty.call(areasMap, domain))
    return "";
  const spec = areasMap[domain];
  if (typeof spec === "string")
    return spec;
  if (!isPlainObject(spec))
    return "";
  for (let length = path.length - 1; length >= 1; --length) {
    const candidate = path.slice(1, length + 1).join(".");
    if (Object.prototype.hasOwnProperty.call(spec, candidate)
        && typeof spec[candidate] === "string")
      return spec[candidate];
  }
  return typeof spec["default"] === "string" ? spec["default"] : "";
}

function changedAreas(before, after, areasMap, translate) {
  const map = isPlainObject(areasMap) ? areasMap : {};
  const tr = typeof translate === "function" ? translate : function (key) { return key; };
  const byDomain = {};
  for (const change of changedLeaves(before, after)) {
    const domain = change.path[0];
    if (!byDomain[domain])
      byDomain[domain] = [];
    byDomain[domain].push(change.path);
  }
  const seenKeys = {};
  const seenText = {};
  const result = [];
  function add(key) {
    if (!key || seenKeys[key])
      return;
    seenKeys[key] = true;
    const text = String(tr(key));
    if (text === "" || seenText[text])
      return;
    seenText[text] = true;
    result.push(text);
  }
  for (const domain of Object.keys(map)) {
    const paths = byDomain[domain];
    if (!paths)
      continue;
    for (const path of paths)
      add(areaLabelKey(map, path));
  }
  return result;
}

function risks(before, after) {
  const flags = {};
  for (const change of changedLeaves(before, after)) {
    const path = change.path;
    const domain = path[0];
    if (domain === "general" || domain === "events" || domain === "drm"
        || domain === "environment" || domain === "output") {
      flags.restart = true;
    }
    if ((domain === "general" && path[1] === "autostart") || domain === "events")
      flags.commands = true;
    if (domain === "drm")
      flags.drm = true;
    if (domain === "environment")
      flags.environment = true;
  }
  const ordered = [];
  if (flags.commands)
    ordered.push("commands");
  if (flags.drm)
    ordered.push("drm");
  if (flags.environment)
    ordered.push("environment");
  if (flags.restart)
    ordered.push("restart");
  return ordered;
}

function requiresConfirmation(before, after) {
  return risks(before, after).length > 0;
}

function riskMessageKey(risk) {
  const name = String(risk);
  return Object.prototype.hasOwnProperty.call(RISK_MESSAGE_KEYS, name) ? RISK_MESSAGE_KEYS[name] : "";
}

function riskMessageKeys(risksList) {
  const keys = [];
  const list = Array.isArray(risksList) ? risksList : [];
  for (const risk of list) {
    const key = riskMessageKey(risk);
    if (key !== "")
      keys.push(key);
  }
  return keys;
}
