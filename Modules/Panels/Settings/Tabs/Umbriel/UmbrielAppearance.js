.pragma library

// Helpers owned by the Umbriel Appearance border-color editor: live template
// parsing, effective border resolution and real palette-enabled border presets.

const BORDER_KEYS = ["focused", "unfocused", "outer"];
const PALETTE_KEYS = ["accent_primary", "accent_secondary", "warning", "error"];
const COLOR_PATTERN = /^#(?:[0-9a-fA-F]{6})(?:[0-9a-fA-F]{2})?$/;

function isObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function normalizeColor(value) {
  const text = String(value === undefined || value === null ? "" : value).trim();
  if (!COLOR_PATTERN.test(text))
    return "";
  if (text.length === 7)
    return (text + "ff").toLowerCase();
  return text.toLowerCase();
}

function colorToCss(color) {
  if (!color || typeof color !== "object")
    return "#000000ff";
  function byte(channel) {
    const number = Number(channel);
    if (!Number.isFinite(number))
      return "00";
    return Math.max(0, Math.min(255, Math.round(number * 255))).toString(16).padStart(2, "0");
  }
  return "#" + byte(color.r) + byte(color.g) + byte(color.b) + byte(color.a === undefined ? 1 : color.a);
}

function stripTomlComment(line) {
  let quote = "";
  let escaped = false;
  for (let index = 0; index < line.length; ++index) {
    const character = line.charAt(index);
    if (quote !== "") {
      if (escaped) {
        escaped = false;
      } else if (character === "\\" && quote === "\"") {
        escaped = true;
      } else if (character === quote) {
        quote = "";
      }
      continue;
    }
    if (character === "\"" || character === "'") {
      quote = character;
      continue;
    }
    if (character === "#")
      return line.slice(0, index);
  }
  return line;
}

function unquoteKey(value) {
  const text = String(value || "").trim();
  if (text.length >= 2 && ((text.charAt(0) === "\"" && text.charAt(text.length - 1) === "\"") ||
      (text.charAt(0) === "'" && text.charAt(text.length - 1) === "'")))
    return text.slice(1, -1);
  return text;
}

function sectionPath(line) {
  const match = /^\s*\[\s*([^\]]+?)\s*\]\s*$/.exec(line);
  if (!match)
    return null;
  return match[1].split(".").map(part => unquoteKey(part)).join(".");
}

function parseValue(raw) {
  let text = stripTomlComment(raw).trim();
  if (text.length >= 2 && text.charAt(0) === "\"" && text.charAt(text.length - 1) === "\"") {
    try {
      return JSON.parse(text);
    } catch (error) {
      return null;
    }
  }
  if (text.length >= 2 && text.charAt(0) === "'" && text.charAt(text.length - 1) === "'")
    return text.slice(1, -1);
  return text;
}

function parseInlineTable(raw) {
  let text = stripTomlComment(raw).trim();
  if (text.charAt(0) !== "{" || text.charAt(text.length - 1) !== "}")
    return null;
  text = text.slice(1, -1);
  const result = {};
  let start = 0;
  let quote = "";
  let escaped = false;
  let depth = 0;
  function consume(part) {
    const separator = part.indexOf("=");
    if (separator < 0)
      return;
    const key = unquoteKey(part.slice(0, separator));
    const value = parseValue(part.slice(separator + 1));
    if (key !== "" && value !== null)
      result[key] = String(value);
  }
  for (let index = 0; index <= text.length; ++index) {
    const character = index < text.length ? text.charAt(index) : ",";
    if (quote !== "") {
      if (escaped)
        escaped = false;
      else if (character === "\\" && quote === "\"")
        escaped = true;
      else if (character === quote)
        quote = "";
      continue;
    }
    if (character === "\"" || character === "'") {
      quote = character;
      continue;
    }
    if (character === "{")
      depth += 1;
    else if (character === "}")
      depth = Math.max(0, depth - 1);
    if (character === "," && depth === 0) {
      consume(text.slice(start, index));
      start = index + 1;
    }
  }
  return result;
}

// Parses only the template roles the appearance editor consumes from the
// rendered umbriel.toml output (or the committed Hydra theme fragment).
function parseTemplateColors(text) {
  const result = {
    border: {},
    palette: {},
    hasBorder: false
  };
  const source = String(text === undefined || text === null ? "" : text);
  if (source.trim() === "")
    return result;
  let section = "";
  const lines = source.split(/\r?\n/);
  for (const line of lines) {
    const clean = stripTomlComment(line.replace(/^# Hydra inherited: /, "")).trim();
    if (clean === "")
      continue;
    const path = sectionPath(clean);
    if (path !== null) {
      section = path;
      continue;
    }
    const separator = clean.indexOf("=");
    if (separator < 0)
      continue;
    const key = unquoteKey(clean.slice(0, separator));
    const rawValue = clean.slice(separator + 1);
    if (section === "colors.border" && BORDER_KEYS.indexOf(key) !== -1) {
      const value = normalizeColor(parseValue(rawValue));
      if (value !== "") {
        result.border[key] = value;
        result.hasBorder = true;
      }
    } else if (section === "colors" && PALETTE_KEYS.indexOf(key) !== -1) {
      const value = normalizeColor(parseValue(rawValue));
      if (value !== "")
        result.palette[key] = value;
    } else if (section === "colors" && key === "border") {
      const table = parseInlineTable(rawValue);
      if (table) {
        for (const borderKey of BORDER_KEYS) {
          const value = normalizeColor(table[borderKey]);
          if (value !== "") {
            result.border[borderKey] = value;
            result.hasBorder = true;
          }
        }
      }
    }
  }
  return result;
}

function manualBorderKeys(draft) {
  const colors = isObject(draft) && isObject(draft.colors) ? draft.colors : null;
  const border = colors && isObject(colors.border) ? colors.border : null;
  if (!border)
    return [];
  return BORDER_KEYS.filter(key => border[key] !== undefined && border[key] !== null && String(border[key]).trim() !== "");
}

function draftBorderColors(draft) {
  const colors = isObject(draft) && isObject(draft.colors) ? draft.colors : null;
  const border = colors && isObject(colors.border) ? colors.border : null;
  const result = {};
  if (!border)
    return result;
  for (const key of BORDER_KEYS) {
    const value = normalizeColor(border[key]);
    if (value !== "")
      result[key] = value;
  }
  return result;
}

function resolveBorderColors(draft, templateBorder, fallbacks) {
  const explicit = draftBorderColors(draft);
  const template = isObject(templateBorder) ? templateBorder : {};
  const fallback = isObject(fallbacks) ? fallbacks : {};
  const result = {};
  for (const key of BORDER_KEYS) {
    result[key] = explicit[key] || normalizeColor(template[key]) || normalizeColor(fallback[key]) || "#000000ff";
  }
  return result;
}

function resolvePaletteColors(draft, templatePalette, fallbacks) {
  const colors = isObject(draft) && isObject(draft.colors) ? draft.colors : {};
  const template = isObject(templatePalette) ? templatePalette : {};
  const fallback = isObject(fallbacks) ? fallbacks : {};
  const result = {};
  for (const key of PALETTE_KEYS) {
    result[key] = normalizeColor(colors[key]) || normalizeColor(template[key]) || normalizeColor(fallback[key]) || "#000000ff";
  }
  return result;
}

function presetMapFor(draft, externalPresets) {
  const merged = Object.create(null);
  if (Array.isArray(externalPresets)) {
    for (const entry of externalPresets) {
      if (!isObject(entry) || typeof entry.name !== "string" || !isObject(entry.preset))
        continue;
      merged[entry.name.trim()] = entry.preset;
    }
  }
  const effects = isObject(draft) && isObject(draft.effects) ? draft.effects : null;
  const draftPresets = effects && isObject(effects.preset) ? effects.preset : null;
  if (draftPresets) {
    for (const name of Object.keys(draftPresets))
      merged[name.trim()] = draftPresets[name];
  }
  return merged;
}

function validPaletteBorderPreset(preset) {
  return isObject(preset) && preset.kind === "border" && preset.palette === true &&
    typeof preset.shader === "string" && preset.shader.trim() !== "";
}

function paletteBorderPresets(draft, externalPresets) {
  const presets = presetMapFor(draft, externalPresets);
  const result = [];
  for (const name of Object.keys(presets).sort()) {
    const preset = presets[name];
    if (!validPaletteBorderPreset(preset))
      continue;
    result.push({ name: name, preset: preset });
  }
  return result;
}

function effectiveBorderName(draft, discoveredBorder) {
  const effects = isObject(draft) && isObject(draft.effects) ? draft.effects : null;
  if (effects && Object.prototype.hasOwnProperty.call(effects, "border")) {
    if (typeof effects.border !== "string")
      return "";
    return effects.border.trim();
  }
  return typeof discoveredBorder === "string" ? discoveredBorder.trim() : "";
}

function activeBorderPreset(draft, externalPresets, discoveredBorder) {
  const name = effectiveBorderName(draft, discoveredBorder);
  if (name === "")
    return null;
  const presets = presetMapFor(draft, externalPresets);
  const preset = presets[name];
  if (!validPaletteBorderPreset(preset))
    return null;
  return { name: name, preset: preset };
}
