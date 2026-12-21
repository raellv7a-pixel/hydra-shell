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
