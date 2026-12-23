.pragma library

// Shared validation and normalization for native Umbriel General controls.
// Nothing here executes or expands user-entered commands.

// Mirrors umbriel_autostart.py so staged autostart edits fail before apply.
const AUTOSTART_MAX_COMMANDS = 512;
const AUTOSTART_MAX_COMMAND_LENGTH = 4096;

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isList(value) {
  if (Array.isArray(value)) return true;
  return value !== null && typeof value === "object" &&
    typeof value.length === "number" && typeof value.slice === "function";
}

function toArray(value) {
  if (Array.isArray(value)) return value.slice();
  if (!isList(value)) return [];
  const out = [];
  for (let i = 0; i < value.length; ++i)
    out.push(value[i]);
  return out;
}

function trimmed(value) {
  return String(value === undefined || value === null ? "" : value).trim();
}

// Reject line breaks and non-tab control characters; tabs remain valid in values.
function hasControl(value) {
  return /[\u0000-\u0008\u000a-\u001f\u007f]/.test(String(value === undefined || value === null ? "" : value));
}

function validateCommand(raw, allowEmpty) {
  const text = String(raw === undefined || raw === null ? "" : raw);
  if (hasControl(text))
    return { ok: false, value: text, reason: "control" };
  const value = text.trim();
  if (value === "")
    return allowEmpty ? { ok: true, value: "", reason: "" } : { ok: false, value: "", reason: "empty" };
  return { ok: true, value: value, reason: "" };
}

function validateAutostartCommand(raw) {
  const result = validateCommand(raw, false);
  if (!result.ok || result.value.length <= AUTOSTART_MAX_COMMAND_LENGTH)
    return result;
  let count = 0;
  for (const character of result.value) {
    if (++count > AUTOSTART_MAX_COMMAND_LENGTH)
      return { ok: false, value: result.value, reason: "too-long" };
  }
  return result;
}

function canAddAutostartCommand(count) {
  return count < AUTOSTART_MAX_COMMANDS;
}

function validateEntry(format, raw) {
  const text = String(raw === undefined || raw === null ? "" : raw);
  if (hasControl(text))
    return { ok: false, value: text, reason: "control" };
  const value = text.trim();
  if (value === "")
    return { ok: false, value: "", reason: "empty" };
  if (format === "path" && value.charAt(0) !== "/")
    return { ok: false, value: value, reason: "path" };
  if (format === "pci" &&
      !/^(?:[0-9A-Fa-f]{4}:)?[0-9A-Fa-f]{2}:[0-9A-Fa-f]{2}\.[0-7]$/.test(value))
    return { ok: false, value: value, reason: "pci" };
  return { ok: true, value: value, reason: "" };
}

function normalizeForCompare(format, value) {
  const text = trimmed(value);
  return format === "pci" ? text.toLowerCase() : text;
}

function isDuplicate(format, values, candidate) {
  const list = toArray(values);
  const target = normalizeForCompare(format, candidate);
  for (let i = 0; i < list.length; ++i) {
    if (normalizeForCompare(format, list[i]) === target)
      return true;
  }
  return false;
}

function validateEnvironmentName(raw) {
  const text = trimmed(raw);
  if (text === "")
    return { ok: false, value: text, reason: "env-empty" };
  if (!/^[A-Za-z_][A-Za-z0-9_.]*$/.test(text))
    return { ok: false, value: text, reason: "env-name" };
  return { ok: true, value: text, reason: "" };
}

function environmentEntries(table) {
  if (!isPlainObject(table)) return [];
  const keys = Object.keys(table).sort();
  const out = [];
  for (let i = 0; i < keys.length; ++i) {
    const key = keys[i];
    const value = table[key];
    if (value === undefined || value === null) continue;
    out.push({ key: String(key), value: typeof value === "string" ? value : String(value) });
  }
  return out;
}

function environmentSignature(entries) {
  return JSON.stringify(entries);
}

function environmentKeys(entries) {
  const list = toArray(entries);
  const keys = [];
  for (let i = 0; i < list.length; ++i)
    keys.push(list[i] && list[i].key !== undefined ? String(list[i].key) : "");
  return keys.join("\u001f");
}
