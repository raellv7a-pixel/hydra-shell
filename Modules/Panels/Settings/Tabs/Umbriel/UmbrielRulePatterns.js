.pragma library

// Pure helpers for Umbriel Studio layout/rule/layer pages. Escaped, anchored
// patterns keep user-facing text from becoming an accidental regular expression.

function escapeRegex(text) {
  return String(text === undefined || text === null ? "" : text).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function exactPattern(text) {
  return "^" + escapeRegex(text) + "$";
}

function containsPattern(text) {
  return escapeRegex(text);
}

function decodeLiteral(inner) {
  const metas = ".*+?^${}()|[]{}\\";
  let out = "";
  for (let i = 0; i < inner.length; i++) {
    const ch = inner.charAt(i);
    if (ch === "\\") {
      if (i + 1 >= inner.length)
        return null;
      const next = inner.charAt(++i);
      if (metas.indexOf(next) === -1)
        return null;
      out += next;
    } else {
      if (metas.indexOf(ch) !== -1)
        return null;
      out += ch;
    }
  }
  return out;
}

function literalExact(value) {
  if (typeof value !== "string" || value.length < 2)
    return null;
  if (!value.startsWith("^") || !value.endsWith("$"))
    return null;
  return decodeLiteral(value.slice(1, -1));
}

function literalContains(value) {
  if (typeof value !== "string")
    return null;
  return decodeLiteral(value);
}

function firstString(value) {
  if (typeof value === "string")
    return value;
  if (Array.isArray(value) && value.length === 1 && typeof value[0] === "string")
    return value[0];
  return null;
}

function plainValue(value) {
  if (value === undefined || value === null)
    return "";
  return String(value);
}

// Decodes a pattern written as plain escaped text (exact or substring). Returns
// null for regex arrays, multi-pattern arrays or regex syntax we did not emit.
function decodedLiteral(value) {
  const raw = firstString(value);
  if (raw === null)
    return null;
  const exact = literalExact(raw);
  if (exact !== null)
    return exact;
  return literalContains(raw);
}

function isCustomPattern(value) {
  return decodedLiteral(value) === null;
}

// Removes empty tables after a field is cleared so the sparse draft does not
// accumulate dead sub-tables. Arrays stay intact because [] is a real TOML value.
function pruneTables(value) {
  if (!value || typeof value !== "object" || Array.isArray(value))
    return value;
  const out = {};
  for (const key of Object.keys(value)) {
    const item = value[key];
    if (item === undefined)
      continue;
    if (item && typeof item === "object" && !Array.isArray(item)) {
      const child = pruneTables(item);
      if (Object.keys(child).length > 0)
        out[key] = child;
    } else {
      out[key] = item;
    }
  }
  return out;
}

// Keeps a window rule valid after any edit: prunes empty tables and, whenever
// default_position is present, supplies the x/y integers native validation
// requires while preserving any related position fields already set.
function normalizeRule(value) {
  const rule = pruneTables(value);
  if (!rule || typeof rule !== "object" || Array.isArray(rule))
    return rule;
  const position = rule.default_position;
  if (position && typeof position === "object" && !Array.isArray(position) && Object.keys(position).length > 0) {
    if (!Number.isInteger(position.x))
      position.x = 0;
    if (!Number.isInteger(position.y))
      position.y = 0;
  }
  return rule;
}

function scratchpadNames(draft) {
  const pads = draft && Array.isArray(draft.scratchpad) ? draft.scratchpad : [];
  const names = [];
  for (const pad of pads) {
    const name = pad && typeof pad.name === "string" ? pad.name : "";
    if (name && names.indexOf(name) === -1)
      names.push(name);
  }
  return names;
}

function isAutomaticScratchpadRule(rule, padNames) {
  if (!rule || typeof rule !== "object" || Array.isArray(rule))
    return false;
  if (typeof rule.default_scratchpad !== "string" || !rule.default_scratchpad)
    return false;
  if (!padNames || padNames.indexOf(rule.default_scratchpad) === -1)
    return false;
  const match = rule.match;
  return !!match && typeof match === "object" && !Array.isArray(match) &&
         Object.prototype.hasOwnProperty.call(match, "app_id") && match.app_id !== undefined && match.app_id !== null;
}

// Returns visible rules with their original array indexes, preserving hidden
// automatic scratchpad rules in the underlying list.
function visibleRules(rules, padNames) {
  const list = Array.isArray(rules) ? rules : [];
  const result = [];
  for (let index = 0; index < list.length; index++) {
    const rule = list[index];
    if (!rule || typeof rule !== "object" || Array.isArray(rule))
      continue;
    if (isAutomaticScratchpadRule(rule, padNames))
      continue;
    result.push({
      rule: rule,
      index: index,
      position: result.length
    });
  }
  return result;
}

function hasCriteria(rule) {
  const match = rule && rule.match;
  return !!match && typeof match === "object" && !Array.isArray(match) && Object.keys(match).length > 0;
}

function hasEffects(rule) {
  if (!rule || typeof rule !== "object")
    return false;
  for (const key of Object.keys(rule)) {
    if (key !== "match" && rule[key] !== undefined)
      return true;
  }
  return false;
}

function hasOwn(object, key) {
  return !!object && typeof object === "object" && Object.prototype.hasOwnProperty.call(object, key);
}

// --- Guided appearance, preview and validation helpers ---------------------

const BORDER_COLORS = {
  border_color_focused: { sub: "focused", fallback: "#7aa3ffff" },
  border_color_unfocused: { sub: "unfocused", fallback: "#292933ff" },
  border_color_outer: { sub: "outer", fallback: "#1a1a1fff" }
};

const BORDER_NUMBERS = {
  border_width: { fallback: 2 },
  outer_border_width: { fallback: 0 },
  corner_radius: { fallback: 10 }
};

const NUMBER_RANGES = {
  border_width: [0, 100, "int"],
  outer_border_width: [0, 100, "int"],
  corner_radius: [0, 100, "int"],
  opacity: [0, 1, "float"]
};

const EFFECT_KINDS = {
  border_effect: "border",
  window_effect: "window",
  backdrop_effect: "backdrop"
};

const REGEX_MATCH_KEYS = ["app_id", "title", "output", "xdg_tag"];
const COLOR_PATTERN = /^#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?$/;

function isValidColor(value) {
  return typeof value === "string" && COLOR_PATTERN.test(value);
}

function normalizeColor(value, fallback) {
  if (isValidColor(value))
    return String(value).toLowerCase();
  if (isValidColor(fallback))
    return String(fallback).toLowerCase();
  return "#000000ff";
}

function globalBorderColor(draft, key) {
  const info = BORDER_COLORS[key];
  if (!info)
    return "#000000ff";
  const colors = draft && draft.colors && typeof draft.colors === "object" ? draft.colors : null;
  const border = colors && colors.border && typeof colors.border === "object" ? colors.border : null;
  return normalizeColor(border ? border[info.sub] : undefined, info.fallback);
}

function globalBorderNumber(draft, key) {
  const info = BORDER_NUMBERS[key];
  if (!info)
    return 0;
  const appearance = draft && draft.appearance && typeof draft.appearance === "object" ? draft.appearance : null;
  const raw = appearance ? appearance[key] : undefined;
  return typeof raw === "number" && Number.isFinite(raw) ? raw : info.fallback;
}

function borderColorState(rule, draft, key) {
  const hasValue = hasOwn(rule, key) && rule[key] !== undefined && rule[key] !== null;
  const raw = hasValue ? rule[key] : undefined;
  const valid = !hasValue || isValidColor(raw);
  const inherited = globalBorderColor(draft, key);
  return {
    "key": key,
    "custom": hasValue,
    "valid": valid,
    "raw": raw,
    "inherited": inherited,
    "effective": hasValue && valid ? String(raw).toLowerCase() : inherited
  };
}

function borderNumberState(rule, draft, key) {
  const hasValue = hasOwn(rule, key) && rule[key] !== undefined && rule[key] !== null;
  const raw = hasValue ? rule[key] : undefined;
  const spec = NUMBER_RANGES[key] || [Number.NEGATIVE_INFINITY, Number.POSITIVE_INFINITY, "float"];
  const valid = !hasValue || (typeof raw === "number" && Number.isFinite(raw) &&
                              (spec[2] !== "int" || Number.isInteger(raw)) && raw >= spec[0] && raw <= spec[1]);
  const inherited = globalBorderNumber(draft, key);
  return {
    "key": key,
    "custom": hasValue,
    "valid": valid,
    "raw": raw,
    "inherited": inherited,
    "effective": hasValue && valid ? raw : inherited
  };
}

function borderEffectState(rule, key) {
  const hasValue = hasOwn(rule, key) && typeof rule[key] === "string" && rule[key] !== "";
  const value = hasValue ? String(rule[key]) : "";
  return {
    "key": key,
    "custom": hasValue,
    "value": value,
    "off": value === "off",
    "effective": value === "off" ? "" : value
  };
}

function borderOverrideKeys(rule) {
  const result = [];
  if (!rule || typeof rule !== "object" || Array.isArray(rule))
    return result;
  const keys = Object.keys(BORDER_COLORS).concat(Object.keys(BORDER_NUMBERS),
                                                 ["border_effect", "border_effect_unfocused",
                                                  "window_effect", "backdrop_effect"]);
  for (const key of keys) {
    if (hasOwn(rule, key) && rule[key] !== undefined)
      result.push(key);
  }
  return result;
}

function effectTable(draft, table) {
  const effects = draft && draft.effects && typeof draft.effects === "object" ? draft.effects : null;
  const entries = effects ? effects[table] : null;
  return entries && typeof entries === "object" && !Array.isArray(entries) ? entries : null;
}

// Studio owns only part of the configuration. Absence here is not proof
// that a referenced preset, pool or scratchpad is missing at runtime.
function effectInDraft(draft, kind, name) {
  for (const table of ["preset", "pool"]) {
    const entries = effectTable(draft, table);
    if (hasOwn(entries, name) && entries[name] && entries[name].kind === kind)
      return true;
  }
  return false;
}

function ruleEffectKeys(rule) {
  if (!rule || typeof rule !== "object" || Array.isArray(rule))
    return [];
  return Object.keys(rule).filter(key => key !== "match" && rule[key] !== undefined);
}

function valueList(value) {
  if (Array.isArray(value))
    return value.filter(item => typeof item === "string");
  if (typeof value === "string")
    return [value];
  return [];
}

// Advisory only: the compositor is authoritative. Flag non-portable
// lookarounds/backreferences and do not reject inline regex flags just
// because the QML JavaScript engine does not implement them.
function patternNeedsReview(pattern) {
  const syntax = pattern.replace(/\\\\/g, "");
  if (/\(\?(?:[=!]|<[=!])|\\(?:[1-9]|k<)/.test(syntax))
    return true;
  if (/\(\?[imsRUux-]+[:)]/.test(syntax))
    return false;
  try {
    new RegExp(pattern);
    return false;
  } catch (error) {
    return true;
  }
}

// Compare the literal forms we understand without executing arbitrary
// user regexes on the UI thread. Other pairs remain possible overlaps.
function literalMayMatch(text, pattern) {
  const exact = literalExact(pattern);
  if (exact !== null)
    return text === exact;
  if (pattern.startsWith("^")) {
    const prefix = decodeLiteral(pattern.slice(1).replace(/\.\*\$?$/, ""));
    return prefix === null || text.startsWith(prefix);
  }
  if (pattern.endsWith("$")) {
    const suffix = decodeLiteral(pattern.slice(0, -1));
    return suffix === null || text.endsWith(suffix);
  }
  const substring = literalContains(pattern);
  return substring === null || text.includes(substring);
}

function patternsMayOverlap(left, right) {
  const a = valueList(left);
  const b = valueList(right);
  if (!a.length || !b.length)
    return true;
  for (const first of a) {
    const exact = literalExact(first);
    for (const second of b) {
      if (exact !== null) {
        if (literalMayMatch(exact, second))
          return true;
      } else {
        const other = literalExact(second);
        if (other === null || literalMayMatch(other, first))
          return true;
      }
    }
  }
  return false;
}

// Returns false only when the selectors provably cannot match the same window.
function rulesOverlap(left, right) {
  if (!left || typeof left !== "object" || !right || typeof right !== "object")
    return true;
  const a = left.match && typeof left.match === "object" && !Array.isArray(left.match) ? left.match : {};
  const b = right.match && typeof right.match === "object" && !Array.isArray(right.match) ? right.match : {};
  for (const key of REGEX_MATCH_KEYS) {
    if (hasOwn(a, key) && hasOwn(b, key) && !patternsMayOverlap(a[key], b[key]))
      return false;
  }
  if (hasOwn(a, "layout") && hasOwn(b, "layout")) {
    const la = valueList(a.layout);
    const lb = valueList(b.layout);
    if (la.length > 0 && lb.length > 0 && !la.some(item => lb.indexOf(item) !== -1))
      return false;
  }
  if (hasOwn(a, "content_type") && hasOwn(b, "content_type") &&
      typeof a.content_type === "string" && typeof b.content_type === "string" &&
      a.content_type !== b.content_type)
    return false;
  for (const key of Object.keys(a)) {
    if (typeof a[key] === "boolean" && hasOwn(b, key) && typeof b[key] === "boolean" && a[key] !== b[key])
      return false;
  }
  return true;
}

// Cross-rule report: overlapping rules plus the effect keys that compete.
function ruleInteractions(rule, index, rules) {
  const list = Array.isArray(rules) ? rules : [];
  const ownKeys = ruleEffectKeys(rule);
  const result = [];
  for (let i = 0; i < list.length; i++) {
    if (i === index)
      continue;
    const other = list[i];
    if (!other || typeof other !== "object" || Array.isArray(other))
      continue;
    if (!rulesOverlap(rule, other))
      continue;
    const shared = [];
    for (const key of ownKeys) {
      if (hasOwn(other, key) && other[key] !== undefined && other[key] !== null)
        shared.push(key);
    }
    result.push({
      "index": i,
      "position": i + 1,
      "later": i > index,
      "shared": shared
    });
  }
  return result;
}

function validateRule(rule, draft) {
  const issues = [];
  const value = rule && typeof rule === "object" && !Array.isArray(rule) ? rule : {};
  const match = value.match && typeof value.match === "object" && !Array.isArray(value.match) ? value.match : {};
  if (Object.keys(match).length === 0)
    issues.push({ "code": "no-criteria", "tone": "error" });
  if (!hasEffects(value))
    issues.push({ "code": "no-actions", "tone": "warning" });
  for (const key of REGEX_MATCH_KEYS) {
    if (!hasOwn(match, key))
      continue;
    for (const pattern of valueList(match[key])) {
      if (patternNeedsReview(pattern)) {
        issues.push({
          "code": "invalid-regex",
          "tone": "warning",
          "field": key,
          "pattern": pattern
        });
        break;
      }
    }
  }
  for (const key of Object.keys(BORDER_COLORS)) {
    if (hasOwn(value, key) && value[key] !== undefined && !isValidColor(value[key]))
      issues.push({ "code": "invalid-color", "tone": "error", "field": key, "value": String(value[key]) });
  }
  for (const key of Object.keys(NUMBER_RANGES)) {
    if (!hasOwn(value, key) || value[key] === undefined)
      continue;
    const spec = NUMBER_RANGES[key];
    const raw = value[key];
    let valid = typeof raw === "number" && Number.isFinite(raw);
    if (valid && spec[2] === "int")
      valid = Number.isInteger(raw);
    if (!valid || raw < spec[0] || raw > spec[1])
      issues.push({ "code": "invalid-number", "tone": "error", "field": key, "value": String(raw),
                    "min": spec[0], "max": spec[1] });
  }
  for (const key of Object.keys(EFFECT_KINDS)) {
    if (typeof value[key] !== "string" || value[key] === "" || value[key] === "off")
      continue;
    if (!effectInDraft(draft, EFFECT_KINDS[key], value[key]))
      issues.push({ "code": "unknown-effect", "tone": "info", "field": key,
                    "value": value[key], "kind": EFFECT_KINDS[key] });
  }
  if (typeof value.default_scratchpad === "string" && value.default_scratchpad !== "") {
    if (value.default_scratchpad !== "default" && !scratchpadNames(draft).includes(value.default_scratchpad))
      issues.push({ "code": "missing-scratchpad", "tone": "info", "value": value.default_scratchpad });
  }
  return issues;
}

function ruleIssueCount(rule, index, rules, draft) {
  const validation = validateRule(rule, draft).filter(issue => issue.tone !== "info");
  const conflicts = ruleInteractions(rule, index, rules).filter(item => item.shared.length > 0);
  return validation.length + conflicts.length;
}
