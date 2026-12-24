.pragma library

// Schema, validation, runtime capability and naming helpers for the advanced
// per-output Studio editor. Output names stay quoted in TOML, so paths here
// keep the schema placeholder for translations and use the real connector name
// only when reading or writing the draft.

var BASIC_KEYS = ["enabled", "mode", "position", "scale", "transform"];

var ADVANCED_KEYS = [
  "bit_depth",
  "color_profile",
  "direct_scanout",
  "focus_at_startup",
  "cyclic_workspaces",
  "tearing",
  "hdr",
  "sdr_gamut",
  "sdr_transfer",
  "sdr_white",
  "vrr",
  "screen_effect",
  "screen_cast_effect",
  "layout.mode",
  "layout.scrolling.default_extent_fraction",
  "workspaces",
  "min_workspaces",
  "workspace_axis"
];

var EXCLUDED_TYPES = ["table", "map", "array_of_tables", "float_or_table", "string_or_table"];

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isList(value) {
  if (Array.isArray(value))
    return true;
  return value !== null && typeof value === "object" &&
    typeof value.length === "number" && typeof value.slice === "function";
}

function toArray(value) {
  if (Array.isArray(value))
    return value.slice();
  if (!isList(value))
    return [];
  const result = [];
  for (let index = 0; index < value.length; ++index)
    result.push(value[index]);
  return result;
}

function dynamicWorkspaces(value) {
  return value === undefined || value === "dynamic";
}

function splitKey(key) {
  return String(key === undefined || key === null ? "" : key)
    .split(".")
    .filter(segment => segment.length > 0);
}

function valueAt(object, key) {
  let cursor = object;
  for (const segment of splitKey(key)) {
    if (!isPlainObject(cursor) && !isList(cursor))
      return undefined;
    if (!(segment in cursor))
      return undefined;
    cursor = cursor[segment];
  }
  return cursor;
}

function ownValue(object, key) {
  let cursor = object;
  for (const segment of splitKey(key)) {
    if (!isPlainObject(cursor) && !isList(cursor))
      return { present: false, value: undefined };
    if (!Object.prototype.hasOwnProperty.call(cursor, segment))
      return { present: false, value: undefined };
    cursor = cursor[segment];
  }
  return { present: true, value: cursor };
}

function outputPath(outputName, relativeKey) {
  const base = "output." + String(outputName === undefined || outputName === null ? "" : outputName);
  return relativeKey ? base + "." + relativeKey : base;
}

function outputTable(draft, outputName) {
  if (!isPlainObject(draft) || typeof outputName !== "string" || outputName === "")
    return {};
  const outputs = draft.output;
  if (!isPlainObject(outputs))
    return {};
  const table = outputs[outputName];
  return isPlainObject(table) ? table : {};
}

function descriptors(options, outputName, keys) {
  const requested = isList(keys) ? toArray(keys) : [];
  const wanted = requested.length > 0 ? requested : ADVANCED_KEYS;
  const prefix = "output.<name>.";
  const byKey = {};
  for (const option of options || []) {
    if (!option || typeof option.path !== "string" || option.path.indexOf(prefix) !== 0)
      continue;
    if (EXCLUDED_TYPES.indexOf(option.type) >= 0)
      continue;
    const relativeKey = option.path.slice(prefix.length);
    if (!relativeKey || relativeKey.indexOf("<name>") >= 0)
      continue;
    const descriptor = {
      path: option.path,
      key: relativeKey,
      outputName: String(outputName === undefined || outputName === null ? "" : outputName),
      type: option.type,
      format: option.format || "",
      values: Array.isArray(option.values) ? option.values.slice() : null,
      advanced: true
    };
    if (option.min !== undefined)
      descriptor.min = option.min;
    if (option.max !== undefined)
      descriptor.max = option.max;
    if (option.default !== undefined)
      descriptor.default = option.default;
    byKey[relativeKey] = descriptor;
  }
  const result = [];
  for (const key of wanted) {
    if (byKey[key])
      result.push(byKey[key]);
  }
  return result;
}

function outputNames(draftOutput, runtimeOutputs, screens) {
  const rows = [];
  const seen = {};
  function add(name, source) {
    const text = String(name === undefined || name === null ? "" : name);
    if (text === "" || seen[text])
      return;
    seen[text] = true;
    rows.push({ name: text, source: source });
  }
  for (const output of runtimeOutputs || []) {
    if (output && typeof output === "object")
      add(output.outputId || output.name, "connected");
  }
  if (isPlainObject(draftOutput)) {
    const names = Object.keys(draftOutput).sort();
    for (const name of names) {
      if (isPlainObject(draftOutput[name]))
        add(name, "configured");
    }
  }
  for (const screen of screens || []) {
    if (screen && typeof screen === "object")
      add(screen.name, "screen");
  }
  return rows;
}

function parseColorOutputs(text) {
  const result = {};
  let data = null;
  try {
    data = JSON.parse(String(text === undefined || text === null ? "" : text));
  } catch (error) {
    return result;
  }
  const outputs = data && Array.isArray(data.outputs) ? data.outputs : [];
  for (const entry of outputs) {
    if (!entry || typeof entry.name !== "string" || entry.name === "")
      continue;
    result[entry.name] = {
      hdrActive: typeof entry.hdr_active === "boolean" ? entry.hdr_active : undefined,
      hdrRequested: typeof entry.hdr_requested === "boolean" ? entry.hdr_requested : undefined,
      fallbackReason: typeof entry.fallback_reason === "string" ? entry.fallback_reason : "",
      bitDepthActive: typeof entry.bit_depth_active === "boolean" ? entry.bit_depth_active : undefined,
      bitDepthFallbackReason: typeof entry.bit_depth_fallback_reason === "string" ? entry.bit_depth_fallback_reason : "",
      colorProfile: typeof entry.color_profile === "string" ? entry.color_profile : "",
      colorProfileResolved: typeof entry.color_profile_resolved === "string" ? entry.color_profile_resolved : "",
      renderFormat: typeof entry.render_format === "string" ? entry.render_format : "",
      transferFunction: typeof entry.transfer_function === "string" ? entry.transfer_function : "",
      primaries: typeof entry.primaries === "string" ? entry.primaries : ""
    };
  }
  return result;
}

function rangeIssue(descriptor, value) {
  const min = descriptor.min !== undefined ? Number(descriptor.min) : undefined;
  const max = descriptor.max !== undefined ? Number(descriptor.max) : undefined;
  if ((min !== undefined && value < min) || (max !== undefined && value > max)) {
    if (max === undefined)
      return { severity: "error", code: "minimum", params: { min: String(min) } };
    if (min === undefined)
      return { severity: "error", code: "maximum", params: { max: String(max) } };
    return { severity: "error", code: "range", params: { min: String(min), max: String(max) } };
  }
  return null;
}

function fieldIssue(descriptor, value) {
  if (!descriptor || value === undefined || value === null)
    return null;
  const key = String(descriptor.key || "");
  const type = descriptor.type;

  if (key === "bit_depth") {
    if (typeof value !== "number" || !isFinite(value) || Math.floor(value) !== value ||
        (value !== 8 && value !== 10))
      return { severity: "error", code: "bit-depth", params: {} };
    return null;
  }

  if (key === "color_profile") {
    if (typeof value !== "string")
      return { severity: "error", code: "color-profile", params: {} };
    if (value === "none" || value === "edid")
      return null;
    if (value.trim() === "")
      return { severity: "error", code: "color-profile", params: {} };
    if (value.charAt(0) !== "/" || !/\.(icc|icm)$/i.test(value))
      return { severity: "warning", code: "color-profile-path", params: {} };
    return null;
  }

  if (key === "workspaces") {
    if (typeof value === "number") {
      if (!isFinite(value) || Math.floor(value) !== value || value < 1 || value > 64)
        return { severity: "error", code: "workspaces-count", params: { min: "1", max: "64" } };
      return null;
    }
    if (typeof value === "string") {
      if (value !== "dynamic" && value !== "global")
        return { severity: "error", code: "workspaces-value", params: {} };
      return null;
    }
    if (isList(value)) {
      const list = toArray(value);
      if (list.length < 1 || list.length > 64)
        return { severity: "error", code: "workspaces-length", params: { min: "1", max: "64" } };
      const seen = {};
      for (const item of list) {
        if (typeof item !== "string" || item.trim() === "")
          return { severity: "error", code: "workspaces-name", params: {} };
        if (Object.prototype.hasOwnProperty.call(seen, item))
          return { severity: "error", code: "workspaces-duplicate", params: { name: item } };
        seen[item] = true;
      }
      return null;
    }
    return { severity: "error", code: "workspaces-value", params: {} };
  }

  if (type === "bool") {
    if (typeof value !== "boolean")
      return { severity: "error", code: "boolean", params: {} };
    return null;
  }

  if (type === "int") {
    if (typeof value !== "number" || !isFinite(value) || Math.floor(value) !== value)
      return { severity: "error", code: "integer", params: {} };
    return rangeIssue(descriptor, value);
  }

  if (type === "float") {
    if (typeof value !== "number" || !isFinite(value))
      return { severity: "error", code: "number", params: {} };
    return rangeIssue(descriptor, value);
  }

  if (type === "enum") {
    const values = Array.isArray(descriptor.values) ? descriptor.values : [];
    if (values.length > 0 && values.indexOf(value) === -1)
      return { severity: "error", code: "choice", params: {} };
    return null;
  }

  if (type === "string") {
    if (typeof value !== "string")
      return { severity: "error", code: "text", params: {} };
    if (Array.isArray(descriptor.values) && descriptor.values.length > 0 &&
        descriptor.format !== "path" && descriptor.values.indexOf(value) === -1)
      return { severity: "error", code: "choice", params: {} };
    return null;
  }

  if (type === "int_array") {
    if (!isList(value))
      return { severity: "error", code: "list", params: {} };
    for (const item of toArray(value)) {
      if (typeof item !== "number" || !isFinite(item) || Math.floor(item) !== item)
        return { severity: "error", code: "integer", params: {} };
      const issue = rangeIssue(descriptor, item);
      if (issue)
        return issue;
    }
    return null;
  }

  return null;
}

function issueKey(issue) {
  const code = issue && issue.code ? String(issue.code) : "value";
  if (code === "minimum" || code === "maximum")
    return "panels.umbriel.output-guidance." + code;
  return "panels.umbriel.output-studio.validation." + code;
}

function supportNotes(outputName, outputConfig, runtime, color) {
  const notes = [];
  const table = isPlainObject(outputConfig) ? outputConfig : {};
  if (!runtime || runtime.connected !== true) {
    notes.push({
      tone: "info",
      key: "panels.umbriel.output-studio.support-disconnected",
      params: {}
    });
    return notes;
  }

  const colorInfo = isPlainObject(color) ? color : null;

  const hdr = table.hdr !== undefined ? table.hdr : "off";
  if (hdr !== "off" && colorInfo && colorInfo.hdrRequested === true) {
    const active = typeof colorInfo.hdrActive === "boolean"
      ? colorInfo.hdrActive : runtime.hdrActive;
    if (active === false) {
      notes.push({
        tone: "warning",
        key: "panels.umbriel.output-studio.support-hdr-inactive",
        params: {
          reason: colorInfo.fallbackReason || ""
        }
      });
    }
  }

  const vrr = table.vrr !== undefined ? table.vrr : "disabled";
  if (vrr !== "disabled" && runtime.adaptiveSync === false) {
    notes.push({
      tone: "warning",
      key: "panels.umbriel.output-studio.support-vrr-unavailable",
      params: {}
    });
  }

  if (table.bit_depth === 10 && colorInfo && colorInfo.bitDepthActive === false) {
    notes.push({
      tone: "warning",
      key: "panels.umbriel.output-studio.support-bit-depth-inactive",
      params: {
        reason: colorInfo.bitDepthFallbackReason ? colorInfo.bitDepthFallbackReason : ""
      }
    });
  }

  if (typeof table.color_profile === "string" && table.color_profile !== "none" &&
      table.color_profile !== "edid" && table.color_profile !== "" && colorInfo) {
    const resolved = typeof colorInfo.colorProfileResolved === "string" ? colorInfo.colorProfileResolved : "";
    if (resolved !== "" && resolved !== table.color_profile) {
      notes.push({
        tone: "warning",
        key: "panels.umbriel.output-studio.support-profile-resolved",
        params: { resolved: resolved }
      });
    }
  }

  return notes;
}
