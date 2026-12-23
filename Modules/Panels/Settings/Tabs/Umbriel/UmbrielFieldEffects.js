.pragma library

// Helpers for dynamic effect preset and pool CRUD (maps are owned by the Appearance page).

const PRESET_KINDS = ["animation", "border", "window", "backdrop", "screen", "cursor"];
const POOL_KINDS = ["border", "window", "screen", "cursor"];
const ANIMATION_EVENT_KEYS = [
  "windows_in", "windows_out", "windows_minimize", "windows_move", "windows_resize",
  "windows_opacity", "workspaces", "overview", "scratchpad", "dialogs", "border",
  "dim_unfocused", "layers"
];
const EFFECT_SELECTOR_KEYS = ["border", "window", "screen", "screen_cast", "cursor"];
const RULE_EFFECT_KEYS = ["border_effect", "window_effect", "backdrop_effect"];
const OUTPUT_EFFECT_KEYS = ["screen_effect", "screen_cast_effect"];

function presetMap(draft) {
  const effects = draft && draft.effects;
  const map = effects && effects.preset;
  return map && typeof map === "object" && !Array.isArray(map) ? map : ({});
}

function poolMap(draft) {
  const effects = draft && draft.effects;
  const map = effects && effects.pool;
  return map && typeof map === "object" && !Array.isArray(map) ? map : ({});
}

function presetNames(draft) {
  return Object.keys(presetMap(draft));
}

function poolNames(draft) {
  return Object.keys(poolMap(draft));
}

function presetsOfKind(draft, kind) {
  const map = presetMap(draft);
  return Object.keys(map).filter(name => map[name] && map[name].kind === kind);
}

function windowPresetNames(draft, excludeName) {
  const map = presetMap(draft);
  return Object.keys(map).filter(name => name !== excludeName && map[name] && map[name].kind === "window");
}

function validEffectName(name, draft, ignoreName) {
  const text = String(name || "").trim();
  if (!text) return "empty";
  if (text !== name) return "spaces";
  if (/[./\\\[\]<>]/.test(text)) return "characters";
  if (text.toLowerCase() === "off") return "reserved";
  const ignored = String(ignoreName || "");
  const conflict = presetNames(draft).concat(poolNames(draft))
    .some(existing => existing === text && existing !== ignored);
  if (conflict) return "duplicate";
  return "";
}

function referenceLocations(draft, name) {
  const locations = [];
  if (!draft || typeof draft !== "object") return locations;
  const effects = draft.effects || ({});
  for (const key of EFFECT_SELECTOR_KEYS) {
    if (effects[key] === name) locations.push("effects." + key);
  }
  const animation = draft.animation || ({});
  for (const event of ANIMATION_EVENT_KEYS) {
    const table = animation[event];
    if (table && typeof table === "object" && table.effect === name)
      locations.push("animation." + event + ".effect");
  }
  const presets = presetMap(draft);
  for (const presetName of Object.keys(presets)) {
    const preset = presets[presetName];
    if (preset && typeof preset === "object" && preset.overlay === name)
      locations.push("effects.preset." + presetName + ".overlay");
  }
  const pools = poolMap(draft);
  for (const poolName of Object.keys(pools)) {
    const pool = pools[poolName];
    if (pool && Array.isArray(pool.choose) && pool.choose.indexOf(name) !== -1)
      locations.push("effects.pool." + poolName + ".choose");
  }
  const rules = Array.isArray(draft.window_rule) ? draft.window_rule : [];
  rules.forEach((rule, index) => {
    if (!rule || typeof rule !== "object") return;
    for (const key of RULE_EFFECT_KEYS) {
      if (rule[key] === name) locations.push("window_rule[" + index + "]." + key);
    }
  });
  const outputs = draft.output && typeof draft.output === "object" && !Array.isArray(draft.output) ? draft.output : ({});
  for (const outputName of Object.keys(outputs)) {
    const output = outputs[outputName];
    if (!output || typeof output !== "object") continue;
    for (const key of OUTPUT_EFFECT_KEYS) {
      if (output[key] === name) locations.push("output." + outputName + "." + key);
    }
  }
  return locations;
}

function countReferences(draft, name) {
  return referenceLocations(draft, name).length;
}

function applyClearReferences(store, name) {
  if (!store || typeof store.set !== "function") return;
  const draft = store.draft || ({});
  const effects = draft.effects || ({});
  for (const key of EFFECT_SELECTOR_KEYS) {
    if (effects[key] === name) store.set("effects." + key, undefined);
  }
  const animation = draft.animation || ({});
  for (const event of ANIMATION_EVENT_KEYS) {
    const table = animation[event];
    if (table && typeof table === "object" && table.effect === name)
      store.set("animation." + event + ".effect", undefined);
  }
  const presets = presetMap(draft);
  for (const presetName of Object.keys(presets)) {
    const preset = presets[presetName];
    if (preset && typeof preset === "object" && preset.overlay === name)
      store.set("effects.preset." + presetName + ".overlay", undefined);
  }
  const pools = poolMap(draft);
  for (const poolName of Object.keys(pools)) {
    const pool = pools[poolName];
    if (!pool || !Array.isArray(pool.choose) || pool.choose.indexOf(name) === -1) continue;
    store.set("effects.pool." + poolName + ".choose", pool.choose.filter(member => member !== name));
  }
  if (Array.isArray(draft.window_rule)) {
    let changed = false;
    const rules = JSON.parse(JSON.stringify(draft.window_rule));
    for (const rule of rules) {
      if (!rule || typeof rule !== "object") continue;
      for (const key of RULE_EFFECT_KEYS) {
        if (rule[key] === name) {
          delete rule[key];
          changed = true;
        }
      }
    }
    if (changed) store.set("window_rule", rules);
  }
  const outputs = draft.output && typeof draft.output === "object" && !Array.isArray(draft.output) ? draft.output : null;
  if (outputs) {
    let changed = false;
    const next = JSON.parse(JSON.stringify(outputs));
    for (const outputName of Object.keys(next)) {
      const output = next[outputName];
      if (!output || typeof output !== "object") continue;
      for (const key of OUTPUT_EFFECT_KEYS) {
        if (output[key] === name) {
          delete output[key];
          changed = true;
        }
      }
    }
    if (changed) store.set("output", next);
  }
}

const SLOT_DEFINITIONS = {
  border: [{ key: "border", path: "effects.border", labelKey: "panels.umbriel.effectsLibrary.slotBorder" }],
  window: [{ key: "window", path: "effects.window", labelKey: "panels.umbriel.effectsLibrary.slotWindow" }],
  screen: [
    { key: "screen", path: "effects.screen", labelKey: "panels.umbriel.effectsLibrary.slotScreen" },
    { key: "screen_cast", path: "effects.screen_cast", labelKey: "panels.umbriel.effectsLibrary.slotScreenCast" }
  ],
  cursor: [{ key: "cursor", path: "effects.cursor", labelKey: "panels.umbriel.effectsLibrary.slotCursor" }]
};

function compatibleSlots(kind) {
  const definition = SLOT_DEFINITIONS[String(kind || "")];
  if (!definition) return [];
  const result = [];
  for (const slot of definition)
    result.push({ key: slot.key, path: slot.path, labelKey: slot.labelKey });
  return result;
}

function slotPath(key) {
  const text = String(key || "");
  return text === "" ? "" : "effects." + text;
}

function finiteNumber(value) {
  if (typeof value === "boolean" || value === null || value === undefined || value === "")
    return undefined;
  const number = Number(value);
  return Number.isFinite(number) ? number : undefined;
}

function clampedNumber(value, minimum, maximum, integer) {
  const number = finiteNumber(value);
  if (number === undefined) return undefined;
  const clamped = Math.max(minimum, Math.min(maximum, number));
  return integer ? Math.round(clamped) : clamped;
}

function clonePresetDefinition(source, shaderOverride) {
  if (!source || typeof source !== "object" || Array.isArray(source)) return {};
  const result = {};
  const kind = String(source.kind || "");
  if (PRESET_KINDS.indexOf(kind) === -1) return result;
  result.kind = kind;
  const shaderSource = shaderOverride !== undefined && shaderOverride !== null ? shaderOverride : source.shader;
  if (typeof shaderSource === "string" && shaderSource.trim() !== "")
    result.shader = shaderSource.trim();
  if (typeof source.palette === "boolean") result.palette = source.palette;
  if (kind === "border") {
    const padding = clampedNumber(source.padding, 0, 1024, true);
    if (padding !== undefined) result.padding = padding;
    const speed = clampedNumber(source.speed, 0, 10, false);
    if (speed !== undefined) result.speed = Number(speed.toFixed(2));
    if (typeof source.animated === "boolean") result.animated = source.animated;
    if (typeof source.overlay === "string" && source.overlay !== "")
      result.overlay = source.overlay;
    const lightSource = source.light;
    if (lightSource && typeof lightSource === "object" && !Array.isArray(lightSource)) {
      const light = {};
      const spread = clampedNumber(lightSource.spread, 1, 256, true);
      if (spread !== undefined) light.spread = spread;
      const intensity = clampedNumber(lightSource.intensity, 0, 4, false);
      if (intensity !== undefined) light.intensity = Number(intensity.toFixed(2));
      const threshold = clampedNumber(lightSource.threshold, 0, 1, false);
      if (threshold !== undefined) light.threshold = Number(threshold.toFixed(2));
      if (Object.keys(light).length > 0) result.light = light;
    }
  }
  if (kind === "cursor") {
    const radius = clampedNumber(source.radius, 0, 4096, true);
    if (radius !== undefined) result.radius = radius;
  }
  return result;
}

function presetSignature(preset) {
  return JSON.stringify(clonePresetDefinition(preset, undefined));
}

function samePresetDefinition(left, right) {
  return presetSignature(left) === presetSignature(right);
}

function safePresetName(name) {
  let text = String(name || "").trim();
  text = text.replace(/[./\\\[\]<>]+/g, "-").replace(/\s+/g, " ").replace(/-+/g, "-");
  text = text.replace(/^[-\s]+|[-\s]+$/g, "");
  if (text === "") text = "effect";
  if (text.toLowerCase() === "off") text = "off-copy";
  return text;
}

function uniquePresetName(base, taken, store) {
  const clean = safePresetName(base);
  // A table lock applies to every suffix. Leave the name intact so the
  // import plan reports the owner instead of looking for a writable sibling.
  if (store && (store.isOwned("effects") || store.isOwned("effects.preset")))
    return clean;
  const unavailable = new Set(taken || []);
  if (store) {
    const prefix = "effects.preset.";
    for (const paths of [store.owned, store.ownedPaths]) {
      for (const path of Object.keys(paths || {})) {
        if (path.startsWith(prefix))
          unavailable.add(path.slice(prefix.length).split(".")[0]);
      }
    }
  }
  let candidate = clean;
  for (let index = 2; unavailable.has(candidate); index++)
    candidate = clean + "-" + index;
  return candidate;
}

function presetAt(draft, name) {
  const map = presetMap(draft);
  const key = String(name || "");
  if (!Object.prototype.hasOwnProperty.call(map, key)) return undefined;
  const value = map[key];
  return value && typeof value === "object" && !Array.isArray(value) ? value : undefined;
}

function pathIsLocked(store, path) {
  if (!store) return false;
  const target = String(path || "");
  if (target === "") return false;
  if (typeof store.isOwned === "function") {
    let current = target;
    while (current !== "") {
      if (store.isOwned(current)) return true;
      const dot = current.lastIndexOf(".");
      if (dot < 0) break;
      current = current.slice(0, dot);
    }
  }
  if (typeof store.ownersFor === "function") {
    const owners = store.ownersFor([target]);
    if (Array.isArray(owners) && owners.length > 0) return true;
  }
  return false;
}

function ownerForPath(store, path) {
  if (!store) return "";
  const target = String(path || "");
  if (target === "") return "";
  if (typeof store.ownerOf === "function") {
    let current = target;
    while (current !== "") {
      const owner = store.ownerOf(current);
      if (typeof owner === "string" && owner !== "") return owner;
      const dot = current.lastIndexOf(".");
      if (dot < 0) break;
      current = current.slice(0, dot);
    }
  }
  if (typeof store.ownersFor === "function") {
    const owners = store.ownersFor([target]);
    if (Array.isArray(owners) && owners.length > 0) return owners.join(", ");
  }
  return "";
}
