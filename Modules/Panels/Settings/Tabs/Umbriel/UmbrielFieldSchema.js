.pragma library

// Shared schema/translation/value helpers for UmbrielStudioFields and Umbriel pages.

const EXCLUDED_TYPES = ["table", "map", "array_of_tables", "float_or_table", "string_or_table"];
const EVENT_KEYS = [
  "windows_in", "windows_out", "windows_minimize", "windows_move", "windows_resize",
  "windows_opacity", "workspaces", "overview", "scratchpad", "dialogs", "border",
  "dim_unfocused", "layers"
];

function unique(list) {
  const out = [];
  for (const item of list) {
    if (out.indexOf(item) === -1) out.push(item);
  }
  return out;
}

// Arrays read from Repeater modelData arrive as Qt sequence objects whose
// Array.isArray() is false; treat both forms as lists and copy to a plain array.
function isList(value) {
  if (Array.isArray(value)) return true;
  return value !== null && typeof value === "object" && typeof value.length === "number" &&
    typeof value.slice === "function";
}

function toArray(value) {
  if (Array.isArray(value)) return value.slice();
  if (!isList(value)) return [];
  const out = [];
  for (let index = 0; index < value.length; ++index)
    out.push(value[index]);
  return out;
}

function sanitizeToken(value) {
  return String(value)
    .replace(/\[\]/g, "")
    .replace(/[<>]/g, "")
    .replace(/[^A-Za-z0-9_-]+/g, "_")
    .replace(/^_+|_+$/g, "");
}

function humanize(value) {
  const text = String(value || "")
    .replace(/\[\]/g, "")
    .replace(/[<>]/g, "")
    .replace(/[_-]+/g, " ")
    .trim();
  return text ? text.charAt(0).toUpperCase() + text.slice(1) : "";
}

function isExcluded(relativeKey, exclude) {
  for (const raw of exclude || []) {
    const entry = String(raw || "").replace(/^\.+|\.+$/g, "");
    if (!entry) continue;
    if (relativeKey === entry || relativeKey.startsWith(entry + ".") ||
        relativeKey === entry + "[]" || relativeKey.startsWith(entry + "[]."))
      return true;
  }
  return false;
}

function isAdvanced(path) {
  const tests = [
    /^animation\.windows_drag\.(?!physics$)/,
    /^input\.tablet\.calibration_matrix$/,
    /^input\.(keyboard|mouse|touchpad)\.scroll_factor\./,
    /^appearance\.title_bar\.button_(size|gap|padding|corner_radius|glyph|glyph_size|glyph_stroke)$/,
    /^appearance\.tab_bar\.(tab_gap|gap|title_format|padding|overflow|max_tabs)$/,
    /^layout\.(extent_presets|struts\.|stacking\.drop_zone_actions\.)/,
    /^output\.<name>\.(bit_depth|color_profile|direct_scanout|position|sdr_.*|workspaces|screen_cast_effect|workspace_axis|tearing)$/,
    /^effects\.preset\.<name>\.(light\.|overlay|padding|speed|animated)/,
    /^window_rule\[\]\.(default_position\.|default_scrolling_|title_bar_button_(size|gap|padding|corner_radius|glyph|glyph_size|glyph_stroke)|title_bar_font|title_bar_title_align|title_bar_button_position|border_color_|blur_ignore_alpha|background_render|dim_behind|tearing|windowed_fullscreen|hdr|vrr)/,
    /^layer_rule\[\]\.(match\.at_startup|dim_behind|blur_ignore_alpha|blur_optimized|blur_popups|block_capture)/,
    /^workspace\[\]\.layout\./,
    /^security_context_rule\[\]\./
  ];
  for (const test of tests) {
    if (test.test(path)) return true;
  }
  return false;
}

function descriptors(options, prefix, exclude) {
  const rootPrefix = String(prefix || "");
  const excluded = Array.isArray(exclude) ? exclude : [];
  const list = [];
  for (const option of options || []) {
    if (!option || typeof option.path !== "string") continue;
    if (EXCLUDED_TYPES.indexOf(option.type) >= 0) continue;
    if (option.path.indexOf("<name>") >= 0) continue;
    let relativeKey = option.path;
    if (rootPrefix) {
      if (!option.path.startsWith(rootPrefix + ".")) continue;
      relativeKey = option.path.slice(rootPrefix.length + 1);
    } else if (option.path.indexOf(".") >= 0 || option.path.indexOf("[]") >= 0) {
      continue;
    }
    if (!relativeKey || isExcluded(relativeKey, excluded)) continue;
    const descriptor = {
      path: option.path,
      key: relativeKey,
      type: option.type,
      format: option.format || "",
      values: Array.isArray(option.values) ? option.values.slice() : null,
      advanced: isAdvanced(option.path)
    };
    if (option.min !== undefined) descriptor.min = option.min;
    if (option.max !== undefined) descriptor.max = option.max;
    if (option.default !== undefined) descriptor.default = option.default;
    list.push(descriptor);
  }
  return list;
}

function groupFields(fields) {
  const groups = [];
  const byKey = {};
  for (const field of fields) {
    const dot = field.key.indexOf(".");
    const groupKey = dot >= 0 ? field.key.slice(0, dot) : "";
    let group = byKey[groupKey];
    if (!group) {
      group = { key: groupKey, basic: [], advanced: [] };
      byKey[groupKey] = group;
      groups.push(group);
    }
    if (field.advanced) group.advanced.push(field);
    else group.basic.push(field);
  }
  if (groups.length > 1) {
    groups.sort((a, b) => {
      if (a.key === "") return -1;
      if (b.key === "") return 1;
      return 0;
    });
  }
  return groups;
}

function pathTokens(path) {
  const clean = String(path || "");
  const segments = clean.split(".").map(segment =>
    segment.replace(/\[\]/g, "").replace(/<name>/g, "").replace(/[^A-Za-z0-9_-]/g, "")
  ).filter(Boolean);
  const leaf = segments.length ? segments[segments.length - 1] : "";
  const full = segments.join("_");
  const out = [];
  if (full) out.push(sanitizeToken(full));
  if (segments.length >= 2) {
    const lastTwo = segments.slice(-2).join("_");
    if (out.indexOf(sanitizeToken(lastTwo)) === -1) out.push(sanitizeToken(lastTwo));
  }
  if (leaf && out.indexOf(sanitizeToken(leaf)) === -1) out.push(sanitizeToken(leaf));
  return out;
}

function choiceTokens(path, value) {
  const suffix = sanitizeToken(value);
  const out = [];
  for (const token of pathTokens(path)) {
    const candidate = token + "_" + suffix;
    if (out.indexOf(candidate) === -1) out.push(candidate);
  }
  if (out.indexOf(suffix) === -1) out.push(suffix);
  return out;
}

function groupToken(key) {
  return sanitizeToken(key || "general") || "general";
}

function splitKey(key) {
  return String(key || "").split(".").filter(part => part !== "");
}

function ownValue(object, key) {
  let cursor = object;
  for (const part of splitKey(key)) {
    if (!cursor || typeof cursor !== "object" || !Object.prototype.hasOwnProperty.call(cursor, part))
      return { present: false, value: undefined };
    cursor = cursor[part];
  }
  return { present: true, value: cursor };
}

function valueAt(object, key) {
  let cursor = object;
  for (const part of splitKey(key)) {
    if (!cursor || typeof cursor !== "object" || !(part in cursor)) return undefined;
    cursor = cursor[part];
  }
  return cursor;
}

function draftValue(draft, key) {
  return valueAt(draft || ({}), key);
}

function immutableSet(object, key, value) {
  const parts = splitKey(key);
  const root = object && typeof object === "object" && !Array.isArray(object) ? Object.assign({}, object) : {};
  if (!parts.length) return root;
  let source = object && typeof object === "object" ? object : {};
  let target = root;
  for (let i = 0; i < parts.length - 1; i++) {
    const part = parts[i];
    const nextSource = source && typeof source === "object" ? source[part] : undefined;
    const nextTarget = nextSource && typeof nextSource === "object" && !Array.isArray(nextSource)
      ? Object.assign({}, nextSource)
      : {};
    target[part] = nextTarget;
    target = nextTarget;
    source = nextSource;
  }
  const leaf = parts[parts.length - 1];
  if (value === undefined) delete target[leaf];
  else target[leaf] = value;
  return root;
}

function descriptorDefault(options, path) {
  for (const option of options || []) {
    if (option && option.path === path && option.default !== undefined)
      return option.default;
  }
  return undefined;
}

const EVENT_CURVE_DEFAULTS = {
  windows_in: "spring:1,900",
  windows_out: "spring:1,1400",
  windows_minimize: "spring:1,1200",
  windows_move: "spring:1,800",
  windows_resize: "spring:1,900",
  windows_opacity: "spring:1,900",
  workspaces: "spring:1,800",
  overview: "spring:1,800",
  scratchpad: "spring:1,800",
  dialogs: "easeout",
  border: "spring:1,900",
  dim_unfocused: "easeout",
  layers: "easeout"
};

function isTimelineEvent(name) {
  return EVENT_KEYS.indexOf(name) >= 0;
}

function inheritedValue(descriptor, draft, options) {
  const path = descriptor.path;
  const animation = draft && draft.animation;

  if (path === "animation.curve")
    return (animation && animation.curve) !== undefined ? animation.curve : "easeout";
  if (path === "animation.duration_ms")
    return (animation && animation.duration_ms) !== undefined ? animation.duration_ms : 250;
  if (path === "animation.enabled")
    return (animation && animation.enabled) !== undefined ? animation.enabled : true;

  const eventMatch = /^animation\.([^.]+)\.(duration_ms|curve|enabled|effect)$/.exec(path);
  if (eventMatch && isTimelineEvent(eventMatch[1])) {
    const field = eventMatch[2];
    if (field === "duration_ms")
      return (animation && animation.duration_ms) !== undefined ? animation.duration_ms : 250;
    if (field === "curve")
      return (animation && animation.curve) !== undefined ? animation.curve : (EVENT_CURVE_DEFAULTS[eventMatch[1]] || "easeout");
    if (field === "enabled") return eventMatch[1] === "layers" ? false : true;
    if (field === "effect") return "";
  }
  if (path === "animation.overview.workspace_curve")
    return (animation && animation.curve) !== undefined ? animation.curve : "spring:1,1000";

  const layoutMatch = /^(?:workspace\[\]|scratchpad\[\]|window_rule\[\]|output\.<name>)\.layout\.(.+)$/.exec(path);
  if (layoutMatch) {
    const suffix = layoutMatch[1];
    const fromDraft = draft && draft.layout ? valueAt(draft.layout, suffix) : undefined;
    if (fromDraft !== undefined) return fromDraft;
    const fallback = descriptorDefault(options, "layout." + suffix);
    if (fallback !== undefined) return fallback;
  }

  if (path.indexOf("window_rule[].title_bar") === 0) {
    let suffix = path.slice("window_rule[].title_bar".length);
    let key = "";
    if (suffix === "") key = "mode";
    else if (suffix.startsWith("_")) key = suffix.slice(1);
    if (key) {
      const fromDraft = draft && draft.appearance && draft.appearance.title_bar
        ? valueAt(draft.appearance.title_bar, key) : undefined;
      if (fromDraft !== undefined) return fromDraft;
      const fallback = descriptorDefault(options, "appearance.title_bar." + key);
      if (fallback !== undefined) return fallback;
    }
  }

  if (path.indexOf("window_rule[].") === 0) {
    const key = path.slice("window_rule[].".length);
    const appearance = draft && draft.appearance;
    const colors = draft && draft.colors;
    if (key === "border_width" || key === "outer_border_width" || key === "corner_radius") {
      const value = appearance ? appearance[key] : undefined;
      if (value !== undefined) return value;
    }
    if (key === "shadow") {
      const value = appearance && appearance.shadow ? appearance.shadow.enabled : undefined;
      if (value !== undefined) return value;
      return true;
    }
    if (key === "blur") {
      const value = appearance && appearance.blur ? appearance.blur.enabled : undefined;
      return value !== undefined ? value : true;
    }
    if (key === "blur_optimized") {
      const value = appearance && appearance.blur ? appearance.blur.optimized : undefined;
      return value !== undefined ? value : true;
    }
    if (key === "blur_client_requests") {
      const value = appearance && appearance.blur ? appearance.blur.client_requests : undefined;
      return value !== undefined ? value : true;
    }
    if (key === "opacity") return 1.0;
    if (key.indexOf("border_color_") === 0 && colors && colors.border) {
      const sub = key.slice("border_color_".length);
      if (colors.border[sub] !== undefined) return colors.border[sub];
    }
    if (key.indexOf("title_bar_") === 0 && colors && colors.title_bar) {
      const sub = key.slice("title_bar_".length);
      if (colors.title_bar[sub] !== undefined) return colors.title_bar[sub];
    }
    if (key === "title_bar") {
      const mode = appearance && appearance.title_bar ? appearance.title_bar.mode : undefined;
      if (mode !== undefined) return mode;
    }
    if (key.indexOf("title_bar_") === 0 && appearance && appearance.title_bar) {
      const sub = key.slice("title_bar_".length);
      if (appearance.title_bar[sub] !== undefined) return appearance.title_bar[sub];
    }
  }

  if (path.indexOf("layer_rule[].") === 0) {
    const key = path.slice("layer_rule[].".length);
    const appearance = draft && draft.appearance;
    if (key === "blur") {
      const value = appearance && appearance.blur ? appearance.blur.enabled : undefined;
      return value !== undefined ? value : true;
    }
    if (key === "blur_optimized") {
      const value = appearance && appearance.blur ? appearance.blur.optimized : undefined;
      return value !== undefined ? value : true;
    }
    if (key === "blur_client_requests") {
      const value = appearance && appearance.blur ? appearance.blur.client_requests : undefined;
      return value !== undefined ? value : true;
    }
  }

  return undefined;
}

function parseColorCss(value) {
  let text = String(value || "").trim();
  if (!text.startsWith("#")) return null;
  text = text.slice(1);
  if (text.length === 3) {
    text = text.split("").map(ch => ch + ch).join("");
  }
  if (text.length === 6) text += "ff";
  if (text.length !== 8 || !/^[0-9a-fA-F]{8}$/.test(text)) return null;
  return {
    r: parseInt(text.slice(0, 2), 16),
    g: parseInt(text.slice(2, 4), 16),
    b: parseInt(text.slice(4, 6), 16),
    a: parseInt(text.slice(6, 8), 16)
  };
}

function byteHex(value) {
  const clamped = Math.max(0, Math.min(255, Math.round(Number(value) || 0)));
  return clamped.toString(16).padStart(2, "0");
}

function formatCssColor(r, g, b, a) {
  return "#" + byteHex(r) + byteHex(g) + byteHex(b) + byteHex(a === undefined ? 255 : a);
}

function qmlColor(value) {
  const parsed = parseColorCss(value);
  if (!parsed) return "transparent";
  return "#" + byteHex(parsed.a) + byteHex(parsed.r) + byteHex(parsed.g) + byteHex(parsed.b);
}

function colorString(parsed) {
  if (!parsed) return "";
  return formatCssColor(parsed.r, parsed.g, parsed.b, parsed.a);
}

function normalizeRegexValue(value) {
  if (isList(value)) return toArray(value).map(item => String(item));
  if (typeof value === "string") return value.trim() === "" ? [] : [value];
  return [];
}

function normalizeArrayValue(value) {
  if (isList(value)) return toArray(value);
  if (typeof value === "string") return value === "" ? [] : [value];
  if (value === undefined || value === null) return [];
  return [value];
}

function appearanceOverrides(draft) {
  const result = {
    windowRules: 0, layerRules: 0, total: 0, border: 0, shadow: 0, blur: 0,
    titleBar: 0, colors: 0, opacity: 0, colorRules: 0
  };
  const windowRules = Array.isArray(draft && draft.window_rule) ? draft.window_rule : [];
  const layerRules = Array.isArray(draft && draft.layer_rule) ? draft.layer_rule : [];
  for (const rule of windowRules) {
    if (!rule || typeof rule !== "object") continue;
    const keys = Object.keys(rule).filter(key => rule[key] !== undefined);
    let matched = false;
    for (const key of keys) {
      if (key === "border_width" || key === "outer_border_width" || key === "corner_radius" ||
          key === "border_effect" || key === "border_effect_unfocused" || key.indexOf("border_color_") === 0) {
        result.border++;
        matched = true;
      }
      if (key === "shadow") { result.shadow++; matched = true; }
      if (key.indexOf("blur") === 0 || key === "backdrop_effect" || key === "background_render" ||
          key === "dim_behind") {
        result.blur++;
        matched = true;
      }
      if (key.indexOf("title_bar") === 0) { result.titleBar++; matched = true; }
      if (key === "opacity") { result.opacity++; matched = true; }
      if (key.indexOf("border_color_") === 0 || /^title_bar_(background|text|close|maximize|minimize)/.test(key))
        result.colors++;
    }
    if (keys.some(key => key.indexOf("border_color_") === 0 || /^title_bar_(background|text|close|maximize|minimize)/.test(key))) {
      result.colorRules++;
    }
    if (matched) result.windowRules++;
  }
  for (const rule of layerRules) {
    if (!rule || typeof rule !== "object") continue;
    const keys = Object.keys(rule).filter(key => rule[key] !== undefined);
    const relevant = keys.some(key =>
      key.indexOf("blur") === 0 || key === "dim_behind" || key === "block_capture"
    );
    if (relevant) {
      result.layerRules++;
      result.blur++;
    }
  }
  result.total = result.windowRules + result.layerRules;
  return result;
}

function defaultCurveFor(value, fallback) {
  const text = String(value === undefined || value === null ? fallback || "" : value).trim();
  return text;
}
