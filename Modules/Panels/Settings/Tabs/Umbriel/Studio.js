.pragma library

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

// Map keys originate in the compositor config, not in a JS prototype.
function put(map, key, value) {
  if (key === "__proto__")
    Object.defineProperty(map, key, {value, writable: true, configurable: true, enumerable: true});
  else
    map[key] = value;
}

function clone(value) {
  if (Array.isArray(value)) {
    const result = [];
    for (let index = 0; index < value.length; ++index)
      result.push(clone(value[index]));
    return result;
  }
  if (isPlainObject(value)) {
    const result = {};
    for (const key of Object.keys(value))
      put(result, key, clone(value[key]));
    return result;
  }
  return value;
}

function canonical(value) {
  if (Array.isArray(value))
    return "[" + value.map(canonical).join(",") + "]";
  if (isPlainObject(value)) {
    const keys = Object.keys(value).sort();
    const parts = [];
    for (const key of keys)
      parts.push(JSON.stringify(key) + ":" + canonical(value[key]));
    return "{" + parts.join(",") + "}";
  }
  return JSON.stringify(value);
}

function removePath(container, segments, index) {
  if (!isPlainObject(container) && !Array.isArray(container))
    return;
  const segment = segments[index];
  if (!Object.prototype.hasOwnProperty.call(container, segment))
    return;
  if (index === segments.length - 1) {
    delete container[segment];
    return;
  }
  const child = container[segment];
  removePath(child, segments, index + 1);
  if (isPlainObject(child) && Object.keys(child).length === 0)
    delete container[segment];
}

// Returns a deep immutable copy with a dotted key changed or removed (undefined).
function updated(obj, key, value) {
  const segments = String(key === undefined || key === null ? "" : key).split(".").filter(segment => segment.length > 0);
  const result = clone(isPlainObject(obj) || Array.isArray(obj) ? obj : ({}));
  if (segments.length === 0) {
    if (value === undefined)
      return {};
    return clone(value);
  }
  if (value === undefined) {
    removePath(result, segments, 0);
    return result;
  }
  let target = result;
  if (!isPlainObject(target))
    return updated({}, key, value);
  for (let index = 0; index < segments.length - 1; ++index) {
    const segment = segments[index];
    if (!Object.prototype.hasOwnProperty.call(target, segment) || !isPlainObject(target[segment]))
      put(target, segment, {});
    target = target[segment];
  }
  put(target, segments[segments.length - 1], clone(value));
  return result;
}

function get(obj, key, fallback) {
  const segments = String(key === undefined || key === null ? "" : key).split(".").filter(segment => segment.length > 0);
  let current = obj;
  if (segments.length === 0)
    return current === undefined ? fallback : current;
  for (const segment of segments) {
    if (!isPlainObject(current) && !Array.isArray(current))
      return fallback;
    if (!Object.prototype.hasOwnProperty.call(current, segment))
      return fallback;
    current = current[segment];
  }
  return current === undefined ? fallback : current;
}

function has(obj, key) {
  const segments = String(key === undefined || key === null ? "" : key).split(".").filter(segment => segment.length > 0);
  let current = obj;
  if (segments.length === 0)
    return current !== undefined;
  for (const segment of segments) {
    if (!isPlainObject(current) && !Array.isArray(current))
      return false;
    if (!Object.prototype.hasOwnProperty.call(current, segment))
      return false;
    current = current[segment];
  }
  return true;
}

function appendItem(list, item) {
  const result = clone(Array.isArray(list) ? list : []);
  result.push(clone(item));
  return result;
}

function replaceItem(list, index, item) {
  const result = clone(Array.isArray(list) ? list : []);
  if (index >= 0 && index < result.length)
    result[index] = clone(item);
  return result;
}

function removeItem(list, index) {
  const result = clone(Array.isArray(list) ? list : []);
  if (index >= 0 && index < result.length)
    result.splice(index, 1);
  return result;
}

// Converts a human application/window name into an exact native regex.
function regexExact(value) {
  return "^" + String(value === undefined || value === null ? "" : value).replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "$";
}

function patternLabel(value) {
  if (Array.isArray(value))
    return value.map(patternLabel).join(", ");
  if (isPlainObject(value))
    return "";
  let text = String(value === undefined || value === null ? "" : value);
  if (text.length >= 2 && text.startsWith("^") && text.endsWith("$"))
    text = text.slice(1, -1);
  return text.replace(/\\([.^$|?*+()\[\]{}])/g, "$1");
}
