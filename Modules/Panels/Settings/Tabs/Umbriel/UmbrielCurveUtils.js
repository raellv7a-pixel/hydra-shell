.pragma library

// Curve editing helpers shared by the Umbriel curve preview and its
// curve-specific controls. Model strings always use dot decimals; display
// helpers accept the active locale decimal separator.

const BEZIER_DEFAULT = [0.25, 0.1, 0.25, 1];
const BEZIER_DECIMALS = 3;
const BEZIER_X_MIN = 0;
const BEZIER_X_MAX = 1;
const BEZIER_Y_MIN = -2;
const BEZIER_Y_MAX = 3;
const SPRING_DAMPING_DECIMALS = 2;
const SPRING_STIFFNESS_DECIMALS = 0;
const SPRING_DAMPING_MIN = 0.01;
const SPRING_DAMPING_MAX = 5;
const SPRING_STIFFNESS_MIN = 1;
const SPRING_STIFFNESS_MAX = 10000;

function toList(value) {
  if (Array.isArray(value))
    return value.slice();
  if (value !== null && typeof value === "object" &&
      typeof value.length === "number" && typeof value.slice === "function") {
    const out = [];
    for (let index = 0; index < value.length; ++index)
      out.push(value[index]);
    return out;
  }
  return null;
}

function isNumeric(value) {
  if (value === undefined || value === null || typeof value === "boolean")
    return false;
  const text = typeof value === "string" ? value.trim() : value;
  if (text === "")
    return false;
  return Number.isFinite(Number(text));
}

function safeNumber(value, fallback) {
  return isNumeric(value) ? Number(value) : fallback;
}

function clamp(value, min, max) {
  const number = Number(value);
  if (!Number.isFinite(number))
    return min;
  return Math.max(min, Math.min(max, number));
}

// Shift decimal digits without introducing binary multiply/divide artifacts.
function shiftDecimal(value, places) {
  const parts = String(value).split(/[eE]/);
  return Number(parts[0] + "e" + (Number(parts[1] || 0) + places));
}

function quantize(value, decimals) {
  const number = Number(value);
  if (!Number.isFinite(number))
    return 0;
  const places = Math.max(0, Math.round(Number(decimals) || 0));
  if (places === 0) {
    const whole = Math.round(number);
    return whole === 0 ? 0 : whole;
  }
  if (Number.isInteger(number))
    return number === 0 ? 0 : number;
  const scaled = shiftDecimal(Math.abs(number), places);
  if (scaled >= Number.MAX_SAFE_INTEGER)
    return number;
  const roundedAbsolute = shiftDecimal(Math.round(scaled), -places);
  const rounded = number < 0 ? -roundedAbsolute : roundedAbsolute;
  return rounded === 0 ? 0 : rounded;
}

function bezierValues(values) {
  const list = toList(values);
  const result = [];
  for (let index = 0; index < 4; ++index) {
    const raw = list && index < list.length ? list[index] : undefined;
    result.push(isNumeric(raw) ? Number(raw) : BEZIER_DEFAULT[index]);
  }
  return result;
}

function savedBezier(values) {
  const list = toList(values);
  if (!list || list.length !== 4)
    return null;
  const result = [];
  for (let index = 0; index < 4; ++index) {
    if (!isNumeric(list[index]))
      return null;
    result.push(Number(list[index]));
  }
  return result;
}

function savedSpring(damping, stiffness) {
  if (!isNumeric(damping) || !isNumeric(stiffness))
    return null;
  return { damping: Number(damping), stiffness: Number(stiffness) };
}

function sameBezier(left, right) {
  const a = bezierValues(left);
  const b = bezierValues(right);
  for (let index = 0; index < 4; ++index) {
    if (quantize(a[index], BEZIER_DECIMALS) !== quantize(b[index], BEZIER_DECIMALS))
      return false;
  }
  return true;
}

function sameSpring(left, right) {
  if (!left || !right)
    return false;
  const dampingEqual = quantize(safeNumber(left.damping, 1), SPRING_DAMPING_DECIMALS) ===
    quantize(safeNumber(right.damping, 1), SPRING_DAMPING_DECIMALS);
  const stiffnessEqual = quantize(safeNumber(left.stiffness, 900), SPRING_STIFFNESS_DECIMALS) ===
    quantize(safeNumber(right.stiffness, 900), SPRING_STIFFNESS_DECIMALS);
  return dampingEqual && stiffnessEqual;
}

function formatFixed(value, decimals, decimalPoint) {
  const number = Number(value);
  const places = Math.max(0, Math.round(Number(decimals) || 0));
  if (!Number.isFinite(number))
    return "";
  const rounded = quantize(number, places);
  let text = rounded.toFixed(places);
  if (/^-0(?:\.0+)?$/.test(text))
    text = text.slice(1);
  const point = decimalPoint === undefined || decimalPoint === null || decimalPoint === ""
    ? "." : String(decimalPoint);
  return point === "." ? text : text.replace(".", point);
}

function formatSignedDelta(value, decimals, decimalPoint) {
  const places = Math.max(0, Math.round(Number(decimals) || 0));
  const rounded = quantize(value, places);
  if (rounded === 0)
    return formatFixed(0, places, decimalPoint);
  return (rounded > 0 ? "+" : "-") + formatFixed(Math.abs(rounded), places, decimalPoint);
}

function formatBezierValues(values, decimalPoint) {
  const list = bezierValues(values);
  return list.map(value => formatFixed(value, BEZIER_DECIMALS, decimalPoint)).join(", ");
}

// Canonical inline model string: comma-separated values, dot decimals, up to
// three decimals because the stored Bézier model uses 0.001 resolution.
function formatBezierString(values) {
  const list = bezierValues(values);
  return list.map(value => String(quantize(value, BEZIER_DECIMALS))).join(", ");
}

// Canonical inline model string: spring:damping,stiffness with dot decimals.
function formatSpringString(damping, stiffness) {
  const d = quantize(safeNumber(damping, 1), SPRING_DAMPING_DECIMALS);
  const k = quantize(safeNumber(stiffness, 900), SPRING_STIFFNESS_DECIMALS);
  return "spring:" + String(d) + "," + String(Math.round(k));
}

// Normalizes typed numbers using the active locale separators while still
// accepting the opposite mark when it unambiguously represents a decimal.
function normalizeNumberText(raw, decimalPoint, groupSeparator) {
  const decimal = decimalPoint === undefined || decimalPoint === null || decimalPoint === ""
    ? "." : String(decimalPoint);
  const group = groupSeparator === undefined || groupSeparator === null
    ? (decimal === "," ? "." : ",") : String(groupSeparator);
  let text = String(raw === undefined || raw === null ? "" : raw).trim();
  if (text === "")
    return "";
  text = text.replace(/[\s\u00A0\u202F']/g, "");
  const other = decimal === "," ? "." : ",";
  if (text.indexOf(decimal) !== -1) {
    if (group !== "" && group !== decimal)
      text = text.split(group).join("");
    if (other !== decimal)
      text = text.split(other).join("");
    text = text.replace(decimal, ".");
  } else if (text.indexOf(other) !== -1) {
    const count = text.split(other).length - 1;
    const after = text.slice(text.lastIndexOf(other) + 1);
    const before = text.slice(0, text.lastIndexOf(other));
    const grouped = /^[+-]?[1-9]\d{0,2}$/.test(before) && /^\d{3}$/.test(after);
    text = count > 1 || grouped ? text.split(other).join("") : text.replace(other, ".");
  } else if (group !== "" && group !== other) {
    text = text.split(group).join("");
  }
  return text;
}
