.pragma library

// Pure helpers owned by the Hydra gradient border editor. The editor writes a
// normal Studio border preset whose palette is enabled and whose shader points
// to one of the bundled native Umbriel GLSL assets in Assets/Umbriel/Effects.

const ASSET_PREFIX = "/Assets/Umbriel/Effects/border/";
const PRESET_BASE_NAME = "hydra-gradient";
const DEFAULT_DIRECTION = "perimeter";

const DIRECTIONS = [
  { key: "horizontal", file: "hydra-gradient-horizontal/shader.glsl", icon: "arrows-horizontal", labelKey: "panels.umbriel.border-gradient.directionHorizontal" },
  { key: "vertical", file: "hydra-gradient-vertical/shader.glsl", icon: "arrows-vertical", labelKey: "panels.umbriel.border-gradient.directionVertical" },
  { key: "diagonal", file: "hydra-gradient-diagonal/shader.glsl", icon: "arrows-diagonal", labelKey: "panels.umbriel.border-gradient.directionDiagonal" },
  { key: "perimeter", file: "hydra-gradient-perimeter/shader.glsl", icon: "border-style", labelKey: "panels.umbriel.border-gradient.directionPerimeter" }
];

const STOPS = [
  { key: "accent_primary", labelKey: "panels.umbriel.border-gradient.stopPrimary" },
  { key: "accent_secondary", labelKey: "panels.umbriel.border-gradient.stopSecondary" },
  { key: "warning", labelKey: "panels.umbriel.border-gradient.stopWarning" },
  { key: "error", labelKey: "panels.umbriel.border-gradient.stopError" }
];

const COLOR_PATTERN = /^#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?$/;

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function normalizeShaderPath(value) {
  return String(value === undefined || value === null ? "" : value)
    .trim()
    .replace(/\\/g, "/")
    .replace(/\/+/g, "/");
}

function assetBase(shellDir) {
  return String(shellDir === undefined || shellDir === null ? "" : shellDir).replace(/\/+$/, "") + ASSET_PREFIX;
}

function normalizeDirection(key) {
  for (const direction of DIRECTIONS) {
    if (direction.key === key)
      return direction;
  }
  return DIRECTIONS[DIRECTIONS.length - 1];
}

function shaderPath(shellDir, directionKey) {
  return assetBase(shellDir) + normalizeDirection(directionKey).file;
}

function shaderInfo(shader, shellDir) {
  const path = normalizeShaderPath(shader);
  if (path === "")
    return null;
  const base = normalizeShaderPath(assetBase(shellDir));
  if (path.indexOf(base) === 0) {
    const relative = path.slice(base.length);
    for (const direction of DIRECTIONS) {
      if (relative === direction.file)
        return { direction: direction.key };
    }
  }
  const suffix = /\/Assets\/Umbriel\/Effects\/border\/(hydra-gradient-(horizontal|vertical|diagonal|perimeter)\/shader\.glsl)$/.exec(path);
  if (!suffix)
    return null;
  const matched = suffix[1];
  for (const direction of DIRECTIONS) {
    if (matched === direction.file)
      return { direction: direction.key };
  }
  return null;
}

function isGradientShader(shader, shellDir) {
  return shaderInfo(shader, shellDir) !== null;
}

function directionForShader(shader, shellDir) {
  const info = shaderInfo(shader, shellDir);
  return info ? info.direction : DEFAULT_DIRECTION;
}

function presetMap(draft) {
  const effects = isObject(draft) && isObject(draft.effects) ? draft.effects : null;
  const presets = effects && isObject(effects.preset) ? effects.preset : null;
  return presets || ({});
}

function poolMap(draft) {
  const effects = isObject(draft) && isObject(draft.effects) ? draft.effects : null;
  const pools = effects && isObject(effects.pool) ? effects.pool : null;
  return pools || ({});
}

function matchesGradientPreset(preset, shellDir) {
  return isObject(preset) && preset.kind === "border" && preset.palette === true &&
    typeof preset.shader === "string" && isGradientShader(preset.shader, shellDir);
}

function gradientPresetEntry(name, preset, source, shellDir) {
  if (!matchesGradientPreset(preset, shellDir))
    return null;
  return {
    name: name.trim(),
    rawName: name,
    preset: preset,
    source: source,
    direction: directionForShader(preset.shader, shellDir)
  };
}

function discoverPresetList(discoveredPresets) {
  const out = [];
  if (!Array.isArray(discoveredPresets))
    return out;
  for (const entry of discoveredPresets) {
    if (!isObject(entry) || typeof entry.name !== "string" || !isObject(entry.preset))
      continue;
    const name = entry.name.trim();
    if (name === "")
      continue;
    out.push({ name: name, preset: entry.preset });
  }
  return out;
}

// Active wins over fallback; even a non-gradient draft shadows its include.
function gradientPreset(draft, discoveredPresets, shellDir, activeName) {
  const map = presetMap(draft);
  const active = String(activeName ?? "").trim();
  const names = Object.create(null);
  for (const key of Object.keys(map))
    names[key.trim()] = key;
  let fallback = null;
  for (const name of Object.keys(names).sort()) {
    if (!name || (fallback && name !== active))
      continue;
    const raw = names[name];
    const entry = gradientPresetEntry(raw, map[raw], "draft", shellDir);
    if (entry && name === active)
      return entry;
    if (entry)
      fallback = entry;
  }
  for (const item of discoverPresetList(discoveredPresets)) {
    if (item.name in names || (fallback && item.name !== active))
      continue;
    const entry = gradientPresetEntry(item.name, item.preset, "external", shellDir);
    if (entry && item.name === active)
      return entry;
    if (entry)
      fallback = entry;
  }
  return fallback;
}

function takenNames(draft, discoveredPresets) {
  const taken = Object.create(null);
  for (const name of Object.keys(presetMap(draft)))
    taken[name.trim()] = true;
  for (const name of Object.keys(poolMap(draft)))
    taken[name.trim()] = true;
  for (const entry of discoverPresetList(discoveredPresets))
    taken[entry.name] = true;
  return taken;
}

function freePresetName(draft, discoveredPresets) {
  const taken = takenNames(draft, discoveredPresets);
  if (!taken[PRESET_BASE_NAME])
    return PRESET_BASE_NAME;
  for (let index = 2; ; ++index) {
    const candidate = PRESET_BASE_NAME + "-" + String(index);
    if (!taken[candidate])
      return candidate;
  }
}

function defaultPreset(shellDir, directionKey) {
  return {
    kind: "border",
    shader: shaderPath(shellDir, directionKey || DEFAULT_DIRECTION),
    palette: true,
    padding: 24,
    speed: 1.0,
    animated: true,
    light: { spread: 48, intensity: 1.0, threshold: 0.45 }
  };
}

function normalizeColor(value) {
  const text = String(value === undefined || value === null ? "" : value).trim();
  if (!COLOR_PATTERN.test(text))
    return "";
  return (text.length === 7 ? text + "ff" : text).toLowerCase();
}

function stopOverride(draft, key) {
  const colors = isObject(draft) && isObject(draft.colors) ? draft.colors : null;
  if (!colors || typeof colors[key] !== "string")
    return "";
  return normalizeColor(colors[key]);
}

function stopLabelKey(key) {
  for (const stop of STOPS) {
    if (stop.key === key)
      return stop.labelKey;
  }
  return key;
}

