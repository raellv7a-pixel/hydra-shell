.pragma library

// Draft evaluation helpers for the Umbriel motion preview and event summaries.
// Curves map to illustrative real easing shapes; no global preferences change.

const PRESETS = [
  { key: "fast", duration: 150, curve: "easeout" },
  { key: "classic", duration: 300, curve: "easeoutcubic" },
  { key: "smooth", duration: 300, curve: "easeinout" },
  { key: "fluid", duration: 330, curve: "easeinoutsine" },
  { key: "expressive", duration: 340, curve: "easeoutback" },
  { key: "spring", duration: 250, curve: "spring:1,900" },
  { key: "liquid", duration: 360, curve: "easeoutquint" },
  { key: "minimal", duration: 75, curve: "linear" },
  { key: "elastic", duration: 500, curve: "easeoutelastic" }
];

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

const EVENT_DURATION_DEFAULTS = {
  dialogs: 250,
  dim_unfocused: 250,
  layers: 250
};

const EVENT_STYLE_DEFAULTS = {
  windows_in: "popin",
  windows_out: "popin",
  workspaces: "slide"
};

const EVENT_SCALE_DEFAULTS = {
  windows_in: 0.5,
  windows_out: 0.8,
  windows_minimize: 0.5
};

const EVENT_DIM_DEFAULTS = {
  dialogs: 0.3,
  dim_unfocused: 0.0,
  scratchpad: 0.8
};

function animationObject(draft) {
  const table = draft && draft.animation;
  return table && typeof table === "object" && !Array.isArray(table) ? table : ({});
}

function plainTable(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : ({});
}

function clampDuration(value, fallback) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(1, Math.min(10000, Math.round(number)));
}

function globalSettings(draft) {
  const animation = animationObject(draft);
  const enabled = animation.enabled !== false;
  const duration = clampDuration(animation.duration_ms, 250);
  const rawCurve = typeof animation.curve === "string" ? animation.curve.trim() : "";
  const curve = rawCurve !== "" ? rawCurve : "easeout";
  return { enabled: enabled, duration: duration, curve: curve };
}

function clampNumber(value, min, max, fallback) {
  const number = Number(value);
  if (!Number.isFinite(number)) return fallback;
  return Math.max(min, Math.min(max, number));
}

function eventSummary(draft, key) {
  const animation = animationObject(draft);
  const eventKey = String(key || "");
  const table = plainTable(animation[eventKey]);
  const global = globalSettings(draft);

  const hasDuration = table.duration_ms !== undefined && Number.isFinite(Number(table.duration_ms));
  let duration = global.duration;
  let durationMode = "inherited";
  if (hasDuration) {
    duration = clampDuration(table.duration_ms, global.duration);
    durationMode = "own";
  } else if (EVENT_DURATION_DEFAULTS[eventKey] !== undefined) {
    duration = EVENT_DURATION_DEFAULTS[eventKey];
    durationMode = "default";
  }

  const hasCurve = typeof table.curve === "string" && table.curve.trim() !== "";
  const rawGlobalCurve = typeof animation.curve === "string" ? animation.curve.trim() : "";
  const inheritedCurve = rawGlobalCurve !== "" ? rawGlobalCurve : (EVENT_CURVE_DEFAULTS[eventKey] || "easeout");
  const curve = hasCurve ? table.curve.trim() : inheritedCurve;

  const hasEnabled = typeof table.enabled === "boolean";
  const enabled = hasEnabled ? table.enabled : (eventKey === "layers" ? false : true);

  const hasEffect = typeof table.effect === "string" && table.effect.trim() !== "";
  const effect = hasEffect ? table.effect.trim() : "";

  const hasStyle = typeof table.style === "string" && table.style.trim() !== "";
  const style = hasStyle ? table.style.trim() : (EVENT_STYLE_DEFAULTS[eventKey] || "");
  const styleNone = (eventKey === "windows_in" || eventKey === "windows_out") && style === "none";

  const hasScale = table.scale !== undefined && Number.isFinite(Number(table.scale));
  const scale = hasScale
    ? clampNumber(table.scale, 0.1, 1, 0.5)
    : (EVENT_SCALE_DEFAULTS[eventKey] !== undefined ? EVENT_SCALE_DEFAULTS[eventKey] : 0.7);

  const hasDim = table.dim !== undefined && Number.isFinite(Number(table.dim));
  const dim = hasDim
    ? clampNumber(table.dim, 0, 1, 0)
    : (EVENT_DIM_DEFAULTS[eventKey] !== undefined ? EVENT_DIM_DEFAULTS[eventKey] : 0);

  const blur = typeof table.blur === "boolean" ? table.blur : false;

  const overview = eventKey === "overview";
  const hasWorkspaceCurve = overview && typeof table.workspace_curve === "string" && table.workspace_curve.trim() !== "";
  const workspaceCurve = !overview ? "" : hasWorkspaceCurve ? table.workspace_curve.trim() : (rawGlobalCurve || "spring:1,1000");

  const response = sampler(curve, draft);
  const timingOwn = [];
  if (hasDuration) timingOwn.push("duration_ms");
  if (hasCurve) timingOwn.push("curve");
  if (hasWorkspaceCurve) timingOwn.push("workspace_curve");

  return {
    key: eventKey,
    enabled: enabled,
    enabledOwn: hasEnabled,
    active: global.enabled && enabled && !styleNone,
    globalEnabled: global.enabled,
    duration: duration,
    durationMode: durationMode,
    durationOwn: hasDuration,
    curve: curve,
    curveInherited: !hasCurve,
    curveOwn: hasCurve,
    isSpring: response.isSpring,
    naturalDuration: response.isSpring ? response.naturalDuration : duration,
    effect: effect,
    effectOwn: hasEffect,
    style: style,
    styleOwn: hasStyle,
    styleNone: styleNone,
    scale: scale,
    dim: dim,
    blur: blur,
    workspaceCurve: workspaceCurve,
    workspaceCurveOwn: hasWorkspaceCurve,
    sampler: response,
    timingOwn: timingOwn,
    hasTimingOverride: timingOwn.length > 0
  };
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

function parseBezierString(value) {
  const text = String(value || "").trim();
  const parts = text.split(",").map(part => Number(part.trim()));
  if (parts.length !== 4 || parts.some(part => !Number.isFinite(part))) return null;
  if (parts[0] < 0 || parts[0] > 1 || parts[2] < 0 || parts[2] > 1) return null;
  return parts;
}

function namedBezierValues(draft, name) {
  const beziers = animationObject(draft).beziers;
  const map = plainTable(beziers);
  const wanted = String(name || "").toLowerCase();
  for (const key of Object.keys(map)) {
    if (key.toLowerCase() !== wanted) continue;
    const values = map[key];
    return Array.isArray(values) && values.length === 4 ? values.map(Number) : null;
  }
  return null;
}

function namedSpringValues(draft, name) {
  const springs = animationObject(draft).springs;
  const map = plainTable(springs);
  const wanted = String(name || "").toLowerCase();
  for (const key of Object.keys(map)) {
    if (key.toLowerCase() !== wanted) continue;
    const value = plainTable(map[key]);
    const damping = Number(value.damping);
    const stiffness = Number(value.stiffness);
    if (!Number.isFinite(damping) || !Number.isFinite(stiffness)) return null;
    return {
      damping: Math.max(0.01, Math.min(5, damping)),
      stiffness: Math.max(1, Math.min(10000, stiffness))
    };
  }
  return null;
}

function cubicBezier(x1, y1, x2, y2) {
  const cx = 3 * x1;
  const bx = 3 * (x2 - x1) - cx;
  const ax = 1 - cx - bx;
  const cy = 3 * y1;
  const by = 3 * (y2 - y1) - cy;
  const ay = 1 - cy - by;

  function sampleX(t) {
    return ((ax * t + bx) * t + cx) * t;
  }
  function sampleY(t) {
    return ((ay * t + by) * t + cy) * t;
  }
  function slopeX(t) {
    return (3 * ax * t + 2 * bx) * t + cx;
  }

  return function (x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    let t = x;
    for (let i = 0; i < 8; i++) {
      const delta = sampleX(t) - x;
      if (Math.abs(delta) < 1e-4) break;
      const slope = slopeX(t);
      if (Math.abs(slope) < 1e-6) break;
      t -= delta / slope;
      if (t < 0) t = 0;
      else if (t > 1) t = 1;
    }
    if (Math.abs(sampleX(t) - x) > 1e-3) {
      let low = 0;
      let high = 1;
      t = x;
      for (let i = 0; i < 20; i++) {
        t = (low + high) / 2;
        if (sampleX(t) < x) low = t;
        else high = t;
      }
    }
    return sampleY(t);
  };
}

function outQuad(t) { return 1 - (1 - t) * (1 - t); }
function inQuad(t) { return t * t; }
function inOutQuad(t) { return t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2; }
function outCubic(t) { return 1 - Math.pow(1 - t, 3); }
function inCubic(t) { return t * t * t; }
function inOutCubic(t) { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2; }
function outQuart(t) { return 1 - Math.pow(1 - t, 4); }
function inQuart(t) { return t * t * t * t; }
function inOutQuart(t) { return t < 0.5 ? 8 * t * t * t * t : 1 - Math.pow(-2 * t + 2, 4) / 2; }
function outQuint(t) { return 1 - Math.pow(1 - t, 5); }
function inQuint(t) { return t * t * t * t * t; }
function inOutQuint(t) { return t < 0.5 ? 16 * t * t * t * t * t : 1 - Math.pow(-2 * t + 2, 5) / 2; }
function outExpo(t) { return t >= 1 ? 1 : 1 - Math.pow(2, -10 * t); }
function inExpo(t) { return t <= 0 ? 0 : Math.pow(2, 10 * t - 10); }
function inOutExpo(t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  return t < 0.5 ? Math.pow(2, 20 * t - 10) / 2 : (2 - Math.pow(2, -20 * t + 10)) / 2;
}
function outCirc(t) { return Math.sqrt(1 - Math.pow(t - 1, 2)); }
function inCirc(t) { return 1 - Math.sqrt(1 - t * t); }
function inOutCirc(t) {
  return t < 0.5
    ? (1 - Math.sqrt(1 - Math.pow(2 * t, 2))) / 2
    : (Math.sqrt(1 - Math.pow(-2 * t + 2, 2)) + 1) / 2;
}
function outSine(t) { return Math.sin(t * Math.PI / 2); }
function inSine(t) { return 1 - Math.cos(t * Math.PI / 2); }
function inOutSine(t) { return -(Math.cos(Math.PI * t) - 1) / 2; }
function outBack(t) {
  const c1 = 1.70158;
  const c3 = c1 + 1;
  return 1 + c3 * Math.pow(t - 1, 3) + c1 * Math.pow(t - 1, 2);
}
function inBack(t) {
  const c1 = 1.70158;
  const c3 = c1 + 1;
  return c3 * t * t * t - c1 * t * t;
}
function inOutBack(t) {
  const c1 = 1.70158;
  const c2 = c1 * 1.525;
  return t < 0.5
    ? (Math.pow(2 * t, 2) * ((c2 + 1) * 2 * t - c2)) / 2
    : (Math.pow(2 * t - 2, 2) * ((c2 + 1) * (t * 2 - 2) + c2) + 2) / 2;
}
function outBounce(t) {
  const n1 = 7.5625;
  const d1 = 2.75;
  if (t < 1 / d1) return n1 * t * t;
  if (t < 2 / d1) {
    const shifted = t - 1.5 / d1;
    return n1 * shifted * shifted + 0.75;
  }
  if (t < 2.5 / d1) {
    const shifted = t - 2.25 / d1;
    return n1 * shifted * shifted + 0.9375;
  }
  const shifted = t - 2.625 / d1;
  return n1 * shifted * shifted + 0.984375;
}
function inBounce(t) { return 1 - outBounce(1 - t); }
function inOutBounce(t) {
  return t < 0.5 ? (1 - outBounce(1 - 2 * t)) / 2 : (1 + outBounce(2 * t - 1)) / 2;
}
function outElastic(t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  const c4 = (2 * Math.PI) / 3;
  return Math.pow(2, -10 * t) * Math.sin((t * 10 - 0.75) * c4) + 1;
}
function inElastic(t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  const c4 = (2 * Math.PI) / 3;
  return -Math.pow(2, 10 * t - 10) * Math.sin((t * 10 - 10.75) * c4);
}
function inOutElastic(t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  const c5 = (2 * Math.PI) / 4.5;
  return t < 0.5
    ? -(Math.pow(2, 20 * t - 10) * Math.sin((20 * t - 11.125) * c5)) / 2
    : (Math.pow(2, -20 * t + 10) * Math.sin((20 * t - 11.125) * c5)) / 2 + 1;
}

function familyEvaluator(family, mode) {
  const table = {
    sine: { in: inSine, out: outSine, inout: inOutSine },
    quad: { in: inQuad, out: outQuad, inout: inOutQuad },
    cubic: { in: inCubic, out: outCubic, inout: inOutCubic },
    quart: { in: inQuart, out: outQuart, inout: inOutQuart },
    quint: { in: inQuint, out: outQuint, inout: inOutQuint },
    expo: { in: inExpo, out: outExpo, inout: inOutExpo },
    circ: { in: inCirc, out: outCirc, inout: inOutCirc },
    back: { in: inBack, out: outBack, inout: inOutBack },
    elastic: { in: inElastic, out: outElastic, inout: inOutElastic },
    bounce: { in: inBounce, out: outBounce, inout: inOutBounce }
  };
  const group = table[family];
  return group && group[mode] ? group[mode] : null;
}

function normalEvaluator(rawName) {
  const name = String(rawName || "").trim().toLowerCase();
  if (name === "linear") return t => t;
  if (name === "ease" || name === "default") return cubicBezier(0.25, 0.1, 0.25, 1);
  if (name === "easein") return cubicBezier(0.42, 0, 1, 1);
  if (name === "easeout") return cubicBezier(0, 0, 0.2, 1);
  if (name === "easeinout") return cubicBezier(0.42, 0, 0.58, 1);
  if (name === "snappy") return cubicBezier(0.2, 0.9, 0.25, 1);
  if (name === "smooth") return cubicBezier(0.45, 0, 0.15, 1);
  if (name === "stiff") return cubicBezier(0.2, 0, 0, 1);
  if (name === "overshoot") return cubicBezier(0.3, 1.5, 0.6, 0.95);
  if (name === "bouncy" || name === "bounce") return outBounce;
  if (name === "elastic") return outElastic;
  if (name === "back") return outBack;
  if (name === "cubic") return outCubic;
  if (name === "quad") return outQuad;
  if (name === "quart") return outQuart;
  if (name === "quint") return outQuint;
  if (name === "expo") return outExpo;
  if (name === "circ") return outCirc;
  const match = /^ease(inout|in|out)(sine|quad|cubic|quart|quint|expo|circ|back|elastic|bounce)$/.exec(name);
  if (match) return familyEvaluator(match[2], match[1]);
  return null;
}

function springDuration(damping, stiffness) {
  const d = Math.max(0.01, Math.min(5, Number(damping) || 1));
  const k = Math.max(1, Math.min(10000, Number(stiffness) || 900));
  const omega = Math.sqrt(k);
  let seconds;
  if (d < 0.999) {
    const ratio = d / Math.sqrt(Math.max(1e-4, 1 - d * d));
    seconds = Math.log(100 * (1 + ratio)) / Math.max(0.01, d * omega);
  } else if (d <= 1.001) {
    seconds = 6.6 / omega;
  } else {
    const root = Math.sqrt(d * d - 1);
    const slow = omega * (d - root);
    seconds = Math.log(60) / Math.max(0.01, slow);
  }
  return Math.round(Math.max(320, Math.min(1800, seconds * 1000)));
}

function springResponse(damping, stiffness, seconds) {
  const d = Math.max(0.01, Math.min(5, Number(damping) || 1));
  const k = Math.max(1, Math.min(10000, Number(stiffness) || 900));
  const omega = Math.sqrt(k);
  if (d < 0.999) {
    const omegaD = omega * Math.sqrt(1 - d * d);
    const decay = Math.exp(-d * omega * seconds);
    return 1 - decay * (Math.cos(omegaD * seconds) + (d * omega / omegaD) * Math.sin(omegaD * seconds));
  }
  if (d <= 1.001) {
    const decay = Math.exp(-omega * seconds);
    return 1 - decay * (1 + omega * seconds);
  }
  const root = Math.sqrt(d * d - 1);
  const r1 = -omega * (d - root);
  const r2 = -omega * (d + root);
  const a = r2 / (r1 - r2);
  const b = -r1 / (r1 - r2);
  return 1 + a * Math.exp(r1 * seconds) + b * Math.exp(r2 * seconds);
}

function sampler(curveText, draft) {
  const text = String(curveText === undefined || curveText === null ? "" : curveText).trim();
  let evaluator = null;
  let isSpring = false;
  let naturalDuration = 0;

  if (text !== "") {
    const parsedSpring = parseSpringString(text);
    const parsedBezier = parsedSpring ? null : parseBezierString(text);
    const namedSpring = !parsedSpring && !parsedBezier ? namedSpringValues(draft, text) : null;
    const namedBezier = !parsedSpring && !parsedBezier && !namedSpring ? namedBezierValues(draft, text) : null;
    const spring = parsedSpring || namedSpring || (text.toLowerCase() === "defaultspring" ? { damping: 1, stiffness: 900 } : null);

    if (spring) {
      isSpring = true;
      naturalDuration = springDuration(spring.damping, spring.stiffness);
      const seconds = naturalDuration / 1000;
      evaluator = function (t) {
        return springResponse(spring.damping, spring.stiffness, t * seconds);
      };
    } else if (parsedBezier) {
      evaluator = cubicBezier(parsedBezier[0], parsedBezier[1], parsedBezier[2], parsedBezier[3]);
    } else if (namedBezier) {
      evaluator = cubicBezier(namedBezier[0], namedBezier[1], namedBezier[2], namedBezier[3]);
    } else {
      evaluator = normalEvaluator(text) || normalEvaluator("easeout");
    }
  } else {
    evaluator = normalEvaluator("easeout");
  }

  const count = 64;
  const table = [];
  for (let i = 0; i <= count; i++) {
    const t = i / count;
    let y = t;
    try {
      y = evaluator(t);
    } catch (error) {
      y = t;
    }
    if (!Number.isFinite(y)) y = t;
    table.push(Math.max(-1.5, Math.min(2.5, y)));
  }
  table[0] = 0;
  table[count] = 1;

  return {
    table: table,
    isSpring: isSpring,
    naturalDuration: naturalDuration
  };
}

function evaluate(sample, progress) {
  const t = Math.max(0, Math.min(1, Number(progress) || 0));
  if (!sample || !sample.table || sample.table.length === 0) return t;
  const index = t * (sample.table.length - 1);
  const low = Math.floor(index);
  const high = Math.min(sample.table.length - 1, low + 1);
  const fraction = index - low;
  return sample.table[low] * (1 - fraction) + sample.table[high] * fraction;
}

function springSamples(damping, stiffness, count) {
  const total = Math.max(8, Math.min(96, Math.round(Number(count) || 36)));
  const d = clampNumber(damping, 0.01, 5, 1);
  const k = clampNumber(stiffness, 1, 10000, 900);
  const duration = springDuration(d, k) / 1000;
  const samples = [];
  for (let i = 0; i <= total; i++) {
    const x = i / total;
    let y = springResponse(d, k, x * duration);
    if (!Number.isFinite(y)) y = x;
    samples.push({ x: x, y: Math.max(-1.5, Math.min(2.5, y)) });
  }
  return samples;
}

function bezierSamples(values, count) {
  const total = Math.max(8, Math.min(96, Math.round(Number(count) || 36)));
  const v = Array.isArray(values) && values.length >= 4 ? values.map(Number) : [0.25, 0.1, 0.25, 1];
  const x1 = clampNumber(v[0], 0, 1, 0.25);
  const y1 = Number.isFinite(v[1]) ? v[1] : 0.1;
  const x2 = clampNumber(v[2], 0, 1, 0.25);
  const y2 = Number.isFinite(v[3]) ? v[3] : 1;
  const evaluator = cubicBezier(x1, y1, x2, y2);
  const samples = [];
  for (let i = 0; i <= total; i++) {
    const x = i / total;
    let y = evaluator(x);
    if (!Number.isFinite(y)) y = x;
    samples.push({ x: x, y: y });
  }
  return samples;
}
