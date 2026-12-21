.pragma library

const META = "^$\\.*+?()[]{}|";

function clone(value) {
  return value === undefined || value === null ? value : JSON.parse(JSON.stringify(value));
}

function escapeRegex(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function exactPattern(value) {
  return "^" + escapeRegex(value) + "$";
}

// Returns the literal value when a stored selector is an exact-match pattern
// written as a plain literal or with regex escapes/anchors. Returns "" for
// patterns using regex features (character classes, quantifiers, groups, ...).
function literal(pattern) {
  const source = String(pattern === undefined || pattern === null ? "" : pattern);
  if (source === "")
    return "";
  let value = source;
  if (value.length >= 2 && value.charAt(0) === "^" && value.charAt(value.length - 1) === "$")
    value = value.slice(1, -1);
  let result = "";
  let escaped = false;
  for (let index = 0; index < value.length; index++) {
    const character = value.charAt(index);
    if (escaped) {
      if (META.indexOf(character) === -1)
        return "";
      result += character;
      escaped = false;
      continue;
    }
    if (character === "\\") {
      escaped = true;
      continue;
    }
    if (META.indexOf(character) !== -1)
      return "";
    result += character;
  }
  if (escaped)
    return "";
  return result;
}

function patternList(value) {
  if (Array.isArray(value))
    return value.filter(item => typeof item === "string" && item !== "");
  if (typeof value === "string" && value !== "")
    return [value];
  return [];
}

function toField(patterns) {
  const items = (patterns || []).filter(item => typeof item === "string" && item !== "");
  if (items.length === 0)
    return undefined;
  return items.length === 1 ? items[0] : items.slice();
}

function hasPattern(patterns, pattern) {
  return (patterns || []).indexOf(pattern) !== -1;
}

function addPattern(patterns, pattern) {
  const items = patterns ? patterns.slice() : [];
  if (!pattern || items.indexOf(pattern) !== -1)
    return items;
  items.push(pattern);
  return items;
}

function removePattern(patterns, pattern) {
  return (patterns || []).filter(item => item !== pattern);
}

function rulePatterns(rule, key) {
  const match = rule && typeof rule === "object" && rule.match && typeof rule.match === "object" ? rule.match : {};
  return patternList(match[key]);
}

function ruleGlobals(rule) {
  const value = rule && typeof rule === "object" ? rule.allow_globals : undefined;
  if (!Array.isArray(value))
    return [];
  const result = [];
  for (const item of value) {
    if (typeof item === "string" && item && result.indexOf(item) === -1)
      result.push(item);
  }
  return result;
}

function withRulePatterns(rule, key, patterns) {
  const next = clone(rule && typeof rule === "object" ? rule : {});
  if (!next.match || typeof next.match !== "object")
    next.match = {};
  const value = toField(patterns);
  if (value === undefined)
    delete next.match[key];
  else
    next.match[key] = value;
  if (Object.keys(next.match).length === 0)
    delete next.match;
  return next;
}

function withRuleGlobals(rule, globals) {
  const next = clone(rule && typeof rule === "object" ? rule : {});
  next.allow_globals = (globals || []).slice();
  return next;
}

function ruleHasSelector(rule) {
  return rulePatterns(rule, "app_id").length > 0 || rulePatterns(rule, "sandbox_engine").length > 0;
}

function ruleValid(rule) {
  return ruleHasSelector(rule) && ruleGlobals(rule).length > 0;
}

function cleanRule(rule) {
  const next = clone(rule && typeof rule === "object" ? rule : {});
  const appPatterns = rulePatterns(next, "app_id");
  const enginePatterns = rulePatterns(next, "sandbox_engine");
  if (appPatterns.length > 0)
    next.match = next.match || {};
  if (enginePatterns.length > 0 && !next.match)
    next.match = {};
  next.allow_globals = ruleGlobals(next);
  return next;
}

function globalKey(name) {
  return "studioAccess.global-" + String(name || "");
}

function globalDescriptionKey(name) {
  return "studioAccess.global-desc-" + String(name || "");
}
