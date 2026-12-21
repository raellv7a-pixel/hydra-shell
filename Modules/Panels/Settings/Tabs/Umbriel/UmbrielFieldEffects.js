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
