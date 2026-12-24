.pragma library

// Pure helpers shared by the native Umbriel include and autostart editors.
// Path protection mirrors Scripts/python/umbriel_includes.py lexical
// resolution so staged paths are rejected before apply; the Python backend
// remains authoritative, including symlink resolution.

function _text(value) {
  return String(value === undefined || value === null ? "" : value);
}

function shorten(value, maxLength) {
  const text = _text(value);
  const limit = Number(maxLength);
  if (!(limit > 0) || text.length <= limit)
    return text;
  return text.slice(0, Math.max(1, Math.floor(limit) - 1)) + "…";
}

function orderChanged(before, after) {
  const first = Array.isArray(before) ? before : [];
  const second = Array.isArray(after) ? after : [];
  const beforeCommon = [];
  const afterCommon = [];
  for (let i = 0; i < first.length; ++i) {
    if (second.indexOf(first[i]) !== -1 && beforeCommon.indexOf(first[i]) === -1)
      beforeCommon.push(first[i]);
  }
  for (let i = 0; i < second.length; ++i) {
    if (first.indexOf(second[i]) !== -1 && afterCommon.indexOf(second[i]) === -1)
      afterCommon.push(second[i]);
  }
  if (beforeCommon.length !== afterCommon.length)
    return false;
  for (let i = 0; i < beforeCommon.length; ++i) {
    if (beforeCommon[i] !== afterCommon[i])
      return true;
  }
  return false;
}

function formatOrder(values, maxItems, maxLength) {
  const list = Array.isArray(values) ? values : [];
  if (list.length === 0)
    return "";
  const limit = Number(maxItems) > 0 ? Math.floor(Number(maxItems)) : 6;
  const length = Number(maxLength) > 0 ? Math.floor(Number(maxLength)) : 48;
  let shown = list;
  if (list.length > limit) {
    const head = Math.ceil(limit / 2);
    const tail = Math.max(1, limit - head);
    shown = list.slice(0, head).concat([null]).concat(list.slice(list.length - tail));
  }
  return shown.map(item => item === null ? "…" : shorten(item, length)).join(" → ");
}

function _envValue(name, envLookup) {
  if (typeof envLookup !== "function")
    return undefined;
  let value;
  try {
    value = envLookup(_text(name));
  } catch (error) {
    return undefined;
  }
  if (typeof value !== "string")
    return undefined;
  return value;
}

function expandVariables(value, envLookup) {
  const text = _text(value);
  let result = "";
  let index = 0;
  while (index < text.length) {
    const char = text.charAt(index);
    if (char !== "$") {
      result += char;
      index += 1;
      continue;
    }
    if (text.charAt(index + 1) === "{") {
      const end = text.indexOf("}", index + 2);
      if (end < 0) {
        result += text.slice(index);
        break;
      }
      const name = text.slice(index + 2, end);
      const replacement = name === "" ? undefined : _envValue(name, envLookup);
      result += replacement === undefined ? text.slice(index, end + 1) : replacement;
      index = end + 1;
      continue;
    }
    let end = index + 1;
    while (end < text.length && /[A-Za-z0-9_-]/.test(text.charAt(end)))
      end += 1;
    if (end === index + 1) {
      result += "$";
      index += 1;
      continue;
    }
    const name = text.slice(index + 1, end);
    const replacement = _envValue(name, envLookup);
    result += replacement === undefined ? text.slice(index, end) : replacement;
    index = end;
  }
  return result;
}

function expandUser(value, envLookup) {
  const text = _text(value);
  if (text !== "~" && !text.startsWith("~/"))
    return text;
  const home = _envValue("HOME", envLookup);
  if (home === undefined || home === "")
    return text;
  return home + text.slice(1);
}

function normalizePath(value) {
  const text = _text(value);
  if (text === "" || text.charAt(0) !== "/")
    return "";
  const parts = text.split("/");
  const stack = [];
  for (let i = 0; i < parts.length; ++i) {
    const part = parts[i];
    if (part === "" || part === ".")
      continue;
    if (part === "..") {
      if (stack.length > 0)
        stack.pop();
      continue;
    }
    stack.push(part);
  }
  return "/" + stack.join("/");
}

function resolvePath(raw, directory, envLookup) {
  const expanded = expandVariables(expandUser(raw, envLookup), envLookup);
  if (expanded === "")
    return "";
  if (expanded.charAt(0) === "/")
    return normalizePath(expanded);
  const base = normalizePath(directory);
  if (base === "")
    return "";
  return normalizePath(base + "/" + expanded);
}

function looksManaged(raw, directory, envLookup) {
  const base = normalizePath(directory);
  if (base === "")
    return false;
  const root = base === "/" ? "/hydra" : base + "/hydra";
  const target = resolvePath(raw, base, envLookup);
  if (target === "")
    return false;
  return target === root || target.startsWith(root + "/");
}
