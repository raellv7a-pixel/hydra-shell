.pragma library
.import "UmbrielRulePatterns.js" as Selectors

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

// --- Scope preview, deduplication and validation helpers -------------------

function uniqueStrings(list) {
  const result = [];
  for (const item of list || []) {
    if (typeof item === "string" && item && result.indexOf(item) === -1)
      result.push(item);
  }
  return result;
}

function duplicatePatterns(patterns) {
  const seen = Object.create(null);
  const duplicates = [];
  for (const pattern of patterns || []) {
    if (seen[pattern]) {
      if (duplicates.indexOf(pattern) === -1)
        duplicates.push(pattern);
      continue;
    }
    seen[pattern] = true;
  }
  return duplicates;
}

function duplicateGlobals(rule) {
  const seen = Object.create(null);
  const duplicates = [];
  const value = rule && Array.isArray(rule.allow_globals) ? rule.allow_globals : [];
  for (const item of value) {
    if (typeof item !== "string" || !item)
      continue;
    if (seen[item]) {
      if (duplicates.indexOf(item) === -1)
        duplicates.push(item);
      continue;
    }
    seen[item] = true;
  }
  return duplicates;
}

function invalidPatterns(patterns) {
  const invalid = [];
  for (const pattern of patterns || []) {
    if (typeof pattern !== "string" || !pattern)
      continue;
    if (Selectors.patternNeedsReview(pattern) && invalid.indexOf(pattern) === -1)
      invalid.push(pattern);
  }
  return invalid;
}

function ruleEnginePatterns(rule) {
  return rulePatterns(rule, "sandbox_engine");
}

function ruleOverlap(left, right) {
  if (!left || typeof left !== "object" || !right || typeof right !== "object")
    return true;
  return Selectors.patternsMayOverlap(rulePatterns(left, "app_id"), rulePatterns(right, "app_id")) &&
         Selectors.patternsMayOverlap(ruleEnginePatterns(left), ruleEnginePatterns(right));
}

function canRemovePattern(rule, key, pattern) {
  return rulePatterns(rule, key).some(item => item !== pattern) ||
         rulePatterns(rule, key === "app_id" ? "sandbox_engine" : "app_id").length > 0;
}

function canRemoveGlobals(rule, names) {
  return ruleGlobals(rule).some(name => !names.includes(name));
}

function ruleInteractions(rule, index, rules) {
  const list = Array.isArray(rules) ? rules : [];
  const globals = ruleGlobals(rule);
  const result = [];
  for (let i = 0; i < list.length; i++) {
    if (i === index)
      continue;
    const other = list[i];
    if (!other || typeof other !== "object" || Array.isArray(other))
      continue;
    if (!ruleOverlap(rule, other))
      continue;
    const otherGlobals = ruleGlobals(other);
    const shared = globals.filter(name => otherGlobals.indexOf(name) !== -1);
    result.push({
      "index": i,
      "position": i + 1,
      "shared": shared
    });
  }
  return result;
}

function dedupeRule(rule) {
  const next = clone(rule && typeof rule === "object" ? rule : {});
  next.match = next.match && typeof next.match === "object" && !Array.isArray(next.match) ? next.match : {};
  for (const key of ["app_id", "sandbox_engine"]) {
    if (!Array.isArray(next.match[key]))
      continue;
    next.match[key] = uniqueStrings(next.match[key]);
    if (next.match[key].length === 1)
      next.match[key] = next.match[key][0];
    else if (next.match[key].length === 0)
      delete next.match[key];
  }
  if (Object.keys(next.match).length === 0)
    delete next.match;
  next.allow_globals = uniqueStrings(ruleGlobals(next));
  return next;
}

function ruleIssues(rule, catalog) {
  const issues = [];
  const value = rule && typeof rule === "object" && !Array.isArray(rule) ? rule : {};
  const apps = rulePatterns(value, "app_id");
  const engines = ruleEnginePatterns(value);
  const globals = ruleGlobals(value);
  if (apps.length + engines.length === 0)
    issues.push({ "code": "no-selector", "tone": "error" });
  if (globals.length === 0)
    issues.push({ "code": "no-globals", "tone": "error" });
  const duplicateApps = duplicatePatterns(apps);
  const duplicateEngines = duplicatePatterns(engines);
  if (duplicateApps.length > 0 || duplicateEngines.length > 0) {
    issues.push({
      "code": "duplicate-selectors",
      "tone": "warning",
      "apps": duplicateApps,
      "engines": duplicateEngines
    });
  }
  const duplicateCapabilities = duplicateGlobals(value);
  if (duplicateCapabilities.length > 0)
    issues.push({ "code": "duplicate-globals", "tone": "warning", "names": duplicateCapabilities });
  const invalidApps = invalidPatterns(apps);
  const invalidEngines = invalidPatterns(engines);
  for (const pattern of invalidApps)
    issues.push({ "code": "invalid-regex", "tone": "warning", "field": "app_id", "pattern": pattern });
  for (const pattern of invalidEngines)
    issues.push({ "code": "invalid-regex", "tone": "warning", "field": "sandbox_engine", "pattern": pattern });
  const blocked = globals.filter(name => name === "wp_security_context_manager_v1");
  if (blocked.length > 0)
    issues.push({ "code": "blocked-global", "tone": "error", "names": blocked });
  const known = Object.create(null);
  for (const entry of catalog || []) {
    if (entry && typeof entry.name === "string")
      known[entry.name] = true;
  }
  const allEntries = Array.isArray(catalog) ? catalog : [];
  if (allEntries.length > 0) {
    const unknown = globals.filter(name => !known[name] && name !== "wp_security_context_manager_v1");
    if (unknown.length > 0)
      issues.push({ "code": "unknown-globals", "tone": "warning", "names": unknown });
  }
  return issues;
}

function ruleRiskCounts(rule, catalog) {
  const counts = { "low": 0, "medium": 0, "high": 0, "unknown": 0 };
  const entries = Array.isArray(catalog) ? catalog : [];
  if (entries.length === 0) {
    counts.unknown = ruleGlobals(rule).length;
    return counts;
  }
  const byName = Object.create(null);
  for (const entry of entries) {
    if (entry && typeof entry.name === "string")
      byName[entry.name] = entry;
  }
  for (const name of ruleGlobals(rule)) {
    const entry = byName[name];
    if (!entry) {
      counts.unknown++;
      continue;
    }
    const risk = String(entry.risk || "medium");
    if (Object.prototype.hasOwnProperty.call(counts, risk))
      counts[risk]++;
    else
      counts.medium++;
  }
  return counts;
}

function securitySummary(rules, catalog) {
  const list = Array.isArray(rules) ? rules : [];
  const apps = [];
  const engines = [];
  const capabilities = [];
  let overlapCount = 0;
  let issueCount = 0;
  let blocked = 0;
  for (let index = 0; index < list.length; index++) {
    const rule = list[index];
    if (!rule || typeof rule !== "object" || Array.isArray(rule))
      continue;
    for (const pattern of rulePatterns(rule, "app_id"))
      apps.push(pattern);
    for (const pattern of ruleEnginePatterns(rule))
      engines.push(pattern);
    for (const name of ruleGlobals(rule))
      capabilities.push(name);
    for (let other = 0; other < index; other++) {
      if (list[other] && typeof list[other] === "object" && !Array.isArray(list[other]) && ruleOverlap(rule, list[other]))
        overlapCount++;
    }
    for (const issue of ruleIssues(rule, catalog)) {
      issueCount++;
      if (issue.code === "blocked-global")
        blocked += issue.names.length;
    }
  }
  const uniqueCapabilities = uniqueStrings(capabilities);
  const risk = ruleRiskCounts({ allow_globals: uniqueCapabilities }, catalog);
  return {
    "rules": list.length,
    "apps": uniqueStrings(apps).length,
    "engines": uniqueStrings(engines).length,
    "capabilities": uniqueCapabilities,
    "risk": risk,
    "overlaps": overlapCount,
    "issues": issueCount,
    "blocked": blocked
  };
}
