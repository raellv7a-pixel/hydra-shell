.pragma library

// Built-in Umbriel animation curves and event descriptions for the studio editor.

const BUILTIN_CURVES = [
  "linear", "ease", "easein", "easeout", "easeinout", "snappy", "smooth", "bouncy", "stiff",
  "default", "defaultspring", "bounce", "elastic", "back", "overshoot", "cubic", "quad", "quart",
  "quint", "expo", "circ",
  "easeinsine", "easeoutsine", "easeinoutsine",
  "easeinquad", "easeoutquad", "easeinoutquad",
  "easeincubic", "easeoutcubic", "easeinoutcubic",
  "easeinquart", "easeoutquart", "easeinoutquart",
  "easeinquint", "easeoutquint", "easeinoutquint",
  "easeinexpo", "easeoutexpo", "easeinoutexpo",
  "easeincirc", "easeoutcirc", "easeinoutcirc",
  "easeinback", "easeoutback", "easeinoutback",
  "easeinelastic", "easeoutelastic", "easeinoutelastic",
  "easeinbounce", "easeoutbounce", "easeinoutbounce"
];

const EVENTS = [
  { key: "windows_in", titleKey: "studioFields.ui.animation.windows_in", descriptionKey: "studioFields.ui.animation.windows_in_description", icon: "window-maximize" },
  { key: "windows_out", titleKey: "studioFields.ui.animation.windows_out", descriptionKey: "studioFields.ui.animation.windows_out_description", icon: "window-minimize" },
  { key: "windows_minimize", titleKey: "studioFields.ui.animation.windows_minimize", descriptionKey: "studioFields.ui.animation.windows_minimize_description", icon: "minimize" },
  { key: "windows_move", titleKey: "studioFields.ui.animation.windows_move", descriptionKey: "studioFields.ui.animation.windows_move_description", icon: "arrows-move" },
  { key: "windows_resize", titleKey: "studioFields.ui.animation.windows_resize", descriptionKey: "studioFields.ui.animation.windows_resize_description", icon: "resize" },
  { key: "windows_opacity", titleKey: "studioFields.ui.animation.windows_opacity", descriptionKey: "studioFields.ui.animation.windows_opacity_description", icon: "circle-half-2" },
  { key: "workspaces", titleKey: "studioFields.ui.animation.workspaces", descriptionKey: "studioFields.ui.animation.workspaces_description", icon: "layout-grid" },
  { key: "overview", titleKey: "studioFields.ui.animation.overview", descriptionKey: "studioFields.ui.animation.overview_description", icon: "apps" },
  { key: "scratchpad", titleKey: "studioFields.ui.animation.scratchpad", descriptionKey: "studioFields.ui.animation.scratchpad_description", icon: "notebook" },
  { key: "dialogs", titleKey: "studioFields.ui.animation.dialogs", descriptionKey: "studioFields.ui.animation.dialogs_description", icon: "message" },
  { key: "border", titleKey: "studioFields.ui.animation.border", descriptionKey: "studioFields.ui.animation.border_description", icon: "border-style" },
  { key: "dim_unfocused", titleKey: "studioFields.ui.animation.dim_unfocused", descriptionKey: "studioFields.ui.animation.dim_unfocused_description", icon: "contrast" },
  { key: "layers", titleKey: "studioFields.ui.animation.layers", descriptionKey: "studioFields.ui.animation.layers_description", icon: "layers-subtract" }
];

function eventKeys() {
  return EVENTS.map(event => event.key);
}

function isBuiltinCurve(name) {
  return BUILTIN_CURVES.indexOf(String(name || "").toLowerCase()) !== -1;
}

function bezierNames(draft) {
  const map = draft && draft.animation && draft.animation.beziers;
  return map && typeof map === "object" ? Object.keys(map) : [];
}

function springNames(draft) {
  const map = draft && draft.animation && draft.animation.springs;
  return map && typeof map === "object" ? Object.keys(map) : [];
}

function parseBezierString(value) {
  const text = String(value || "").trim();
  const parts = text.split(",").map(part => Number(part.trim()));
  if (parts.length !== 4 || parts.some(part => !Number.isFinite(part))) return null;
  if (parts[0] < 0 || parts[0] > 1 || parts[2] < 0 || parts[2] > 1) return null;
  return parts;
}

function parseSpringString(value) {
  const match = /^spring\s*:\s*(-?[0-9.]+)\s*,\s*(-?[0-9.]+)\s*$/i.exec(String(value || "").trim());
  if (!match) return null;
  const damping = Number(match[1]);
  const stiffness = Number(match[2]);
  if (!Number.isFinite(damping) || !Number.isFinite(stiffness)) return null;
  if (damping < 0.01 || damping > 5 || stiffness < 1 || stiffness > 10000) return null;
  return { damping: damping, stiffness: stiffness };
}

function curveKind(value, draft) {
  const text = String(value || "").trim();
  if (!text) return "empty";
  if (isBuiltinCurve(text)) return "builtin";
  const beziers = bezierNames(draft);
  const springs = springNames(draft);
  if (beziers.some(name => name.toLowerCase() === text.toLowerCase())) return "named-bezier";
  if (springs.some(name => name.toLowerCase() === text.toLowerCase())) return "named-spring";
  if (parseBezierString(text)) return "inline-bezier";
  if (parseSpringString(text)) return "inline-spring";
  return "unknown";
}

function curveReferencePaths(draft) {
  const paths = [];
  if (!draft || !draft.animation) return paths;
  const animation = draft.animation;
  if (typeof animation.curve === "string") paths.push({ path: "animation.curve", value: animation.curve });
  for (const event of EVENTS) {
    const table = animation[event.key];
    if (!table || typeof table !== "object") continue;
    if (typeof table.curve === "string") paths.push({ path: "animation." + event.key + ".curve", value: table.curve });
    if (typeof table.workspace_curve === "string")
      paths.push({ path: "animation." + event.key + ".workspace_curve", value: table.workspace_curve });
  }
  return paths;
}

function countCurveReferences(draft, name) {
  const wanted = String(name || "").toLowerCase();
  let count = 0;
  for (const entry of curveReferencePaths(draft)) {
    if (String(entry.value).trim().toLowerCase() === wanted) count++;
  }
  return count;
}

function curveReferencePathsFor(draft, name) {
  const wanted = String(name || "").toLowerCase();
  return curveReferencePaths(draft)
    .filter(entry => String(entry.value).trim().toLowerCase() === wanted)
    .map(entry => entry.path);
}

function validCurveName(name, draft, ignoreName) {
  const text = String(name || "").trim();
  if (!text) return "empty";
  if (text !== name) return "spaces";
  if (/[./\[\]<>]/.test(text)) return "characters";
  if (text.toLowerCase() === "spring" || text.toLowerCase() === "off") return "reserved";
  if (isBuiltinCurve(text)) return "builtin";
  const ignored = String(ignoreName || "").toLowerCase();
  const conflict = bezierNames(draft).concat(springNames(draft))
    .some(existing => existing.toLowerCase() === text.toLowerCase() && existing.toLowerCase() !== ignored);
  if (conflict) return "duplicate";
  return "";
}

function springSamples(damping, stiffness) {
  const d = Math.max(0.01, Math.min(5, Number(damping) || 1));
  const k = Math.max(1, Math.min(10000, Number(stiffness) || 100));
  const samples = [];
  const count = 36;
  for (let i = 0; i <= count; i++) {
    const t = i / count;
    let value;
    if (d < 1) {
      const cycles = Math.max(0.35, Math.min(4.5, Math.sqrt(k) / 16));
      value = 1 - Math.exp(-d * 4.2 * t) * Math.cos(2 * Math.PI * cycles * t);
    } else {
      const speed = Math.max(0.35, Math.min(2.2, Math.sqrt(k) / 26));
      value = 1 - Math.exp(-(t * speed) / d);
    }
    samples.push({ x: t, y: value });
  }
  return samples;
}

function bezierSamples(values) {
  const v = Array.isArray(values) && values.length === 4 ? values.map(Number) : [0.25, 0.1, 0.25, 1.0];
  const x1 = Number.isFinite(v[0]) ? v[0] : 0.25;
  const y1 = Number.isFinite(v[1]) ? v[1] : 0.1;
  const x2 = Number.isFinite(v[2]) ? v[2] : 0.25;
  const y2 = Number.isFinite(v[3]) ? v[3] : 1.0;
  const samples = [];
  const count = 32;
  for (let i = 0; i <= count; i++) {
    const t = i / count;
    const inv = 1 - t;
    const x = 3 * inv * inv * t * x1 + 3 * inv * t * t * x2 + t * t * t;
    const y = 3 * inv * inv * t * y1 + 3 * inv * t * t * y2 + t * t * t;
    samples.push({ x: x, y: y });
  }
  return samples;
}
