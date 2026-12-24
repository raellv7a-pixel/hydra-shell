.pragma library

// Pure helpers for persistent monitor layout profiles, named resolution
// presets and workspace illustrations in Display settings. No compositor or
// file access happens here, so the logic can run under Node tests.

var STORE_VERSION = 1;

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isListLike(value) {
  if (Array.isArray(value))
    return true;
  return value !== null && typeof value === "object" &&
    typeof value.length === "number" && typeof value.slice === "function";
}

function toArray(value) {
  if (Array.isArray(value))
    return value.slice();
  if (!isListLike(value))
    return [];
  var result = [];
  for (var i = 0; i < value.length; ++i)
    result.push(value[i]);
  return result;
}

function asString(value) {
  return value === undefined || value === null ? "" : String(value);
}

function clone(value) {
  return JSON.parse(JSON.stringify(value));
}

function trimName(value) {
  return asString(value).trim();
}

function slugify(value) {
  var slug = trimName(value).toLowerCase().replace(/[^a-z0-9_-]+/g, "-").replace(/^-+|-+$/g, "");
  return slug === "" ? "item" : slug;
}

function finiteNumber(value) {
  return typeof value === "number" && isFinite(value);
}

function normalizeRefresh(value) {
  var n = Number(value);
  if (!finiteNumber(n) || n <= 0)
    return 0;
  return Math.round(n * 1000) / 1000;
}

function normalizeScale(value) {
  var n = Number(value);
  if (!finiteNumber(n) || n <= 0)
    return 1;
  return Math.round(n * 100) / 100;
}

var TRANSFORMS = [
  "normal", "90", "180", "270",
  "flipped", "flipped-90", "flipped-180", "flipped-270"
];

function normalizeTransform(value) {
  var text = asString(value).trim().toLowerCase();
  if (text === "")
    return "normal";
  if (TRANSFORMS.indexOf(text) !== -1)
    return text;
  var n = Number(text);
  if (finiteNumber(n) && Math.floor(n) === n && n >= 0 && n < TRANSFORMS.length)
    return TRANSFORMS[n];
  return "normal";
}

function isQuarterTurn(transform) {
  var name = normalizeTransform(transform);
  return name === "90" || name === "270" || name === "flipped-90" || name === "flipped-270";
}

function computeLogicalSize(width, height, scale, transform) {
  var w = Number(width);
  var h = Number(height);
  var s = Number(scale === undefined || scale === null ? 1 : scale);
  if (!finiteNumber(w) || !finiteNumber(h) || w <= 0 || h <= 0 || !finiteNumber(s) || s <= 0)
    return { width: 0, height: 0 };
  var effectiveW = isQuarterTurn(transform) ? h : w;
  var effectiveH = isQuarterTurn(transform) ? w : h;
  return {
    width: Math.round(effectiveW / s),
    height: Math.round(effectiveH / s)
  };
}

function formatRefresh(value) {
  var r = normalizeRefresh(value);
  if (r <= 0)
    return "";
  return r.toFixed(2).replace(/\.00$/, "").replace(/(\.\d*[1-9])0+$/, "$1");
}

function modeIdFor(width, height, refresh) {
  var w = Number(width);
  var h = Number(height);
  var r = Number(refresh);
  var hz = formatRefresh(r);
  if (!finiteNumber(w) || !finiteNumber(h) || w <= 0 || h <= 0 || hz === "")
    return "";
  return w + "x" + h + "@" + hz;
}

function gcd(a, b) {
  var x = Math.abs(Math.round(Number(a) || 0));
  var y = Math.abs(Math.round(Number(b) || 0));
  while (y > 0) {
    var rest = x % y;
    x = y;
    y = rest;
  }
  return x;
}

function aspectLabel(width, height) {
  var w = Math.round(Number(width) || 0);
  var h = Math.round(Number(height) || 0);
  if (w <= 0 || h <= 0)
    return "";
  var divisor = gcd(w, h);
  if (divisor <= 0)
    return "";
  return (w / divisor) + ":" + (h / divisor);
}

function isOutputActive(output) {
  if (!output || typeof output !== "object")
    return false;
  return output.active !== false && output.disabled !== true && output.enabled !== false;
}

function outputName(output) {
  if (!output || typeof output !== "object")
    return "";
  return asString(output.outputId || output.name).trim();
}

function snapshotOutput(output) {
  var name = outputName(output);
  if (name === "")
    return null;
  var width = Math.round(Number(output.width) || 0);
  var height = Math.round(Number(output.height) || 0);
  var refresh = normalizeRefresh(output.refresh);
  var scale = normalizeScale(output.scale);
  var transform = normalizeTransform(output.transform);
  var active = isOutputActive(output);
  var size = computeLogicalSize(width, height, scale, transform);
  return {
    outputId: name,
    name: name,
    description: asString(output.description || output.model || output.make),
    serial: asString(output.serial),
    width: width,
    height: height,
    refresh: refresh,
    scale: scale,
    transform: transform,
    x: Math.round(Number(output.x) || 0),
    y: Math.round(Number(output.y) || 0),
    logicalWidth: size.width,
    logicalHeight: size.height,
    active: active,
    disabled: !active,
    mirror: asString(output.mirror).trim(),
    isPrimary: output.isPrimary === true
  };
}

function uniqueId(prefix, items, seed) {
  var base = asString(prefix) || "item";
  var taken = {};
  var list = Array.isArray(items) ? items : [];
  for (var i = 0; i < list.length; ++i) {
    if (list[i] && list[i].id)
      taken[asString(list[i].id)] = true;
  }
  var candidate = base;
  var extra = asString(seed).trim();
  if (extra !== "")
    candidate = base + "-" + slugify(extra);
  if (!taken[candidate])
    return candidate;
  var suffix = 2;
  while (taken[candidate + "-" + suffix])
    suffix += 1;
  return candidate + "-" + suffix;
}

function makeLayoutProfile(id, name, outputs, primaryId, now) {
  var cleanName = trimName(name);
  if (cleanName === "")
    return null;
  var list = isListLike(outputs) ? toArray(outputs) : [];
  var entries = [];
  for (var i = 0; i < list.length; ++i) {
    var snapshot = snapshotOutput(list[i]);
    if (!snapshot)
      continue;
    if (entries.some(function (entry) { return entry.outputId === snapshot.outputId; }))
      continue;
    entries.push(snapshot);
  }
  if (entries.length === 0)
    return null;
  var active = entries.filter(function (entry) { return entry.active; });
  if (active.length === 0)
    return null;
  var primary = asString(primaryId).trim();
  var primaryExists = active.some(function (entry) { return entry.outputId === primary; });
  if (!primaryExists) {
    var marked = active.find(function (entry) { return entry.isPrimary; });
    primary = marked ? marked.outputId : active[0].outputId;
  }
  var profileId = asString(id).trim();
  if (profileId === "")
    profileId = "layout-" + slugify(cleanName);
  return {
    id: profileId,
    name: cleanName,
    createdAt: asString(now),
    primaryId: primary,
    outputs: entries
  };
}

function sanitizeLayoutOutput(raw) {
  if (!raw || typeof raw !== "object")
    return null;
  var name = asString(raw.outputId || raw.name).trim();
  if (name === "")
    return null;
  var width = Math.round(Number(raw.width) || 0);
  var height = Math.round(Number(raw.height) || 0);
  var refresh = normalizeRefresh(raw.refresh);
  var scale = normalizeScale(raw.scale);
  var transform = normalizeTransform(raw.transform);
  var active = raw.active !== false && raw.disabled !== true;
  var size = computeLogicalSize(width, height, scale, transform);
  return {
    outputId: name,
    name: name,
    description: asString(raw.description),
    serial: asString(raw.serial),
    width: width,
    height: height,
    refresh: refresh,
    scale: scale,
    transform: transform,
    x: Math.round(Number(raw.x) || 0),
    y: Math.round(Number(raw.y) || 0),
    logicalWidth: size.width,
    logicalHeight: size.height,
    active: active,
    disabled: !active,
    mirror: asString(raw.mirror).trim(),
    isPrimary: raw.isPrimary === true
  };
}

function sanitizeLayoutProfile(raw) {
  if (!isPlainObject(raw))
    return null;
  var name = trimName(raw.name);
  if (name === "")
    return null;
  var list = isListLike(raw.outputs) ? toArray(raw.outputs) : [];
  var entries = [];
  var seen = {};
  for (var i = 0; i < list.length; ++i) {
    var entry = sanitizeLayoutOutput(list[i]);
    if (!entry || seen[entry.outputId])
      continue;
    seen[entry.outputId] = true;
    entries.push(entry);
  }
  if (entries.length === 0)
    return null;
  if (!entries.some(function (entry) { return entry.active; }))
    return null;
  var id = asString(raw.id).trim();
  if (id === "")
    id = "layout-" + slugify(name);
  return {
    id: id,
    name: name,
    createdAt: asString(raw.createdAt),
    primaryId: asString(raw.primaryId).trim(),
    outputs: entries
  };
}

function makeResolutionPreset(id, name, output, now) {
  var cleanName = trimName(name);
  if (cleanName === "" || !output || typeof output !== "object")
    return null;
  var width = Math.round(Number(output.width) || 0);
  var height = Math.round(Number(output.height) || 0);
  var refresh = normalizeRefresh(output.refresh);
  var scale = normalizeScale(output.scale);
  if (width <= 0 || height <= 0 || refresh <= 0 || scale <= 0)
    return null;
  var presetId = asString(id).trim();
  if (presetId === "")
    presetId = "preset-" + slugify(cleanName);
  return {
    id: presetId,
    name: cleanName,
    createdAt: asString(now),
    width: width,
    height: height,
    refresh: refresh,
    scale: scale
  };
}

function sanitizeResolutionPreset(raw) {
  if (!isPlainObject(raw))
    return null;
  var name = trimName(raw.name);
  if (name === "")
    return null;
  var width = Math.round(Number(raw.width) || 0);
  var height = Math.round(Number(raw.height) || 0);
  var refresh = normalizeRefresh(raw.refresh);
  var scale = normalizeScale(raw.scale);
  if (width <= 0 || height <= 0 || refresh <= 0 || scale <= 0)
    return null;
  var id = asString(raw.id).trim();
  if (id === "")
    id = "preset-" + slugify(name);
  return {
    id: id,
    name: name,
    createdAt: asString(raw.createdAt),
    width: width,
    height: height,
    refresh: refresh,
    scale: scale
  };
}

function parseStore(raw) {
  var state = {
    version: STORE_VERSION,
    lastSelectedOutput: "",
    layouts: [],
    resolutions: [],
    error: false
  };
  if (raw === undefined || raw === null)
    return state;
  var text = String(raw);
  if (text.trim() === "")
    return state;
  var data;
  try {
    data = JSON.parse(text);
  } catch (error) {
    state.error = true;
    return state;
  }
  if (!isPlainObject(data)) {
    state.error = true;
    return state;
  }
  state.lastSelectedOutput = asString(data.lastSelectedOutput).trim();
  var layoutSeen = {};
  var rawLayouts = isListLike(data.layouts) ? toArray(data.layouts) : [];
  for (var i = 0; i < rawLayouts.length && state.layouts.length < 64; ++i) {
    var layout = sanitizeLayoutProfile(rawLayouts[i]);
    if (!layout || layoutSeen[layout.id])
      continue;
    layoutSeen[layout.id] = true;
    state.layouts.push(layout);
  }
  var presetSeen = {};
  var rawPresets = isListLike(data.resolutions) ? toArray(data.resolutions) : [];
  for (var j = 0; j < rawPresets.length && state.resolutions.length < 64; ++j) {
    var preset = sanitizeResolutionPreset(rawPresets[j]);
    if (!preset || presetSeen[preset.id])
      continue;
    presetSeen[preset.id] = true;
    state.resolutions.push(preset);
  }
  return state;
}

function serializeStore(state) {
  var source = isPlainObject(state) ? state : {};
  var layouts = isListLike(source.layouts) ? toArray(source.layouts) : [];
  var resolutions = isListLike(source.resolutions) ? toArray(source.resolutions) : [];
  return JSON.stringify({
    version: STORE_VERSION,
    lastSelectedOutput: asString(source.lastSelectedOutput).trim(),
    layouts: layouts,
    resolutions: resolutions
  }, null, 2) + "\n";
}

function matchMode(output, width, height, refresh) {
  if (!output || typeof output !== "object")
    return null;
  var w = Math.round(Number(width) || 0);
  var h = Math.round(Number(height) || 0);
  if (w <= 0 || h <= 0)
    return null;
  var targetRefresh = normalizeRefresh(refresh);
  var modes = isListLike(output.availableModes) ? toArray(output.availableModes) : [];
  if (modes.length === 0)
    return { width: w, height: h, refresh: targetRefresh, id: modeIdFor(w, h, targetRefresh), synthetic: true };
  var best = null;
  var bestDelta = Infinity;
  for (var i = 0; i < modes.length; ++i) {
    var mode = modes[i];
    if (!mode || typeof mode !== "object")
      continue;
    var mw = Math.round(Number(mode.width) || 0);
    var mh = Math.round(Number(mode.height) || 0);
    if (mw !== w || mh !== h)
      continue;
    var mr = normalizeRefresh(mode.refresh);
    if (targetRefresh > 0 && mr > 0) {
      var delta = Math.abs(mr - targetRefresh);
      if (delta > 0.05)
        continue;
      if (delta < bestDelta) {
        best = mode;
        bestDelta = delta;
      }
    } else if (!best) {
      best = mode;
    }
  }
  if (!best)
    return null;
  return {
    id: asString(best.id || best.key).trim(),
    width: Math.round(Number(best.width) || w),
    height: Math.round(Number(best.height) || h),
    refresh: normalizeRefresh(best.refresh) || targetRefresh,
    label: asString(best.label)
  };
}

function modeAvailable(output, width, height, refresh) {
  var w = Math.round(Number(width) || 0);
  var h = Math.round(Number(height) || 0);
  var r = normalizeRefresh(refresh);
  if (w <= 0 || h <= 0)
    return false;
  var hasModes = output && isListLike(output.availableModes) && toArray(output.availableModes).length > 0;
  if (!hasModes)
    return r > 0 || refresh === 0 || refresh === undefined;
  return matchMode(output, w, h, r) !== null;
}

function addIssue(issues, code) {
  if (issues.indexOf(code) === -1)
    issues.push(code);
}

function validateLayoutProfile(profile, currentOutputs) {
  var result = {
    available: false,
    reasonKey: "",
    params: {},
    issues: [],
    missing: [],
    modeIssues: []
  };
  if (!profile || !isPlainObject(profile) || !isListLike(profile.outputs)) {
    addIssue(result.issues, "empty");
    result.reasonKey = "panels.display.profiles-reason-empty";
    return result;
  }
  var entries = toArray(profile.outputs);
  if (entries.length === 0) {
    addIssue(result.issues, "empty");
    result.reasonKey = "panels.display.profiles-reason-empty";
    return result;
  }
  var currentMap = {};
  var currentList = isListLike(currentOutputs) ? toArray(currentOutputs) : [];
  for (var c = 0; c < currentList.length; ++c) {
    var name = outputName(currentList[c]);
    if (name !== "")
      currentMap[name] = currentList[c];
  }
  var byName = {};
  var activeCount = 0;
  for (var i = 0; i < entries.length; ++i) {
    var entry = entries[i];
    if (!entry || typeof entry !== "object")
      continue;
    var entryName = outputName(entry);
    if (entryName === "") {
      addIssue(result.issues, "invalid-geometry");
      continue;
    }
    if (byName[entryName])
      addIssue(result.issues, "duplicate-output");
    byName[entryName] = entry;
    var active = isOutputActive(entry);
    if (active)
      activeCount += 1;
    var xValid = finiteNumber(Number(entry.x)) && finiteNumber(Number(entry.y));
    var scaleValid = finiteNumber(Number(entry.scale)) && Number(entry.scale) > 0;
    if (!xValid || !scaleValid)
      addIssue(result.issues, "invalid-geometry");
    if (!currentMap[entryName]) {
      if (result.missing.indexOf(entryName) === -1)
        result.missing.push(entryName);
      continue;
    }
    if (active) {
      var width = Number(entry.width);
      var height = Number(entry.height);
      var refresh = Number(entry.refresh);
      if (!finiteNumber(width) || !finiteNumber(height) || width <= 0 || height <= 0 ||
          !finiteNumber(refresh) || refresh < 0) {
        addIssue(result.issues, "invalid-geometry");
      } else if (!modeAvailable(currentMap[entryName], width, height, refresh)) {
        addIssue(result.issues, "mode-unavailable");
        if (result.modeIssues.indexOf(entryName) === -1)
          result.modeIssues.push(entryName);
      }
    }
  }
  if (activeCount === 0)
    addIssue(result.issues, "no-active");
  for (var j = 0; j < entries.length; ++j) {
    var source = entries[j];
    if (!source || typeof source !== "object")
      continue;
    var sourceName = outputName(source);
    var mirror = asString(source.mirror).trim();
    if (mirror === "")
      continue;
    if (mirror === sourceName || !byName[mirror] || !isOutputActive(byName[mirror]))
      addIssue(result.issues, "invalid-mirror");
  }
  var primary = asString(profile.primaryId).trim();
  if (primary !== "") {
    var primaryEntry = byName[primary];
    if (!primaryEntry || !isOutputActive(primaryEntry))
      addIssue(result.issues, "invalid-primary");
  }
  if (result.issues.indexOf("empty") !== -1) {
    result.reasonKey = "panels.display.profiles-reason-empty";
  } else if (result.missing.length > 0) {
    result.reasonKey = "panels.display.profiles-reason-missing";
    result.params = { outputs: result.missing.join(", ") };
  } else if (result.modeIssues.length > 0) {
    result.reasonKey = "panels.display.profiles-reason-mode";
    result.params = { output: result.modeIssues[0] };
  } else if (result.issues.length > 0) {
    result.reasonKey = "panels.display.profiles-reason-topology";
  } else {
    result.available = true;
  }
  return result;
}

function prepareLayoutProfile(profile, currentOutputs) {
  var check = validateLayoutProfile(profile, currentOutputs);
  if (!check.available) {
    return {
      ok: false,
      outputs: [],
      primaryId: "",
      reasonKey: check.reasonKey,
      params: check.params,
      issues: check.issues,
      missing: check.missing,
      modeIssues: check.modeIssues
    };
  }
  var currentList = toArray(currentOutputs);
  var resultOutputs = clone(currentList);
  var currentMap = {};
  for (var i = 0; i < currentList.length; ++i) {
    var name = outputName(currentList[i]);
    if (name !== "")
      currentMap[name] = currentList[i];
  }
  var entries = toArray(profile.outputs);
  var primaryId = asString(profile.primaryId).trim();
  var primaryActive = false;
  var profileMarkedPrimary = "";
  for (var j = 0; j < entries.length; ++j) {
    var entry = entries[j];
    var entryName = outputName(entry);
    var targetIndex = -1;
    for (var k = 0; k < resultOutputs.length; ++k) {
      if (outputName(resultOutputs[k]) === entryName) {
        targetIndex = k;
        break;
      }
    }
    if (targetIndex < 0)
      continue;
    var target = resultOutputs[targetIndex];
    var active = isOutputActive(entry);
    var width = Math.round(Number(entry.width) || 0);
    var height = Math.round(Number(entry.height) || 0);
    var refresh = normalizeRefresh(entry.refresh);
    var scale = normalizeScale(entry.scale);
    var transform = normalizeTransform(entry.transform);
    var size = computeLogicalSize(width, height, scale, transform);
    var matchedMode = active ? matchMode(currentMap[entryName], width, height, refresh) : null;
    var next = clone(target);
    next.width = width;
    next.height = height;
    next.refresh = refresh;
    next.scale = scale;
    next.transform = transform;
    next.x = Math.round(Number(entry.x) || 0);
    next.y = Math.round(Number(entry.y) || 0);
    next.active = active;
    next.disabled = !active;
    next.mirror = asString(entry.mirror).trim();
    next.logicalWidth = size.width;
    next.logicalHeight = size.height;
    next.resolutionLabel = width + "×" + height;
    if (active)
      next.modeId = matchedMode && matchedMode.id ? matchedMode.id : modeIdFor(width, height, refresh);
    if (entryName === primaryId && active)
      primaryActive = true;
    if (entry.isPrimary === true && active && profileMarkedPrimary === "")
      profileMarkedPrimary = entryName;
    resultOutputs[targetIndex] = next;
  }
  if (!primaryActive) {
    primaryId = "";
    var primaryMarked = "";
    var firstActive = "";
    for (var m = 0; m < resultOutputs.length; ++m) {
      var out = resultOutputs[m];
      if (!isOutputActive(out))
        continue;
      if (firstActive === "")
        firstActive = outputName(out);
      if (!primaryMarked && out.isPrimary)
        primaryMarked = outputName(out);
    }
    primaryId = profileMarkedPrimary || primaryMarked || firstActive;
  }
  return {
    ok: true,
    outputs: resultOutputs,
    primaryId: primaryId,
    reasonKey: "",
    params: {},
    issues: [],
    missing: [],
    modeIssues: []
  };
}

function validateResolutionPreset(preset, output) {
  var result = {
    available: false,
    reasonKey: "",
    params: {},
    mode: null
  };
  if (!preset || typeof preset !== "object") {
    result.reasonKey = "panels.display.presets-reason-invalid";
    return result;
  }
  var width = Math.round(Number(preset.width) || 0);
  var height = Math.round(Number(preset.height) || 0);
  var refresh = normalizeRefresh(preset.refresh);
  var scale = normalizeScale(preset.scale);
  if (width <= 0 || height <= 0 || refresh <= 0 || scale <= 0) {
    result.reasonKey = "panels.display.presets-reason-invalid";
    return result;
  }
  if (!output || typeof output !== "object") {
    result.reasonKey = "panels.display.presets-reason-no-output";
    return result;
  }
  var outputLabel = outputName(output);
  var matched = matchMode(output, width, height, refresh);
  if (!matched) {
    result.reasonKey = "panels.display.presets-reason-mode";
    result.params = { output: outputLabel };
    return result;
  }
  result.available = true;
  result.mode = matched;
  result.params = { output: outputLabel };
  return result;
}

function prepareResolutionPreset(preset, output) {
  var check = validateResolutionPreset(preset, output);
  if (!check.available) {
    return {
      ok: false,
      outputId: output ? outputName(output) : "",
      changes: {},
      mode: null,
      reasonKey: check.reasonKey,
      params: check.params
    };
  }
  var mode = check.mode;
  var width = mode && mode.width ? Math.round(Number(mode.width)) : Math.round(Number(preset.width));
  var height = mode && mode.height ? Math.round(Number(mode.height)) : Math.round(Number(preset.height));
  var refresh = mode && mode.refresh ? normalizeRefresh(mode.refresh) : normalizeRefresh(preset.refresh);
  var scale = normalizeScale(preset.scale);
  var transform = normalizeTransform(output.transform);
  var size = computeLogicalSize(width, height, scale, transform);
  return {
    ok: true,
    outputId: outputName(output),
    mode: mode,
    reasonKey: "",
    params: {},
    changes: {
      width: width,
      height: height,
      refresh: refresh,
      scale: scale,
      logicalWidth: size.width,
      logicalHeight: size.height,
      modeId: mode && mode.id ? mode.id : modeIdFor(width, height, refresh),
      resolutionLabel: width + "×" + height
    }
  };
}

function outputRect(output) {
  var base = output || {};
  var width = Number(base.logicalWidth);
  var height = Number(base.logicalHeight);
  if (!finiteNumber(width) || !finiteNumber(height) || width <= 0 || height <= 0) {
    var size = computeLogicalSize(base.width, base.height, base.scale, base.transform);
    width = size.width;
    height = size.height;
  }
  return {
    x: Number(base.x) || 0,
    y: Number(base.y) || 0,
    width: Math.max(1, width || 1),
    height: Math.max(1, height || 1)
  };
}

function layoutBounds(outputs) {
  var list = isListLike(outputs) ? toArray(outputs) : [];
  var minX = Infinity;
  var minY = Infinity;
  var maxX = -Infinity;
  var maxY = -Infinity;
  var count = 0;
  for (var i = 0; i < list.length; ++i) {
    var output = list[i];
    if (!isOutputActive(output))
      continue;
    var rect = outputRect(output);
    minX = Math.min(minX, rect.x);
    minY = Math.min(minY, rect.y);
    maxX = Math.max(maxX, rect.x + rect.width);
    maxY = Math.max(maxY, rect.y + rect.height);
    count += 1;
  }
  if (count === 0 || !finiteNumber(minX) || !finiteNumber(minY))
    return { minX: 0, minY: 0, maxX: 1920, maxY: 1080, width: 1920, height: 1080 };
  return {
    minX: minX,
    minY: minY,
    maxX: maxX,
    maxY: maxY,
    width: Math.max(1, maxX - minX),
    height: Math.max(1, maxY - minY)
  };
}

function scaledLayout(outputs, viewWidth, viewHeight, padding) {
  var width = Math.max(1, Number(viewWidth) || 1);
  var height = Math.max(1, Number(viewHeight) || 1);
  var pad = Math.max(0, Number(padding) || 0);
  var list = isListLike(outputs) ? toArray(outputs) : [];
  var bounds = layoutBounds(list);
  var availableWidth = Math.max(1, width - pad * 2);
  var availableHeight = Math.max(1, height - pad * 2);
  var scale = Math.min(availableWidth / bounds.width, availableHeight / bounds.height);
  if (!finiteNumber(scale) || scale <= 0)
    scale = 1;
  var offsetX = (width - bounds.width * scale) / 2;
  var offsetY = (height - bounds.height * scale) / 2;
  var rects = [];
  for (var i = 0; i < list.length; ++i) {
    var output = list[i];
    if (!isOutputActive(output))
      continue;
    var rect = outputRect(output);
    var name = outputName(output);
    rects.push({
      outputId: name,
      name: name,
      x: offsetX + (rect.x - bounds.minX) * scale,
      y: offsetY + (rect.y - bounds.minY) * scale,
      width: Math.max(2, rect.width * scale),
      height: Math.max(2, rect.height * scale),
      isPrimary: output.isPrimary === true,
      selected: false
    });
  }
  return { bounds: bounds, scale: scale, offsetX: offsetX, offsetY: offsetY, rects: rects };
}

function workspacePolicy(workspaces, options) {
  var opts = isPlainObject(options) ? options : {};
  var minimumSource = opts.minimum !== undefined ? opts.minimum : opts.minWorkspaces;
  var minimum = Number(minimumSource);
  if (!finiteNumber(minimum) || minimum < 0)
    minimum = 0;
  else
    minimum = Math.round(minimum);
  var axis = asString(opts.axis).trim().toLowerCase() === "horizontal" ? "horizontal" : "vertical";
  var cyclic = opts.cyclic === true;
  var layoutMode = asString(opts.layoutMode).trim();
  if (isListLike(workspaces)) {
    var list = toArray(workspaces).map(function (item) {
      return asString(item).trim();
    }).filter(function (item) {
      return item !== "";
    });
    return {
      mode: "names",
      names: list,
      count: list.length,
      minimum: minimum,
      axis: axis,
      cyclic: cyclic,
      layoutMode: layoutMode
    };
  }
  if (typeof workspaces === "number" && isFinite(workspaces)) {
    var count = Math.max(1, Math.min(64, Math.round(workspaces)));
    return {
      mode: "count",
      names: [],
      count: count,
      minimum: minimum,
      axis: axis,
      cyclic: cyclic,
      layoutMode: layoutMode
    };
  }
  if (workspaces === "global") {
    return {
      mode: "global",
      names: [],
      count: 4,
      minimum: minimum,
      axis: axis,
      cyclic: cyclic,
      layoutMode: layoutMode
    };
  }
  return {
    mode: "dynamic",
    names: [],
    count: 4,
    minimum: minimum,
    axis: axis,
    cyclic: cyclic,
    layoutMode: layoutMode
  };
}

function outputsSignature(outputs) {
  var list = isListLike(outputs) ? toArray(outputs) : [];
  var rows = [];
  for (var i = 0; i < list.length; ++i) {
    var output = list[i];
    if (!output || typeof output !== "object")
      continue;
    rows.push([
      outputName(output),
      Number(output.width) || 0,
      Number(output.height) || 0,
      normalizeRefresh(output.refresh),
      normalizeScale(output.scale),
      normalizeTransform(output.transform),
      Math.round(Number(output.x) || 0),
      Math.round(Number(output.y) || 0),
      isOutputActive(output) ? 1 : 0,
      asString(output.mirror).trim()
    ].join(":"));
  }
  rows.sort();
  return rows.join("|");
}

function hasPendingOutputChanges(draftOutputs, originalOutputs) {
  if (!isListLike(draftOutputs) || !isListLike(originalOutputs))
    return false;
  return outputsSignature(draftOutputs) !== outputsSignature(originalOutputs);
}

function findOutput(outputs, name) {
  var target = asString(name).trim();
  if (target === "")
    return null;
  var list = isListLike(outputs) ? toArray(outputs) : [];
  for (var i = 0; i < list.length; ++i) {
    if (outputName(list[i]) === target)
      return list[i];
  }
  return null;
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    STORE_VERSION: STORE_VERSION,
    parseStore: parseStore,
    serializeStore: serializeStore,
    makeLayoutProfile: makeLayoutProfile,
    makeResolutionPreset: makeResolutionPreset,
    validateLayoutProfile: validateLayoutProfile,
    prepareLayoutProfile: prepareLayoutProfile,
    validateResolutionPreset: validateResolutionPreset,
    prepareResolutionPreset: prepareResolutionPreset,
    layoutBounds: layoutBounds,
    scaledLayout: scaledLayout,
    aspectLabel: aspectLabel,
    formatRefresh: formatRefresh,
    workspacePolicy: workspacePolicy,
    hasPendingOutputChanges: hasPendingOutputChanges,
    uniqueId: uniqueId,
    findOutput: findOutput
  };
}
