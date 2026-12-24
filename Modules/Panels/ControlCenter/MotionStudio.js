.pragma library

// Shared defaults and preset definitions for the Luminous effects studio and
// its consumers. Every mutation returns a fresh flat object (replace-whole).
var DEFAULTS = {
  "intensity": 1,
  "speed": 1,
  "smoothing": 1,
  "sensitivity": 1,
  "bassGain": 1,
  "midGain": 1,
  "trebleGain": 1,
  "opacity": 1,
  "density": 1,
  "thickness": 1,
  "glow": 1,
  "attack": 45,
  "release": 260,
  "peakHold": 120,
  "bands": 32,
  "colorMode": "theme",
  "customColor": "#4f8cff",
  "frequency": "balanced",
  "pointer": true,
  "ambient": true,
  "silence": "rest",
  "profilePulse": false,
  "preset": "luminous"
};

var OPTION_KEYS = [
  "intensity", "speed", "smoothing", "sensitivity",
  "bassGain", "midGain", "trebleGain",
  "opacity", "density", "thickness", "glow",
  "attack", "release", "peakHold", "bands",
  "colorMode", "customColor", "frequency",
  "pointer", "ambient", "silence", "profilePulse", "preset"
];

var RANGES = {
  "intensity": [0.2, 2.5, 0.05],
  "speed": [0.2, 2.5, 0.05],
  "smoothing": [0, 2.5, 0.05],
  "sensitivity": [0.2, 2.5, 0.05],
  "bassGain": [0, 2.5, 0.05],
  "midGain": [0, 2.5, 0.05],
  "trebleGain": [0, 2.5, 0.05],
  "opacity": [0.1, 1.5, 0.05],
  "density": [0.25, 2, 0.05],
  "thickness": [0.25, 2.5, 0.05],
  "glow": [0, 2.5, 0.05],
  "attack": [5, 400, 5],
  "release": [20, 1500, 10],
  "peakHold": [0, 1000, 10],
  "bands": [8, 64, 4]
};

var DEFAULT_MEDIA_EFFECT = "silk";
var DEFAULT_AUDIO_EFFECT = "wave";
var DEFAULT_MIC_EFFECT = "pulse";
var DEFAULT_PRESET = "luminous";
var PRESET_KEYS = ["luminous", "ambient", "rhythm", "studio", "cinema", "minimal", "custom"];

var PRESETS = {
  "luminous": {
    "intensity": 1, "speed": 1, "smoothing": 1, "sensitivity": 1,
    "bassGain": 1, "midGain": 1, "trebleGain": 1,
    "opacity": 1, "density": 1, "thickness": 1, "glow": 1,
    "attack": 45, "release": 260, "peakHold": 120, "bands": 32,
    "colorMode": "theme", "customColor": "#4f8cff", "frequency": "balanced",
    "pointer": true, "ambient": true, "silence": "rest", "profilePulse": false,
    "preset": "luminous"
  },
  "ambient": {
    "intensity": 0.85, "speed": 0.65, "smoothing": 1.4, "sensitivity": 0.9,
    "bassGain": 1, "midGain": 1, "trebleGain": 1,
    "opacity": 0.9, "density": 0.75, "thickness": 0.8, "glow": 1.1,
    "attack": 180, "release": 900, "peakHold": 260, "bands": 24,
    "colorMode": "theme", "customColor": "#4f8cff", "frequency": "bass",
    "pointer": true, "ambient": true, "silence": "drift", "profilePulse": false,
    "preset": "ambient"
  },
  "rhythm": {
    "intensity": 1.35, "speed": 1.35, "smoothing": 0.7, "sensitivity": 1.25,
    "bassGain": 1.5, "midGain": 1.1, "trebleGain": 0.9,
    "opacity": 1, "density": 1.15, "thickness": 1, "glow": 1.2,
    "attack": 30, "release": 160, "peakHold": 80, "bands": 40,
    "colorMode": "theme", "customColor": "#4f8cff", "frequency": "bass",
    "pointer": true, "ambient": true, "silence": "rest", "profilePulse": true,
    "preset": "rhythm"
  },
  "studio": {
    "intensity": 1.1, "speed": 1, "smoothing": 1.1, "sensitivity": 1.05,
    "bassGain": 1, "midGain": 1, "trebleGain": 1,
    "opacity": 1, "density": 1.1, "thickness": 1.05, "glow": 1.15,
    "attack": 55, "release": 320, "peakHold": 150, "bands": 48,
    "colorMode": "cover", "customColor": "#4f8cff", "frequency": "balanced",
    "pointer": true, "ambient": true, "silence": "rest", "profilePulse": false,
    "preset": "studio"
  },
  "cinema": {
    "intensity": 1.45, "speed": 0.9, "smoothing": 1.5, "sensitivity": 1.1,
    "bassGain": 1.3, "midGain": 1, "trebleGain": 0.85,
    "opacity": 1, "density": 1.2, "thickness": 1.25, "glow": 1.35,
    "attack": 90, "release": 650, "peakHold": 240, "bands": 32,
    "colorMode": "theme", "customColor": "#4f8cff", "frequency": "bass",
    "pointer": false, "ambient": true, "silence": "drift", "profilePulse": false,
    "preset": "cinema"
  },
  "minimal": {
    "intensity": 0.7, "speed": 0.6, "smoothing": 1.2, "sensitivity": 0.85,
    "bassGain": 1, "midGain": 1, "trebleGain": 1,
    "opacity": 0.8, "density": 0.65, "thickness": 0.75, "glow": 0.8,
    "attack": 70, "release": 340, "peakHold": 100, "bands": 20,
    "colorMode": "theme", "customColor": "#4f8cff", "frequency": "balanced",
    "pointer": true, "ambient": false, "silence": "rest", "profilePulse": false,
    "preset": "minimal"
  }
};

function hasOwn(source, key) {
  return Object.prototype.hasOwnProperty.call(source, key);
}

function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value));
}

function numeric(value, fallback, range, integral) {
  var n = Number(value);
  if (value === null || value === undefined || value === "" || typeof value === "boolean" || !isFinite(n))
    n = fallback;
  n = clamp(n, range[0], range[1]);
  if (integral)
    return Math.round(n);
  return Math.round(n * 1000) / 1000;
}

function oneOf(value, allowed, fallback) {
  return (typeof value === "string" && allowed.indexOf(value) >= 0) ? value : fallback;
}

function boolOr(value, fallback) {
  return typeof value === "boolean" ? value : fallback;
}

function colorString(value, fallback) {
  if (typeof value !== "string")
    return fallback;
  var text = value.trim();
  if (text === "" || text.length > 64)
    return fallback;
  return text;
}

function clone(source) {
  var out = {};
  if (!source || typeof source !== "object")
    return out;
  for (var i = 0; i < OPTION_KEYS.length; i++) {
    var key = OPTION_KEYS[i];
    if (hasOwn(source, key))
      out[key] = source[key];
  }
  return out;
}

function matchesPreset(options, id) {
  var preset = PRESETS[id];
  if (!preset)
    return false;
  for (var i = 0; i < OPTION_KEYS.length; i++) {
    var key = OPTION_KEYS[i];
    if (key === "preset")
      continue;
    var a = options[key];
    var b = preset[key];
    if (typeof a === "number" && typeof b === "number") {
      if (Math.abs(a - b) > 0.0001)
        return false;
    } else if (a !== b) {
      return false;
    }
  }
  return true;
}

function matchPreset(options) {
  var order = ["luminous", "ambient", "rhythm", "studio", "cinema", "minimal"];
  for (var i = 0; i < order.length; i++) {
    if (matchesPreset(options, order[i]))
      return order[i];
  }
  return "custom";
}

function normalize(raw) {
  var src = (raw && typeof raw === "object" && !Array.isArray(raw)) ? raw : {};
  var out = {};
  out.intensity = numeric(src.intensity, DEFAULTS.intensity, RANGES.intensity, false);
  out.speed = numeric(src.speed, DEFAULTS.speed, RANGES.speed, false);
  out.smoothing = numeric(src.smoothing, DEFAULTS.smoothing, RANGES.smoothing, false);
  out.sensitivity = numeric(src.sensitivity, DEFAULTS.sensitivity, RANGES.sensitivity, false);
  out.bassGain = numeric(src.bassGain, DEFAULTS.bassGain, RANGES.bassGain, false);
  out.midGain = numeric(src.midGain, DEFAULTS.midGain, RANGES.midGain, false);
  out.trebleGain = numeric(src.trebleGain, DEFAULTS.trebleGain, RANGES.trebleGain, false);
  out.opacity = numeric(src.opacity, DEFAULTS.opacity, RANGES.opacity, false);
  out.density = numeric(src.density, DEFAULTS.density, RANGES.density, false);
  out.thickness = numeric(src.thickness, DEFAULTS.thickness, RANGES.thickness, false);
  out.glow = numeric(src.glow, DEFAULTS.glow, RANGES.glow, false);
  out.attack = numeric(src.attack, DEFAULTS.attack, RANGES.attack, true);
  out.release = numeric(src.release, DEFAULTS.release, RANGES.release, true);
  out.peakHold = numeric(src.peakHold, DEFAULTS.peakHold, RANGES.peakHold, true);
  out.bands = numeric(src.bands, DEFAULTS.bands, RANGES.bands, true);
  out.colorMode = oneOf(src.colorMode, ["theme", "cover", "custom"], DEFAULTS.colorMode);
  out.customColor = colorString(src.customColor, DEFAULTS.customColor);
  out.frequency = oneOf(src.frequency, ["balanced", "bass", "treble"], DEFAULTS.frequency);
  out.pointer = boolOr(src.pointer, DEFAULTS.pointer);
  out.ambient = boolOr(src.ambient, DEFAULTS.ambient);
  out.silence = oneOf(src.silence, ["rest", "drift"], DEFAULTS.silence);
  out.profilePulse = boolOr(src.profilePulse, DEFAULTS.profilePulse);

  if (src.preset === "custom")
    out.preset = "custom";
  else
    out.preset = matchPreset(out);
  return out;
}

function presetValues(id) {
  if (id === "custom" || !hasOwn(PRESETS, id))
    return null;
  var source = PRESETS[id];
  var out = {};
  for (var i = 0; i < OPTION_KEYS.length; i++) {
    var key = OPTION_KEYS[i];
    out[key] = source[key];
  }
  return normalize(out);
}

function withOption(raw, key, value) {
  var next = normalize(raw);
  if (!hasOwn(DEFAULTS, key) || key === "preset")
    return next;
  var candidate = {};
  for (var i = 0; i < OPTION_KEYS.length; i++) {
    var optionKey = OPTION_KEYS[i];
    candidate[optionKey] = next[optionKey];
  }
  candidate[key] = value;
  candidate.preset = "custom";
  candidate = normalize(candidate);
  candidate.preset = "custom";
  return candidate;
}

function withPreset(raw, id) {
  if (id === "custom") {
    var next = normalize(raw);
    next.preset = "custom";
    return next;
  }
  var preset = presetValues(id);
  return preset !== null ? preset : normalize(raw);
}

function resetKeys(raw, keys) {
  var next = normalize(raw);
  if (keys && keys.length !== undefined) {
    for (var i = 0; i < keys.length; i++) {
      var key = keys[i];
      if (hasOwn(DEFAULTS, key) && key !== "preset")
        next[key] = DEFAULTS[key];
    }
  }
  next.preset = matchPreset(next);
  return normalize(next);
}

function formatMultiplier(value) {
  var n = Number(value);
  if (!isFinite(n))
    n = 1;
  var text = n.toFixed(2).replace(/0+$/, "").replace(/\.$/, "");
  return text + "×";
}

function formatMs(value) {
  return Math.round(Number(value) || 0) + " ms";
}

function formatCount(value) {
  return String(Math.round(Number(value) || 0));
}

function formatPercent(value) {
  return Math.round((Number(value) || 0) * 100) + "%";
}
