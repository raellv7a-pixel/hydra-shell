.pragma library

// Pure, immutable helpers for the Scratchpads page. Everything here works on
// plain JSON copies of Umbriel's native config so it can be unit tested
// without a compositor or QML runtime.

const ALL_SCRATCHPAD_COMMANDS = [
  "window-move-to-scratchpad",
  "window-toggle-scratchpad",
  "window-restore-from-scratchpad",
  "scratchpad-toggle",
  "scratchpad-focus-next",
  "scratchpad-window-cycle",
  "scratchpad-window-cycle-previous",
  "scratchpad-window-show-next",
  "scratchpad-window-show-previous"
];

const SHORTCUT_COMMANDS = {
  toggle: "scratchpad-toggle",
  move: "window-move-to-scratchpad"
};

const REGEX_META = "\\^$.*+?()[]{}|";
const DESKTOP_ID_RE = /^[A-Za-z0-9._+-]+$/;
const BARE_ARG_RE = /^[^\s"'\\]+$/;
const MODIFIER_CANON = {
  mod: "Mod",
  super: "Mod",
  logo: "Mod",
  win: "Mod",
  ctrl: "Ctrl",
  control: "Ctrl",
  alt: "Alt",
  shift: "Shift"
};
const MODIFIER_ORDER = ["Mod", "Ctrl", "Alt", "Shift"];
const KEY_CANON = {
  esc: "Escape",
  escape: "Escape",
  enter: "Return",
  return: "Return",
  space: "Space",
  comma: "Comma",
  period: "Period",
  print: "Print",
  left: "Left",
  right: "Right",
  up: "Up",
  down: "Down",
  tab: "Tab",
  backspace: "BackSpace",
  delete: "Delete",
  home: "Home",
  end: "End",
  insert: "Insert",
  pageup: "Prior",
  pagedown: "Next",
  prior: "Prior",
  next: "Next",
  minus: "Minus",
  equal: "Equal",
  bracketleft: "BracketLeft",
  bracketright: "BracketRight",
  backslash: "Backslash",
  semicolon: "Semicolon",
  apostrophe: "Apostrophe",
  quoteleft: "Grave",
  grave: "Grave",
  slash: "Slash",
  wheelup: "WheelUp",
  wheeldown: "WheelDown",
  wheelleft: "WheelLeft",
  wheelright: "WheelRight",
  mouseleft: "MouseLeft",
  mouseright: "MouseRight",
  mousemiddle: "MouseMiddle",
  mouseback: "MouseBack",
  mouseforward: "MouseForward"
};

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function clone(value) {
  return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
}

function getPads(draft) {
  return isPlainObject(draft) && Array.isArray(draft.scratchpad) ? draft.scratchpad : [];
}

function getRules(draft) {
  return isPlainObject(draft) && Array.isArray(draft.window_rule) ? draft.window_rule : [];
}

function getKeybinds(draft) {
  return isPlainObject(draft) && isPlainObject(draft.keybinds) ? draft.keybinds : {};
}

function escapeRegex(value) {
  const text = String(value ?? "");
  let result = "";
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    result += REGEX_META.indexOf(ch) !== -1 ? "\\" + ch : ch;
  }
  return result;
}

function anchoredAppId(appId) {
  return "^" + escapeRegex(appId) + "$";
}

// Only accepts the exact anchored literal form this page creates. Complex
// regexes stay in the general Rules editor and are never "adopted" here.
function decodeExactAnchored(pattern) {
  if (typeof pattern !== "string" || pattern.length < 3 || pattern[0] !== "^" || pattern[pattern.length - 1] !== "$")
    return "";
  const inner = pattern.slice(1, -1);
  let out = "";
  for (let i = 0; i < inner.length; i++) {
    const ch = inner[i];
    if (ch === "\\") {
      const next = inner[i + 1];
      if (!next || REGEX_META.indexOf(next) === -1)
        return "";
      out += next;
      i++;
    } else {
      if (REGEX_META.indexOf(ch) !== -1)
        return "";
      out += ch;
    }
  }
  if (!out)
    return "";
  return anchoredAppId(out) === pattern ? out : "";
}

function validatePadName(name, pads, exceptIndex) {
  const raw = String(name ?? "").trim();
  if (!raw)
    return { "ok": false, "error": "empty" };
  if (/[\u0000-\u001f\u007f]/.test(raw))
    return { "ok": false, "error": "control" };
  if (raw === "default")
    return { "ok": false, "error": "reserved" };
  const list = Array.isArray(pads) ? pads : [];
  for (let i = 0; i < list.length; i++) {
    if (i === exceptIndex)
      continue;
    if (isPlainObject(list[i]) && String(list[i].name ?? "") === raw)
      return { "ok": false, "error": "duplicate" };
  }
  return { "ok": true, "name": raw };
}

function createPad(draft, rawName) {
  const pads = getPads(draft);
  const check = validatePadName(rawName, pads, -1);
  if (!check.ok)
    return check;
  const next = pads.slice();
  next.push({ "name": check.name });
  return { "ok": true, "pads": next, "name": check.name };
}

function updatePadField(pads, index, key, value) {
  if (!Array.isArray(pads) || !isPlainObject(pads[index]) || typeof key !== "string" || !key)
    return pads;
  const next = pads.slice();
  const pad = Object.assign({}, pads[index]);
  if (value === undefined)
    delete pad[key];
  else
    pad[key] = clone(value);
  next[index] = pad;
  return next;
}

function setDottedValue(target, parts, value) {
  let cursor = target;
  for (let i = 0; i < parts.length - 1; i++) {
    if (!isPlainObject(cursor[parts[i]]))
      cursor[parts[i]] = {};
    cursor = cursor[parts[i]];
  }
  const last = parts[parts.length - 1];
  if (value === undefined)
    delete cursor[last];
  else
    cursor[last] = clone(value);
}

function removeDottedValue(target, parts) {
  if (!isPlainObject(target))
    return;
  const key = parts[0];
  if (parts.length === 1) {
    delete target[key];
    return;
  }
  if (!isPlainObject(target[key]))
    return;
  removeDottedValue(target[key], parts.slice(1));
  if (Object.keys(target[key]).length === 0)
    delete target[key];
}

function updateLayoutField(pads, index, key, value) {
  if (!Array.isArray(pads) || !isPlainObject(pads[index]) || typeof key !== "string" || !key)
    return pads;
  const parts = key.split(".");
  if (parts.some(part => !part || part === "__proto__" || part === "constructor" || part === "prototype"))
    return pads;
  const next = pads.slice();
  const pad = Object.assign({}, pads[index]);
  const layout = isPlainObject(pad.layout) ? clone(pad.layout) : {};
  if (value === undefined)
    removeDottedValue(layout, parts);
  else
    setDottedValue(layout, parts, value);
  if (Object.keys(layout).length > 0)
    pad.layout = layout;
  else
    delete pad.layout;
  next[index] = pad;
  return next;
}

// --- Window rules ---------------------------------------------------------

function dedicatedAppId(rule, padName) {
  if (!isPlainObject(rule) || typeof padName !== "string" || !padName)
    return "";
  const keys = Object.keys(rule);
  if (keys.length !== 2)
    return "";
  if (rule.default_scratchpad !== padName)
    return "";
  if (!isPlainObject(rule.match))
    return "";
  const matchKeys = Object.keys(rule.match);
  if (matchKeys.length !== 1 || matchKeys[0] !== "app_id")
    return "";
  return decodeExactAnchored(rule.match.app_id);
}

function appList(rules, padName) {
  if (!Array.isArray(rules) || typeof padName !== "string" || !padName)
    return [];
  const order = [];
  const byApp = {};
  for (let i = 0; i < rules.length; i++) {
    const appId = dedicatedAppId(rules[i], padName);
    if (!appId)
      continue;
    if (!byApp[appId]) {
      byApp[appId] = { "appId": appId, "count": 0, "ruleIndices": [] };
      order.push(appId);
    }
    byApp[appId].count++;
    byApp[appId].ruleIndices.push(i);
  }
  return order.map(id => byApp[id]);
}

function externalRulesForPad(rules, padName) {
  const result = [];
  if (!Array.isArray(rules) || typeof padName !== "string" || !padName)
    return result;
  for (let i = 0; i < rules.length; i++) {
    const rule = rules[i];
    if (!isPlainObject(rule) || rule.default_scratchpad !== padName)
      continue;
    if (dedicatedAppId(rule, padName) !== "")
      continue;
    result.push({
      "index": i,
      "pattern": isPlainObject(rule.match) && typeof rule.match.app_id === "string" ? rule.match.app_id : ""
    });
  }
  return result;
}

function appPadAssignments(rules, appId) {
  const pads = [];
  const externalPads = [];
  if (!Array.isArray(rules) || typeof appId !== "string" || !appId)
    return { "pads": pads, "externalPads": externalPads };
  const pattern = anchoredAppId(appId);
  for (let i = 0; i < rules.length; i++) {
    const rule = rules[i];
    if (!isPlainObject(rule) || typeof rule.default_scratchpad !== "string" || !rule.default_scratchpad)
      continue;
    const pad = rule.default_scratchpad;
    const dedicated = dedicatedAppId(rule, pad);
    if (dedicated === appId) {
      if (pads.indexOf(pad) === -1)
        pads.push(pad);
      continue;
    }
    if (isPlainObject(rule.match) && rule.match.app_id === pattern) {
      if (externalPads.indexOf(pad) === -1)
        externalPads.push(pad);
    }
  }
  return { "pads": pads, "externalPads": externalPads };
}

function addAppRule(rules, padName, appId) {
  const list = Array.isArray(rules) ? rules : [];
  if (typeof padName !== "string" || !padName || typeof appId !== "string" || !appId.trim())
    return { "status": "invalid", "rules": list };
  const id = appId.trim();
  if (appList(list, padName).some(app => app.appId === id))
    return { "status": "exists", "rules": list };
  const assignments = appPadAssignments(list, id);
  if (assignments.externalPads.indexOf(padName) !== -1)
    return { "status": "external-exists", "rules": list, "conflictPad": padName };
  for (const otherPad of assignments.pads) {
    if (otherPad !== padName)
      return { "status": "conflict", "rules": list, "conflictPad": otherPad };
  }
  for (const otherPad of assignments.externalPads) {
    if (otherPad !== padName)
      return { "status": "conflict", "rules": list, "conflictPad": otherPad };
  }
  const next = list.slice();
  next.push({
    "match": { "app_id": anchoredAppId(id) },
    "default_scratchpad": padName
  });
  return { "status": "added", "rules": next, "appId": id };
}

function removeAppRule(rules, padName, appId) {
  const list = Array.isArray(rules) ? rules : [];
  if (typeof padName !== "string" || !padName || typeof appId !== "string" || !appId)
    return { "rules": list, "removed": 0, "externalRemaining": 0 };
  const pattern = anchoredAppId(appId);
  const next = [];
  let removed = 0;
  let externalRemaining = 0;
  for (let i = 0; i < list.length; i++) {
    const rule = list[i];
    if (isPlainObject(rule) && rule.default_scratchpad === padName) {
      const dedicated = dedicatedAppId(rule, padName);
      if (dedicated === appId) {
        removed++;
        continue;
      }
      if (dedicated === "" && isPlainObject(rule.match) && rule.match.app_id === pattern)
        externalRemaining++;
    }
    next.push(rule);
  }
  return { "rules": removed > 0 ? next : list, "removed": removed, "externalRemaining": externalRemaining };
}

// --- Keybind actions and chords ------------------------------------------

function actionOfValue(value) {
  if (typeof value === "string")
    return value;
  if (isPlainObject(value)) {
    if (typeof value.action === "string")
      return value.action;
    if (typeof value.release === "string")
      return value.release;
  }
  return "";
}

function parseActionWords(action) {
  if (typeof action !== "string")
    return null;
  const words = [];
  const text = action;
  let i = 0;
  while (i < text.length) {
    while (i < text.length && /\s/.test(text[i]))
      i++;
    if (i >= text.length)
      break;
    let word = "";
    let quote = "";
    while (i < text.length) {
      const ch = text[i];
      if (quote) {
        if (ch === quote) {
          quote = "";
          i++;
          continue;
        }
        if (ch === "\\" && quote === '"' && i + 1 < text.length) {
          word += text[i + 1];
          i += 2;
          continue;
        }
        word += ch;
        i++;
        continue;
      }
      if (/\s/.test(ch))
        break;
      if (ch === "'" || ch === '"') {
        quote = ch;
        i++;
        continue;
      }
      if (ch === "\\" && i + 1 < text.length) {
        word += text[i + 1];
        i += 2;
        continue;
      }
      word += ch;
      i++;
    }
    if (quote)
      return null;
    words.push(word);
  }
  return words;
}

function formatActionArgument(value) {
  const text = String(value ?? "");
  if (BARE_ARG_RE.test(text))
    return text;
  return '"' + text.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"';
}

function formatPadAction(command, padName) {
  return command + " " + formatActionArgument(padName);
}

function targetForAction(action) {
  const words = parseActionWords(action);
  if (!words || words.length !== 2)
    return null;
  if (ALL_SCRATCHPAD_COMMANDS.indexOf(words[0]) === -1)
    return null;
  return { "command": words[0], "pad": words[1] };
}

function isDedicatedShortcutValue(value) {
  if (!isPlainObject(value))
    return false;
  const keys = Object.keys(value);
  return keys.length === 1 && keys[0] === "action" && typeof value.action === "string";
}

function bindingsForPadAction(keybinds, padName, command) {
  const result = [];
  if (!isPlainObject(keybinds) || typeof padName !== "string" || !padName)
    return result;
  for (const chord of Object.keys(keybinds)) {
    const value = keybinds[chord];
    const action = actionOfValue(value);
    const target = targetForAction(action);
    if (!target || target.pad !== padName)
      continue;
    if (command && target.command !== command)
      continue;
    result.push({
      "chord": chord,
      "action": action,
      "command": target.command,
      "managed": isDedicatedShortcutValue(value)
    });
  }
  return result;
}

function parseChord(value) {
  if (typeof value !== "string")
    return null;
  const trimmed = value.trim();
  if (!trimmed || trimmed.indexOf(",") !== -1)
    return null;
  const parts = trimmed.split("+").map(part => part.trim());
  if (parts.some(part => !part))
    return null;
  const mods = {};
  let key = "";
  for (const part of parts) {
    const lower = part.toLowerCase();
    if (MODIFIER_CANON[lower]) {
      mods[MODIFIER_CANON[lower]] = true;
      continue;
    }
    if (key)
      return null;
    if (KEY_CANON[lower])
      key = KEY_CANON[lower];
    else if (/^[a-z]$/i.test(part))
      key = part.toUpperCase();
    else if (/^[0-9]$/.test(part))
      key = part;
    else if (/^f(?:[1-9]|1[0-9]|2[0-4])$/i.test(part))
      key = part.toUpperCase();
    else if (/^[a-z0-9_]+$/i.test(part))
      key = part;
    else
      return null;
  }
  if (!key)
    return null;
  return {
    "modifiers": MODIFIER_ORDER.filter(mod => mods[mod]),
    "key": key
  };
}

function normalizeChord(value) {
  const parsed = parseChord(value);
  if (!parsed)
    return "";
  return parsed.modifiers.concat([parsed.key]).join("+");
}

function canonicalChord(value) {
  const parsed = parseChord(value);
  if (!parsed)
    return "";
  return parsed.modifiers.concat([parsed.key.toLowerCase()]).join("+");
}

function chordUsesPrimaryModifier(chord) {
  const parsed = parseChord(chord);
  if (!parsed)
    return false;
  return parsed.modifiers.indexOf("Mod") !== -1 || parsed.modifiers.indexOf("Ctrl") !== -1 ||
         parsed.modifiers.indexOf("Alt") !== -1;
}

function findChordConflict(keybinds, chord) {
  if (!isPlainObject(keybinds))
    return null;
  const wanted = canonicalChord(chord);
  if (!wanted)
    return null;
  for (const key of Object.keys(keybinds)) {
    if (key.indexOf(",") !== -1)
      continue;
    if (canonicalChord(key) === wanted) {
      return {
        "chord": key,
        "action": actionOfValue(keybinds[key])
      };
    }
  }
  return null;
}

function setPadShortcut(keybinds, padName, kind, chord) {
  const source = isPlainObject(keybinds) ? keybinds : {};
  const command = SHORTCUT_COMMANDS[kind];
  if (!command)
    return { "ok": false, "error": "invalid-kind", "keybinds": source };
  const normalized = normalizeChord(chord);
  if (!normalized)
    return { "ok": false, "error": "invalid-chord", "keybinds": source };
  const next = Object.assign({}, source);
  const previous = [];
  for (const key of Object.keys(next)) {
    const value = next[key];
    if (!isDedicatedShortcutValue(value))
      continue;
    const target = targetForAction(value.action);
    if (target && target.pad === padName && target.command === command) {
      previous.push(key);
      delete next[key];
    }
  }
  const conflict = findChordConflict(next, normalized);
  if (conflict)
    return { "ok": false, "error": "conflict", "conflict": conflict, "keybinds": source };
  next[normalized] = { "action": formatPadAction(command, padName) };
  return { "ok": true, "keybinds": next, "chord": normalized, "previous": previous };
}

function clearPadShortcut(keybinds, padName, kind) {
  const source = isPlainObject(keybinds) ? keybinds : {};
  const command = SHORTCUT_COMMANDS[kind];
  if (!command)
    return { "keybinds": source, "removed": 0, "remainingExternal": 0 };
  const next = Object.assign({}, source);
  let removed = 0;
  for (const key of Object.keys(next)) {
    const value = next[key];
    if (!isDedicatedShortcutValue(value))
      continue;
    const target = targetForAction(value.action);
    if (target && target.pad === padName && target.command === command) {
      delete next[key];
      removed++;
    }
  }
  let remainingExternal = 0;
  for (const chord of Object.keys(next)) {
    const value = next[chord];
    if (isDedicatedShortcutValue(value))
      continue;
    const target = targetForAction(actionOfValue(value));
    if (target && target.pad === padName && target.command === command)
      remainingExternal++;
  }
  return { "keybinds": removed > 0 ? next : source, "removed": removed, "remainingExternal": remainingExternal };
}

function commandForKind(kind) {
  return SHORTCUT_COMMANDS[kind] || "";
}

function managedForCommand(diagnostics, kind) {
  const command = SHORTCUT_COMMANDS[kind];
  if (!command || !isPlainObject(diagnostics) || !Array.isArray(diagnostics.managedBindings))
    return [];
  return diagnostics.managedBindings.filter(binding => binding.command === command);
}

// --- Studio ownership helpers ---------------------------------------------

function isReservedScratchpadName(name) {
  return typeof name === "string" && (name === "hydra-default" || name.startsWith("hydra-edge-"));
}

function padNameConflict(ownedPaths, name) {
  if (typeof name !== "string" || !name)
    return "";
  if (isReservedScratchpadName(name))
    return "scratchpad." + name;
  const paths = isPlainObject(ownedPaths) ? ownedPaths : {};
  return Object.prototype.hasOwnProperty.call(paths, name) ? "scratchpad." + name : "";
}

function padsConflict(ownedPaths, pads) {
  if (!Array.isArray(pads))
    return "";
  for (let i = 0; i < pads.length; i++) {
    const pad = pads[i];
    if (!isPlainObject(pad))
      continue;
    const conflict = padNameConflict(ownedPaths, String(pad.name ?? ""));
    if (conflict)
      return conflict;
  }
  return "";
}

function ownedChordConflict(ownedPaths, chord) {
  if (!isPlainObject(ownedPaths) || typeof chord !== "string" || !chord)
    return "";
  const wanted = canonicalChord(chord);
  for (const owned of Object.keys(ownedPaths)) {
    if (owned === chord || (wanted !== "" && canonicalChord(owned) === wanted))
      return "keybinds." + owned;
  }
  return "";
}

function keybindsConflict(ownedPaths, keybinds) {
  if (!isPlainObject(keybinds))
    return "";
  for (const chord of Object.keys(keybinds)) {
    const conflict = ownedChordConflict(ownedPaths, chord);
    if (conflict)
      return conflict;
  }
  return "";
}

function dedicatedBindingsForPad(keybinds, padName, command) {
  const result = [];
  if (!isPlainObject(keybinds) || typeof padName !== "string" || !padName)
    return result;
  for (const chord of Object.keys(keybinds)) {
    const value = keybinds[chord];
    if (!isDedicatedShortcutValue(value))
      continue;
    const target = targetForAction(value.action);
    if (!target || target.pad !== padName)
      continue;
    if (command && target.command !== command)
      continue;
    result.push({ "chord": chord, "action": value.action, "command": target.command });
  }
  return result;
}

// --- Rename / delete integrity -------------------------------------------

function padHasRuleReference(rules, padName) {
  if (!Array.isArray(rules) || typeof padName !== "string" || !padName)
    return false;
  return rules.some(rule => isPlainObject(rule) && rule.default_scratchpad === padName);
}

function padHasAnyBindingReference(keybinds, padName) {
  if (!isPlainObject(keybinds) || typeof padName !== "string" || !padName)
    return false;
  return Object.keys(keybinds).some(chord => {
    const target = targetForAction(actionOfValue(keybinds[chord]));
    return !!target && target.pad === padName;
  });
}

function ruleDescription(rule) {
  if (!isPlainObject(rule))
    return "";
  const pattern = isPlainObject(rule.match) && typeof rule.match.app_id === "string" ? rule.match.app_id : "";
  return pattern;
}

function renamePad(draft, index, rawName) {
  const pads = getPads(draft);
  const pad = pads[index];
  if (!isPlainObject(pad))
    return { "ok": false, "error": "missing" };
  const check = validatePadName(rawName, pads, index);
  if (!check.ok)
    return check;
  const oldName = String(pad.name ?? "");
  const newName = check.name;
  if (oldName === newName)
    return {
      "ok": true,
      "changed": false,
      "oldName": oldName,
      "name": newName,
      "pads": pads,
      "rules": getRules(draft),
      "keybinds": getKeybinds(draft),
      "changedRules": false,
      "changedKeybinds": false,
      "updatedRules": 0,
      "updatedKeybinds": 0,
      "ambiguousRules": [],
      "ambiguousKeybinds": []
    };
  const sameNameCount = pads.filter(item => isPlainObject(item) && String(item.name ?? "") === oldName).length;
  const ambiguousName = !oldName || sameNameCount !== 1;
  const nextPads = pads.slice();
  nextPads[index] = Object.assign({}, pad, { "name": newName });

  const rules = getRules(draft);
  let nextRules = rules;
  let changedRules = false;
  let updatedRules = 0;
  const ambiguousRules = [];
  for (let i = 0; i < rules.length; i++) {
    const rule = rules[i];
    if (!isPlainObject(rule) || rule.default_scratchpad !== oldName)
      continue;
    if (ambiguousName) {
      ambiguousRules.push({ "index": i, "pattern": ruleDescription(rule), "default_scratchpad": oldName });
      continue;
    }
    if (dedicatedAppId(rule, oldName) !== "") {
      if (!changedRules) {
        nextRules = rules.slice();
        changedRules = true;
      }
      nextRules[i] = Object.assign({}, rule, { "default_scratchpad": newName });
      updatedRules++;
    } else {
      ambiguousRules.push({ "index": i, "pattern": ruleDescription(rule), "default_scratchpad": oldName });
    }
  }

  const sourceKeybinds = getKeybinds(draft);
  let nextKeybinds = sourceKeybinds;
  let changedKeybinds = false;
  let updatedKeybinds = 0;
  const ambiguousKeybinds = [];
  if (Object.keys(sourceKeybinds).length > 0) {
    const copy = Object.assign({}, sourceKeybinds);
    for (const chord of Object.keys(copy)) {
      const value = copy[chord];
      const action = actionOfValue(value);
      const target = targetForAction(action);
      if (!target || target.pad !== oldName)
        continue;
      if (ambiguousName) {
        ambiguousKeybinds.push({ "chord": chord, "action": action });
        continue;
      }
      if (isDedicatedShortcutValue(value)) {
        if (!changedKeybinds) {
          nextKeybinds = copy;
          changedKeybinds = true;
        }
        nextKeybinds[chord] = { "action": formatPadAction(target.command, newName) };
        updatedKeybinds++;
      } else {
        ambiguousKeybinds.push({ "chord": chord, "action": action });
      }
    }
  }

  return {
    "ok": true,
    "changed": true,
    "oldName": oldName,
    "name": newName,
    "pads": nextPads,
    "rules": changedRules ? nextRules : rules,
    "keybinds": changedKeybinds ? nextKeybinds : sourceKeybinds,
    "changedRules": changedRules,
    "changedKeybinds": changedKeybinds,
    "updatedRules": updatedRules,
    "updatedKeybinds": updatedKeybinds,
    "ambiguousRules": ambiguousRules,
    "ambiguousKeybinds": ambiguousKeybinds
  };
}

function deletePad(draft, index) {
  const pads = getPads(draft);
  const pad = pads[index];
  if (!isPlainObject(pad))
    return { "ok": false, "error": "missing" };
  const oldName = String(pad.name ?? "");
  const nextPads = pads.slice();
  nextPads.splice(index, 1);
  const duplicateName = !oldName ||
                        pads.filter(item => isPlainObject(item) && String(item.name ?? "") === oldName).length > 1;

  const rules = getRules(draft);
  let nextRules = rules;
  let changedRules = false;
  let removedRules = 0;
  const ambiguousRules = [];
  if (!duplicateName) {
    for (let i = 0; i < rules.length; i++) {
      const rule = rules[i];
      if (!isPlainObject(rule) || rule.default_scratchpad !== oldName)
        continue;
      if (dedicatedAppId(rule, oldName) !== "") {
        if (!changedRules) {
          nextRules = rules.slice();
          changedRules = true;
        }
        // Mark for filtering by rebuilding once at the end.
        continue;
      }
      ambiguousRules.push({ "index": i, "pattern": ruleDescription(rule), "default_scratchpad": oldName });
    }
    if (changedRules) {
      const filtered = [];
      for (let i = 0; i < rules.length; i++) {
        const rule = rules[i];
        if (isPlainObject(rule) && rule.default_scratchpad === oldName && dedicatedAppId(rule, oldName) !== "") {
          removedRules++;
          continue;
        }
        filtered.push(rule);
      }
      nextRules = filtered;
    }
  } else {
    for (let i = 0; i < rules.length; i++) {
      const rule = rules[i];
      if (isPlainObject(rule) && rule.default_scratchpad === oldName)
        ambiguousRules.push({ "index": i, "pattern": ruleDescription(rule), "default_scratchpad": oldName });
    }
  }

  const sourceKeybinds = getKeybinds(draft);
  let nextKeybinds = sourceKeybinds;
  let changedKeybinds = false;
  let removedKeybinds = 0;
  const ambiguousKeybinds = [];
  const copy = Object.assign({}, sourceKeybinds);
  for (const chord of Object.keys(copy)) {
    const value = copy[chord];
    const action = actionOfValue(value);
    const target = targetForAction(action);
    if (!target || target.pad !== oldName)
      continue;
    if (!duplicateName && isDedicatedShortcutValue(value)) {
      delete copy[chord];
      changedKeybinds = true;
      removedKeybinds++;
    } else {
      ambiguousKeybinds.push({ "chord": chord, "action": action });
    }
  }
  if (changedKeybinds)
    nextKeybinds = copy;

  return {
    "ok": true,
    "oldName": oldName,
    "duplicateName": duplicateName,
    "pads": nextPads,
    "rules": changedRules ? nextRules : rules,
    "keybinds": changedKeybinds ? nextKeybinds : sourceKeybinds,
    "changedRules": changedRules,
    "changedKeybinds": changedKeybinds,
    "removedRules": removedRules,
    "removedKeybinds": removedKeybinds,
    "ambiguousRules": ambiguousRules,
    "ambiguousKeybinds": ambiguousKeybinds
  };
}

// --- Diagnostics ----------------------------------------------------------

function analyzePads(draft) {
  const pads = getPads(draft);
  const rules = getRules(draft);
  const keybinds = getKeybinds(draft);
  const nameCounts = {};
  for (const pad of pads) {
    if (isPlainObject(pad)) {
      const name = String(pad.name ?? "");
      nameCounts[name] = (nameCounts[name] || 0) + 1;
    }
  }
  return pads.map((pad, index) => {
    const name = isPlainObject(pad) ? String(pad.name ?? "") : "";
    const duplicateName = !!name && (nameCounts[name] || 0) > 1;
    const apps = appList(rules, name);
    const duplicateApps = apps.filter(app => app.count > 1).map(app => app.appId);
    const externalRules = externalRulesForPad(rules, name);
    const conflictingApps = [];
    for (const app of apps) {
      const otherPads = [];
      for (const rule of rules) {
        if (!isPlainObject(rule) || typeof rule.default_scratchpad !== "string" || !rule.default_scratchpad)
          continue;
        if (rule.default_scratchpad === name)
          continue;
        const dedicated = dedicatedAppId(rule, rule.default_scratchpad);
        const matches = dedicated === app.appId ||
                        (isPlainObject(rule.match) && rule.match.app_id === anchoredAppId(app.appId));
        if (matches && otherPads.indexOf(rule.default_scratchpad) === -1)
          otherPads.push(rule.default_scratchpad);
      }
      if (otherPads.length > 0)
        conflictingApps.push({ "appId": app.appId, "otherPads": otherPads });
    }
    const bindings = bindingsForPadAction(keybinds, name);
    const managedBindings = bindings.filter(binding => binding.managed);
    const externalKeybinds = bindings.filter(binding => !binding.managed).map(binding => ({
      "chord": binding.chord,
      "action": binding.action,
      "command": binding.command
    }));
    return {
      "index": index,
      "name": name,
      "duplicateName": duplicateName,
      "apps": apps,
      "appIds": apps.map(app => app.appId),
      "duplicateApps": duplicateApps,
      "externalRules": externalRules,
      "externalKeybinds": externalKeybinds,
      "managedBindings": managedBindings,
      "conflictingApps": conflictingApps,
      "hasWarnings": duplicateName || externalRules.length > 0 || duplicateApps.length > 0 ||
                     conflictingApps.length > 0 || externalKeybinds.length > 0
    };
  });
}

// --- Launch/startup command helpers --------------------------------------

function isSafeDesktopId(value) {
  return typeof value === "string" && value.length > 0 && value.length <= 255 && !value.startsWith("-") &&
         DESKTOP_ID_RE.test(value);
}

function spawnCommandForDesktop(desktopId) {
  if (!isSafeDesktopId(desktopId))
    return "";
  return "gtk-launch " + desktopId;
}

function desktopIdFromSpawn(command) {
  if (typeof command !== "string" || !command)
    return "";
  const words = parseActionWords(command);
  if (!words || words.length !== 2 || words[0] !== "gtk-launch")
    return "";
  return isSafeDesktopId(words[1]) ? words[1] : "";
}

function prettifyAppId(appId) {
  const raw = String(appId ?? "").replace(/\.desktop$/i, "");
  const parts = raw.split(/[.\-_]/).filter(Boolean);
  const last = parts.length > 0 ? parts[parts.length - 1] : raw;
  if (!last)
    return "";
  return last.charAt(0).toUpperCase() + last.slice(1);
}

// --- Scope preview and actionable validation ------------------------------

function padValidation(pad, diagnostics) {
  const issues = [];
  const value = isPlainObject(pad) ? pad : {};
  const name = String(value.name ?? "").trim();
  if (!name) {
    issues.push({ "code": "empty-name", "tone": "error" });
  } else {
    const check = validatePadName(name, [value], 0);
    if (!check.ok) {
      if (check.error === "reserved" || isReservedScratchpadName(name))
        issues.push({ "code": "reserved-name", "tone": "error", "name": name });
      else if (check.error === "control")
        issues.push({ "code": "control-name", "tone": "error", "name": name });
    } else if (isReservedScratchpadName(name)) {
      issues.push({ "code": "reserved-name", "tone": "error", "name": name });
    }
  }
  const diag = isPlainObject(diagnostics) ? diagnostics : {};
  if (diag.duplicateName)
    issues.push({ "code": "duplicate-name", "tone": "error" });
  const duplicateApps = Array.isArray(diag.duplicateApps) ? diag.duplicateApps : [];
  if (duplicateApps.length > 0)
    issues.push({ "code": "duplicate-apps", "tone": "error", "apps": duplicateApps.slice() });
  const conflicting = Array.isArray(diag.conflictingApps) ? diag.conflictingApps : [];
  if (conflicting.length > 0) {
    const merged = [];
    for (const entry of conflicting) {
      if (!isPlainObject(entry))
        continue;
      merged.push({
        "appId": String(entry.appId ?? ""),
        "otherPads": Array.isArray(entry.otherPads) ? entry.otherPads.map(String) : []
      });
    }
    if (merged.length > 0)
      issues.push({ "code": "conflicting-apps", "tone": "error", "conflicts": merged });
  }
  const externalRules = Array.isArray(diag.externalRules) ? diag.externalRules : [];
  if (externalRules.length > 0)
    issues.push({ "code": "external-rules", "tone": "warning", "count": externalRules.length });
  const externalKeybinds = Array.isArray(diag.externalKeybinds) ? diag.externalKeybinds : [];
  if (externalKeybinds.length > 0) {
    const chords = [];
    for (const binding of externalKeybinds) {
      if (isPlainObject(binding) && typeof binding.chord === "string" && binding.chord)
        chords.push(binding.chord);
    }
    if (chords.length > 0)
      issues.push({ "code": "external-keybinds", "tone": "warning", "chords": chords });
  }
  return issues;
}

function padLayoutSummary(pad) {
  const value = isPlainObject(pad) ? pad : {};
  const layout = isPlainObject(value.layout) ? value.layout : {};
  const keys = Object.keys(layout).filter(key => layout[key] !== undefined);
  const mode = typeof layout.mode === "string" ? layout.mode : "";
  if (keys.length === 0)
    return { "inherited": true, "mode": "", "custom": false };
  if (mode && ["scrolling", "dwindle", "master", "stacking"].indexOf(mode) !== -1)
    return { "inherited": false, "mode": mode, "custom": keys.length > 1 };
  return { "inherited": true, "mode": "", "custom": true };
}
