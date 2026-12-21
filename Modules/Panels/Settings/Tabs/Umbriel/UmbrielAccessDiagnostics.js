.pragma library

function obj(value) {
  return value && typeof value === "object" && !Array.isArray(value) ? value : {};
}

function arr(value) {
  return Array.isArray(value) ? value : [];
}

function dash(value) {
  if (value === undefined || value === null || value === "")
    return "—";
  return String(value);
}

function numberText(value) {
  if (typeof value !== "number" || !isFinite(value))
    return dash(value);
  if (Number.isInteger(value))
    return String(value);
  return String(Math.round(value * 1000) / 1000);
}

function trOr(tr, key, fallback) {
  const value = tr(key, {});
  return typeof value === "string" && value.indexOf("!!") !== 0 ? value : fallback;
}

function enumLabel(tr, prefix, value) {
  if (value === undefined || value === null || value === "")
    return "—";
  const raw = String(value);
  return trOr(tr, "studioAccess." + prefix + "-" + raw.replace(/[^a-zA-Z0-9]+/g, "-").toLowerCase(), raw);
}

function boolText(tr, value) {
  if (value === true)
    return tr("studioAccess.common-yes", {});
  if (value === false)
    return tr("studioAccess.common-no", {});
  return tr("studioAccess.common-unknown", {});
}

function onOffText(tr, value) {
  if (value === true)
    return tr("studioAccess.common-on", {});
  if (value === false)
    return tr("studioAccess.common-off", {});
  return tr("studioAccess.common-unknown", {});
}

function listText(value) {
  if (!Array.isArray(value))
    return dash(value);
  if (value.length === 0)
    return "—";
  return value.map(entry => {
    if (entry && typeof entry === "object")
      return Object.keys(entry).map(key => key + ": " + dash(entry[key])).join(" · ");
    return dash(entry);
  }).join(", ");
}

function xyText(point) {
  const p = obj(point);
  if (typeof p.x !== "number" || typeof p.y !== "number")
    return "—";
  return p.x.toFixed(4) + ", " + p.y.toFixed(4);
}

function primariesText(value) {
  const p = obj(value);
  const parts = [];
  for (const key of ["red", "green", "blue", "white"]) {
    if (p[key])
      parts.push(key.charAt(0).toUpperCase() + ": " + xyText(p[key]));
  }
  return parts.length ? parts.join(" · ") : "—";
}

function luminanceText(value) {
  const l = obj(value);
  if (typeof l.min !== "number" || typeof l.max !== "number")
    return "—";
  return numberText(l.min) + " – " + numberText(l.max) + " cd/m²";
}

function item(tr, key, value, tone) {
  return {
    label: tr("studioAccess." + key, {}),
    value: value === undefined || value === null || value === "" ? "—" : String(value),
    tone: tone || ""
  };
}

function rawItem(label, value, tone) {
  return {
    label: String(label || ""),
    value: value === undefined || value === null || value === "" ? "—" : String(value),
    tone: tone || ""
  };
}

function section(title, items) {
  return { title: title, items: items || [], groups: [] };
}

function groupsSection(title, groups) {
  return { title: title, items: [], groups: groups || [] };
}

function group(title, items, tone) {
  return { title: title, items: items || [], tone: tone || "" };
}

function slotText(tr, slot) {
  const s = obj(slot);
  const source = enumLabel(tr, "diag-source", s.source);
  const overlay = Object.prototype.hasOwnProperty.call(s, "overlay")
    ? dash(s.overlay)
    : tr("studioAccess.common-not-applicable", {});
  return tr("studioAccess.slot-summary", {
    name: dash(s.name),
    pool: dash(s.pool),
    source: source,
    suppressed: boolText(tr, s.suppressed),
    overlay: overlay
  });
}

function commandFor(key) {
  switch (key) {
  case "version":
    return ["umbriel", "--version"];
  case "config-validate":
    return ["umbriel", "config", "validate", "--json"];
  case "color":
    return ["umbriel", "color", "--json"];
  case "tearing":
    return ["umbriel", "tearing", "--json"];
  case "effects":
    return ["umbriel", "effects", "--json"];
  case "outputs":
    return ["umbriel", "outputs", "--json"];
  case "keyboard-layouts":
    return ["umbriel", "keyboard-layouts", "--json"];
  case "workspaces":
    return ["umbriel", "workspaces", "--json"];
  case "windows":
    return ["umbriel", "windows", "--json"];
  case "layers":
    return ["umbriel", "layers", "--json"];
  default:
    return [];
  }
}

function parseVersion(raw) {
  const line = String(raw || "").split(/\r?\n/).map(entry => entry.trim()).filter(entry => entry)[0] || "";
  const match = line.match(/umbriel\s+([^\s(]+)(?:\s+\(([^)]*)\))?/i);
  return {
    raw: line,
    version: match ? match[1] : line,
    revision: match && match[2] ? match[2] : ""
  };
}

function cleanError(text) {
  const lines = String(text || "").split(/\r?\n/).map(line => line.trim()).filter(line => line.length > 0);
  if (lines.length === 0)
    return "";
  let line = lines[lines.length - 1];
  if (line.toLowerCase().indexOf("error:") === 0)
    line = line.slice(6).trim();
  return line;
}

function parseResult(key, code, stdout, stderr, tr) {
  const out = String(stdout || "").trim();
  const error = String(stderr || "").trim();
  const cleaned = cleanError(error);
  const lower = error.toLowerCase();
  if (key === "version") {
    if (code === 0 && out)
      return { ok: true, data: parseVersion(out), emptyReason: "" };
    return { ok: false, error: tr("studioAccess.diag-error-no-output", { code: code }), detail: error };
  }
  if (key === "config-validate") {
    if (out) {
      try {
        return { ok: true, data: JSON.parse(out), emptyReason: "" };
      } catch (ignored) {
        // Fall through to the clear error below.
      }
    }
    return {
      ok: false,
      error: lower.indexOf("cannot find umbriel socket") !== -1 || lower.indexOf("cannot connect to umbriel socket") !== -1
        ? tr("studioAccess.diag-error-disconnected", {})
        : cleaned || tr("studioAccess.diag-error-invalid-json", {}),
      detail: cleaned
    };
  }
  if (code !== 0) {
    if (key === "keyboard-layouts" && lower.indexOf("no keyboard") !== -1)
      return { ok: true, data: null, emptyReason: "no-keyboard" };
    if (!error)
      return { ok: false, error: tr("studioAccess.diag-error-no-output", { code: code }), detail: "" };
    if (lower.indexOf("cannot find umbriel socket") !== -1 || lower.indexOf("cannot connect to umbriel socket") !== -1)
      return { ok: false, error: tr("studioAccess.diag-error-disconnected", {}), detail: error };
    if (lower.indexOf("malformed response") !== -1 || lower.indexOf("failed to send request") !== -1 || lower.indexOf("failed to create socket") !== -1)
      return { ok: false, error: tr("studioAccess.diag-error-response", {}), detail: error };
    return { ok: false, error: cleaned || error, detail: "" };
  }
  if (!out)
    return { ok: false, error: tr("studioAccess.diag-error-empty-response", {}), detail: "" };
  try {
    return { ok: true, data: JSON.parse(out), emptyReason: "" };
  } catch (ignored) {
    return { ok: false, error: tr("studioAccess.diag-error-invalid-json", {}), detail: "" };
  }
}

function isEmpty(key, data, emptyReason) {
  if (emptyReason === "no-keyboard")
    return true;
  if (data === null || data === undefined)
    return true;
  if (key === "config-validate" || key === "version" || key === "color" || key === "tearing")
    return false;
  if (key === "keyboard-layouts")
    return arr(obj(data).names).length === 0;
  if (key === "effects") {
    const d = obj(data);
    return arr(d.presets).length === 0 && arr(d.pools).length === 0 && arr(d.owners).length === 0 && dash(obj(d.cursor).name) === "—";
  }
  if (Array.isArray(data))
    return data.length === 0;
  return false;
}

function emptyKey(key, emptyReason) {
  if (emptyReason === "no-keyboard")
    return "studioAccess.diag-empty-no-keyboard";
  const keys = {
    "outputs": "studioAccess.diag-empty-outputs",
    "keyboard-layouts": "studioAccess.diag-empty-keyboard-layouts",
    "workspaces": "studioAccess.diag-empty-workspaces",
    "windows": "studioAccess.diag-empty-windows",
    "layers": "studioAccess.diag-empty-layers",
    "effects": "studioAccess.diag-empty-effects"
  };
  return keys[key] || "studioAccess.diag-empty-generic";
}

function modelVersion(data, tr) {
  const d = obj(data);
  return {
    summary: [item(tr, "f-version", dash(d.version)), item(tr, "f-revision", dash(d.revision))],
    highlights: [],
    advanced: [section(tr("studioAccess.s-command-output", {}), [item(tr, "f-output-text", dash(d.raw))])]
  };
}

function modelConfigValidate(data, tr) {
  const d = obj(data);
  const diagnostics = arr(d.diagnostics);
  let errors = 0;
  let warnings = 0;
  for (const entry of diagnostics) {
    const severity = obj(entry).severity === "error" ? "error" : "warning";
    if (severity === "error")
      errors++;
    else
      warnings++;
  }
  const statusKey = errors > 0
    ? "studioAccess.diag-config-status-errors"
    : warnings > 0 ? "studioAccess.diag-config-status-warnings" : "studioAccess.diag-config-status-valid";
  const tone = errors > 0 ? "error" : warnings > 0 ? "warning" : "success";
  const highlights = [];
  if (diagnostics.length === 0) {
    highlights.push({ text: tr("studioAccess.diag-config-clean", {}), tone: "success" });
  } else {
    for (const entry of diagnostics) {
      const diag = obj(entry);
      const severity = diag.severity === "error" ? "error" : "warning";
      const file = diag.file ? String(diag.file) : "";
      const location = file
        ? file + (diag.line ? ":" + diag.line : "") + (diag.column ? ":" + diag.column : "")
        : tr("studioAccess.common-no-location", {});
      highlights.push({
        text: tr("studioAccess.diag-config-line", {
          severity: severity === "error" ? tr("studioAccess.diag-severity-error", {}) : tr("studioAccess.diag-severity-warning", {}),
          message: dash(diag.message),
          location: location
        }),
        tone: severity
      });
    }
  }
  const groups = diagnostics.map((entry, index) => {
    const diag = obj(entry);
    const severity = diag.severity === "error" ? "error" : "warning";
    const file = diag.file ? String(diag.file) : "";
    const location = file
      ? file + (diag.line ? ":" + diag.line : "") + (diag.column ? ":" + diag.column : "")
      : tr("studioAccess.common-no-location", {});
    return group(tr("studioAccess.diag-diagnostic-n", { n: index + 1 }), [
      item(tr, "f-severity", severity === "error" ? tr("studioAccess.diag-severity-error", {}) : tr("studioAccess.diag-severity-warning", {}), severity),
      item(tr, "f-message", dash(diag.message)),
      item(tr, "f-file", dash(diag.file)),
      item(tr, "f-line", dash(diag.line)),
      item(tr, "f-column", dash(diag.column)),
      item(tr, "f-location", location)
    ], severity);
  });
  return {
    summary: [
      item(tr, "f-result", tr(statusKey, {}), tone),
      item(tr, "f-path", dash(d.path)),
      item(tr, "f-errors", String(errors), errors > 0 ? "error" : ""),
      item(tr, "f-warnings", String(warnings), warnings > 0 ? "warning" : ""),
      item(tr, "f-valid", boolText(tr, d.valid))
    ],
    highlights: highlights,
    advanced: [
      section(tr("studioAccess.s-command-result", {}), [
        item(tr, "f-valid", boolText(tr, d.valid)),
        item(tr, "f-path", dash(d.path)),
        item(tr, "f-errors", String(errors)),
        item(tr, "f-warnings", String(warnings))
      ]),
      groupsSection(tr("studioAccess.s-diagnostics", {}), groups)
    ]
  };
}

function modeText(mode) {
  const m = obj(mode);
  const flags = [];
  if (m.preferred)
    flags.push("preferred");
  if (m.current)
    flags.push("current");
  const refresh = typeof m.refresh_mhz === "number" ? (m.refresh_mhz / 1000).toFixed(3) : "?";
  return numberText(m.width) + "×" + numberText(m.height) + " @ " + refresh + " Hz" + (flags.length ? " (" + flags.join(", ") + ")" : "");
}

function modelOutputs(data, tr) {
  const outputs = arr(data);
  let enabled = 0;
  const highlights = [];
  const groups = outputs.map(entry => {
    const o = obj(entry);
    if (o.enabled)
      enabled++;
    const logical = obj(o.logical_size);
    const position = obj(o.position);
    const usable = obj(o.usable_area);
    const physical = obj(o.physical_size);
    const modes = arr(o.modes);
    const scanout = o.direct_scanout && typeof o.direct_scanout === "object" ? obj(o.direct_scanout) : null;
    const scanoutWindow = scanout ? obj(scanout.window) : {};
    const size = numberText(logical.width) + "×" + numberText(logical.height);
    const description = o.description ? " — " + String(o.description) : "";
    highlights.push({
      text: tr("studioAccess.diag-output-line", {
        name: (o.focused ? "★ " : "") + dash(o.name) + description,
        detail: tr("studioAccess.diag-output-detail", {
          size: size,
          scale: numberText(o.scale),
          state: o.enabled ? tr("studioAccess.common-enabled", {}) : tr("studioAccess.common-disabled", {})
        })
      }),
      tone: o.enabled ? "" : "warning"
    });
    const modeLines = modes.map((mode, modeIndex) => tr("studioAccess.diag-mode-n", {
      n: modeIndex + 1,
      detail: modeText(mode)
    }));
    const adaptive = o.adaptive_sync === true
      ? tr("studioAccess.common-enabled", {})
      : o.adaptive_sync === false ? tr("studioAccess.common-disabled", {}) : tr("studioAccess.common-unavailable", {});
    return group(dash(o.name), [
      item(tr, "f-name", dash(o.name)),
      item(tr, "f-description", dash(o.description)),
      item(tr, "f-make", dash(o.make)),
      item(tr, "f-model", dash(o.model)),
      item(tr, "f-serial", dash(o.serial)),
      item(tr, "f-config-name", dash(o.config_name)),
      item(tr, "f-physical-size", numberText(physical.width_mm) + "×" + numberText(physical.height_mm) + " mm"),
      item(tr, "f-enabled", onOffText(tr, o.enabled)),
      item(tr, "f-powered", onOffText(tr, o.powered)),
      item(tr, "f-focused", boolText(tr, o.focused)),
      item(tr, "f-active-workspace", dash(o.active_workspace)),
      item(tr, "f-position", numberText(position.x) + ", " + numberText(position.y)),
      item(tr, "f-logical-size", size),
      item(tr, "f-usable-area", numberText(usable.width) + "×" + numberText(usable.height) + " @ " + numberText(usable.x) + ", " + numberText(usable.y)),
      item(tr, "f-transform", enumLabel(tr, "diag-transform", o.transform)),
      item(tr, "f-scale", numberText(o.scale)),
      item(tr, "f-adaptive-sync", adaptive),
      item(tr, "f-hdr-active", boolText(tr, o.hdr_active)),
      item(tr, "f-direct-scanout", scanout ? (scanout.active ? tr("studioAccess.common-active", {}) : tr("studioAccess.common-inactive", {})) : tr("studioAccess.common-unavailable", {})),
      item(tr, "f-direct-scanout-reason", scanout ? dash(scanout.reason) : "—"),
      item(tr, "f-direct-scanout-window", scanout && scanout.window
        ? dash(scanoutWindow.app_id) + " — " + dash(scanoutWindow.title) + " (" + dash(scanoutWindow.id) + ")"
        : "—"),
      item(tr, "f-direct-scanout-commits", scanout ? numberText(scanout.commits) : "—"),
      item(tr, "f-scanout-commits", scanout ? numberText(scanout.scanout_commits) : "—"),
      item(tr, "f-commit-seq", scanout ? numberText(scanout.commit_seq) : "—"),
      item(tr, "f-modes", modeLines.length ? modeLines.join(" · ") : "—")
    ]);
  });
  return {
    summary: [
      item(tr, "f-output-count", String(outputs.length)),
      item(tr, "f-enabled-count", String(enabled))
    ],
    highlights: highlights,
    advanced: [groupsSection(tr("studioAccess.s-outputs", {}), groups)]
  };
}

function modelKeyboardLayouts(data, tr) {
  const d = obj(data);
  const names = arr(d.names);
  const current = Number.isInteger(d.current_index) ? d.current_index : -1;
  const currentName = current >= 0 && current < names.length ? names[current] : "";
  const highlights = names.map((name, index) => ({
    text: (index === current ? "★ " : "") + dash(name),
    tone: index === current ? "success" : ""
  }));
  const groups = names.map((name, index) => group(tr("studioAccess.diag-layout-n", { n: index + 1 }), [
    item(tr, "f-name", dash(name)),
    item(tr, "f-index", String(index)),
    item(tr, "f-current", boolText(tr, index === current))
  ]));
  return {
    summary: [
      item(tr, "f-current-layout", dash(currentName)),
      item(tr, "f-layouts", String(names.length)),
      item(tr, "f-current-index", String(current))
    ],
    highlights: highlights,
    advanced: [
      section(tr("studioAccess.s-keyboard-layouts", {}), [
        item(tr, "f-current-layout", dash(currentName)),
        item(tr, "f-current-index", String(current))
      ]),
      groupsSection(tr("studioAccess.s-layouts", {}), groups)
    ]
  };
}

function workspaceFlags(tr, workspace) {
  const flags = [];
  if (workspace.active)
    flags.push(tr("studioAccess.common-active", {}));
  if (workspace.focused)
    flags.push(tr("studioAccess.common-focused", {}));
  if (workspace.occupied)
    flags.push(tr("studioAccess.common-occupied", {}));
  if (workspace.urgent)
    flags.push(tr("studioAccess.common-urgent", {}));
  return flags.length ? flags.join(" · ") : "—";
}

function modelWorkspaces(data, tr) {
  const workspaces = arr(data);
  let active = 0;
  let occupied = 0;
  const highlights = [];
  const groups = workspaces.map(workspace => {
    const w = obj(workspace);
    if (w.active)
      active++;
    if (w.occupied)
      occupied++;
    highlights.push({
      text: tr("studioAccess.diag-workspace-line", {
        output: dash(w.output),
        name: dash(w.name) || dash(w.id),
        layout: enumLabel(tr, "diag-layout-mode", w.layout),
        flags: workspaceFlags(tr, w)
      }),
      tone: w.urgent ? "error" : w.focused ? "success" : ""
    });
    return group(dash(w.output) + " · " + (dash(w.name) || dash(w.id)), [
      item(tr, "f-id", dash(w.id)),
      item(tr, "f-name", dash(w.name)),
      item(tr, "f-named", boolText(tr, w.named)),
      item(tr, "f-persistent", boolText(tr, w.persistent)),
      item(tr, "f-home-output", dash(w.home_output)),
      item(tr, "f-index", dash(w.index)),
      item(tr, "f-output", dash(w.output)),
      item(tr, "f-active", boolText(tr, w.active)),
      item(tr, "f-previous", boolText(tr, w.previous)),
      item(tr, "f-focused", boolText(tr, w.focused)),
      item(tr, "f-occupied", boolText(tr, w.occupied)),
      item(tr, "f-window-count", numberText(w.window_count)),
      item(tr, "f-focused-window", dash(w.focused_window)),
      item(tr, "f-urgent", boolText(tr, w.urgent)),
      item(tr, "f-layout", enumLabel(tr, "diag-layout-mode", w.layout)),
      item(tr, "f-layout-override", boolText(tr, w.layout_override))
    ]);
  });
  return {
    summary: [
      item(tr, "f-workspace-count", String(workspaces.length)),
      item(tr, "f-active-count", String(active)),
      item(tr, "f-occupied-count", String(occupied))
    ],
    highlights: highlights,
    advanced: [groupsSection(tr("studioAccess.s-workspaces", {}), groups)]
  };
}

function windowExtraFlags(tr, window) {
  const flags = [];
  if (window.minimized)
    flags.push(tr("studioAccess.common-minimized", {}));
  if (!window.visible)
    flags.push(tr("studioAccess.common-hidden", {}));
  if (window.urgent)
    flags.push(tr("studioAccess.common-urgent", {}));
  if (window.fullscreen || window.windowed_fullscreen)
    flags.push(tr("studioAccess.common-fullscreen", {}));
  if (window.maximized)
    flags.push(tr("studioAccess.common-maximized", {}));
  if (window.pinned)
    flags.push(tr("studioAccess.common-pinned", {}));
  if (window.xwayland)
    flags.push(tr("studioAccess.diag-xwayland", {}));
  return flags.length ? flags.join(" · ") : "—";
}

function windowStateText(tr, window) {
  if (window.floating)
    return tr("studioAccess.diag-layout-floating", {});
  if (window.tabbed)
    return tr("studioAccess.diag-layout-tabbed", {});
  return tr("studioAccess.diag-layout-tiled", {});
}

function modelWindows(data, tr) {
  const windows = arr(data);
  let active = 0;
  let urgent = 0;
  const highlights = [];
  const groups = windows.map(window => {
    const w = obj(window);
    if (w.active)
      active++;
    if (w.urgent)
      urgent++;
    highlights.push({
      text: tr("studioAccess.diag-window-line", {
        focus: w.active ? "★ " : (w.urgent ? "! " : "  "),
        title: dash(w.title) || dash(w.app_id) || dash(w.id),
        app: dash(w.app_id),
        state: windowStateText(tr, w),
        extra: windowExtraFlags(tr, w),
        geometry: numberText(w.w) + "×" + numberText(w.h) + " @ " + numberText(w.x) + ", " + numberText(w.y),
        output: dash(w.output)
      }),
      tone: w.urgent ? "error" : w.active ? "success" : ""
    });
    return group(dash(w.title) || dash(w.app_id) || dash(w.id), [
      item(tr, "f-id", dash(w.id)),
      item(tr, "f-workspace", dash(w.workspace)),
      item(tr, "f-scratchpad", dash(w.scratchpad)),
      item(tr, "f-active", boolText(tr, w.active)),
      item(tr, "f-app-id", dash(w.app_id)),
      item(tr, "f-title", dash(w.title)),
      item(tr, "f-xdg-tag", dash(w.xdg_tag)),
      item(tr, "f-content-type", enumLabel(tr, "diag-content-type", w.content_type)),
      item(tr, "f-floating", boolText(tr, w.floating)),
      item(tr, "f-title-bar", boolText(tr, w.title_bar)),
      item(tr, "f-fullscreen", boolText(tr, w.fullscreen)),
      item(tr, "f-windowed-fullscreen", boolText(tr, w.windowed_fullscreen)),
      item(tr, "f-maximized", boolText(tr, w.maximized)),
      item(tr, "f-maximized-to-edges", boolText(tr, w.maximized_to_edges)),
      item(tr, "f-pinned", boolText(tr, w.pinned)),
      item(tr, "f-visible", boolText(tr, w.visible)),
      item(tr, "f-output", dash(w.output)),
      item(tr, "f-parent", dash(w.parent)),
      item(tr, "f-column", numberText(w.column)),
      item(tr, "f-row", numberText(w.row)),
      item(tr, "f-tabbed", boolText(tr, w.tabbed)),
      item(tr, "f-tab-index", numberText(w.tab_index)),
      item(tr, "f-tab-hidden", boolText(tr, w.tab_hidden)),
      item(tr, "f-minimizable", boolText(tr, w.minimizable)),
      item(tr, "f-minimized", boolText(tr, w.minimized)),
      item(tr, "f-region", dash(w.region)),
      item(tr, "f-border-effect", slotText(tr, w.border_effect)),
      item(tr, "f-window-effect", slotText(tr, w.window_effect)),
      item(tr, "f-focused", boolText(tr, w.focused)),
      item(tr, "f-urgent", boolText(tr, w.urgent)),
      item(tr, "f-xwayland", boolText(tr, w.xwayland)),
      item(tr, "f-pid", numberText(w.pid)),
      item(tr, "f-x", numberText(w.x)),
      item(tr, "f-y", numberText(w.y)),
      item(tr, "f-w", numberText(w.w)),
      item(tr, "f-h", numberText(w.h))
    ]);
  });
  return {
    summary: [
      item(tr, "f-window-count", String(windows.length)),
      item(tr, "f-active-count", String(active)),
      item(tr, "f-urgent-count", String(urgent), urgent > 0 ? "warning" : "")
    ],
    highlights: highlights,
    advanced: [groupsSection(tr("studioAccess.s-windows", {}), groups)]
  };
}

function modelLayers(data, tr) {
  const layers = arr(data);
  let mapped = 0;
  let focused = 0;
  const highlights = [];
  const groups = layers.map(entry => {
    const layer = obj(entry);
    if (layer.mapped)
      mapped++;
    if (layer.focused)
      focused++;
    const margin = obj(layer.margin);
    const layerName = enumLabel(tr, "diag-layer", layer.layer);
    const interactivity = enumLabel(tr, "diag-keyboard-interactivity", layer.keyboard_interactivity);
    highlights.push({
      text: tr("studioAccess.diag-layer-line", {
        layer: layerName,
        namespace: dash(layer.namespace),
        output: dash(layer.output),
        state: layer.mapped ? tr("studioAccess.common-mapped", {}) : tr("studioAccess.common-unmapped", {})
      }),
      tone: layer.focused ? "success" : ""
    });
    return group(layerName + " · " + dash(layer.namespace), [
      item(tr, "f-layer", layerName),
      item(tr, "f-namespace", dash(layer.namespace)),
      item(tr, "f-output", dash(layer.output)),
      item(tr, "f-mapped", boolText(tr, layer.mapped)),
      item(tr, "f-pid", numberText(layer.pid)),
      item(tr, "f-keyboard-interactivity", interactivity),
      item(tr, "f-focused", boolText(tr, layer.focused)),
      item(tr, "f-exclusive-zone", numberText(layer.exclusive_zone)),
      item(tr, "f-anchor", listText(layer.anchor)),
      item(tr, "f-margin", tr("studioAccess.diag-margin", {
        top: numberText(margin.top),
        right: numberText(margin.right),
        bottom: numberText(margin.bottom),
        left: numberText(margin.left)
      })),
      item(tr, "f-x", numberText(layer.x)),
      item(tr, "f-y", numberText(layer.y)),
      item(tr, "f-w", numberText(layer.w)),
      item(tr, "f-h", numberText(layer.h))
    ]);
  });
  return {
    summary: [
      item(tr, "f-layer-count", String(layers.length)),
      item(tr, "f-mapped-count", String(mapped)),
      item(tr, "f-focused-count", String(focused))
    ],
    highlights: highlights,
    advanced: [groupsSection(tr("studioAccess.s-layers", {}), groups)]
  };
}

function modelColor(data, tr) {
  const d = obj(data);
  const renderer = obj(d.renderer);
  const outputs = arr(d.outputs);
  const surfaces = arr(d.surfaces);
  const highlights = [];
  const outputGroups = outputs.map(entry => {
    const o = obj(entry);
    highlights.push({
      text: tr("studioAccess.diag-color-output-line", {
        name: dash(o.name),
        hdr: enumLabel(tr, "diag-hdr-mode", o.hdr_mode),
        state: onOffText(tr, o.hdr_active),
        format: dash(o.render_format),
        transfer: dash(o.transfer_function),
        primaries: dash(o.primaries)
      }),
      tone: o.hdr_requested && !o.hdr_active ? "warning" : ""
    });
    return group(dash(o.name), [
      item(tr, "f-name", dash(o.name)),
      item(tr, "f-enabled", boolText(tr, o.enabled)),
      item(tr, "f-hdr-mode", enumLabel(tr, "diag-hdr-mode", o.hdr_mode)),
      item(tr, "f-hdr-requested", boolText(tr, o.hdr_requested)),
      item(tr, "f-hdr-active", boolText(tr, o.hdr_active)),
      item(tr, "f-hdr-fallback-reason", dash(o.fallback_reason)),
      item(tr, "f-render-format", dash(o.render_format)),
      item(tr, "f-transfer-function", dash(o.transfer_function)),
      item(tr, "f-primaries", dash(o.primaries)),
      item(tr, "f-sdr-white", numberText(o.sdr_white)),
      item(tr, "f-sdr-transfer", dash(o.sdr_transfer)),
      item(tr, "f-color-profile", dash(o.color_profile)),
      item(tr, "f-color-profile-resolved", dash(o.color_profile_resolved)),
      item(tr, "f-sdr-gamut", dash(o.sdr_gamut)),
      item(tr, "f-sdr-gamut-staged", boolText(tr, o.sdr_gamut_staged)),
      item(tr, "f-vcgt-staged", boolText(tr, o.vcgt_staged)),
      item(tr, "f-bit-depth", numberText(o.bit_depth)),
      item(tr, "f-bit-depth-active", boolText(tr, o.bit_depth_active)),
      item(tr, "f-bit-depth-fallback-reason", dash(o.bit_depth_fallback_reason)),
      item(tr, "f-supported-transfer-functions", listText(o.supported_transfer_functions)),
      item(tr, "f-supported-primaries", listText(o.supported_primaries)),
      item(tr, "f-max-cll", numberText(o.max_cll)),
      item(tr, "f-max-fall", numberText(o.max_fall)),
      item(tr, "f-panel-primaries", primariesText(o.panel_primaries)),
      item(tr, "f-panel-transfer", dash(o.panel_transfer)),
      item(tr, "f-mastering-primaries", primariesText(o.mastering_display_primaries)),
      item(tr, "f-mastering-luminance", luminanceText(o.mastering_luminance))
    ]);
  });
  const surfaceGroups = surfaces.map(entry => {
    const s = obj(entry);
    highlights.push({
      text: tr("studioAccess.diag-color-surface-line", {
        title: dash(s.title) || dash(s.id),
        app: dash(s.app_id),
        transfer: dash(s.transfer_function),
        primaries: dash(s.primaries)
      })
    });
    return group(dash(s.title) || dash(s.id), [
      item(tr, "f-id", dash(s.id)),
      item(tr, "f-app-id", dash(s.app_id)),
      item(tr, "f-title", dash(s.title)),
      item(tr, "f-transfer-function", dash(s.transfer_function)),
      item(tr, "f-primaries", dash(s.primaries)),
      item(tr, "f-max-cll", numberText(s.max_cll)),
      item(tr, "f-max-fall", numberText(s.max_fall)),
      item(tr, "f-mastering-primaries", primariesText(s.mastering_display_primaries)),
      item(tr, "f-mastering-luminance", luminanceText(s.mastering_luminance))
    ]);
  });
  return {
    summary: [
      item(tr, "f-color-manager", boolText(tr, d.color_manager)),
      item(tr, "f-renderer-input-color-transform", boolText(tr, renderer.input_color_transform)),
      item(tr, "f-renderer-output-color-transform", boolText(tr, renderer.output_color_transform)),
      item(tr, "f-renderer-timeline", boolText(tr, renderer.timeline)),
      item(tr, "f-output-count", String(outputs.length)),
      item(tr, "f-surface-count", String(surfaces.length))
    ],
    highlights: highlights,
    advanced: [
      section(tr("studioAccess.s-color-engine", {}), [
        item(tr, "f-color-manager", boolText(tr, d.color_manager)),
        item(tr, "f-renderer-input-color-transform", boolText(tr, renderer.input_color_transform)),
        item(tr, "f-renderer-output-color-transform", boolText(tr, renderer.output_color_transform)),
        item(tr, "f-renderer-timeline", boolText(tr, renderer.timeline))
      ]),
      groupsSection(tr("studioAccess.s-outputs", {}), outputGroups),
      groupsSection(tr("studioAccess.s-surfaces", {}), surfaceGroups)
    ]
  };
}

function presentationText(tr, output) {
  const presented = obj(output).last_presentation_presented;
  const vsync = obj(output).last_presentation_vsync;
  if (presented === false)
    return tr("studioAccess.diag-presentation-not-presented", {});
  if (vsync === true)
    return tr("studioAccess.diag-presentation-vsync", {});
  if (vsync === false)
    return tr("studioAccess.diag-presentation-async", {});
  return tr("studioAccess.common-unknown", {});
}

function tearingRuleText(tr, value) {
  if (value === true)
    return tr("studioAccess.diag-rule-force", {});
  if (value === false)
    return tr("studioAccess.diag-rule-deny", {});
  return tr("studioAccess.diag-rule-inherit", {});
}

function modelTearing(data, tr) {
  const d = obj(data);
  const outputs = arr(d.outputs);
  const surfaces = arr(d.surfaces);
  const highlights = [];
  const outputGroups = outputs.map(entry => {
    const o = obj(entry);
    highlights.push({
      text: tr("studioAccess.diag-tearing-output-line", {
        name: dash(o.name),
        allowed: boolText(tr, o.allowed),
        requested: boolText(tr, o.requested),
        commit: o.last_commit_tearing ? tr("studioAccess.diag-tearing-async", {}) : tr("studioAccess.diag-tearing-regular", {}),
        presentation: presentationText(tr, o)
      }),
      tone: o.requested && o.fallback_reason ? "warning" : ""
    });
    return group(dash(o.name), [
      item(tr, "f-name", dash(o.name)),
      item(tr, "f-tearing-allowed", boolText(tr, o.allowed)),
      item(tr, "f-tearing-requested", boolText(tr, o.requested)),
      item(tr, "f-last-commit", o.last_commit_tearing ? tr("studioAccess.diag-tearing-async", {}) : tr("studioAccess.diag-tearing-regular", {})),
      item(tr, "f-hdr-fallback-reason", dash(o.fallback_reason)),
      item(tr, "f-last-presentation", presentationText(tr, o)),
      item(tr, "f-last-presentation-flags", dash(o.last_presentation_flags)),
      item(tr, "f-last-presentation-presented", boolText(tr, o.last_presentation_presented)),
      item(tr, "f-last-presentation-vsync", o.last_presentation_vsync === true ? tr("studioAccess.diag-presentation-vsync", {}) : o.last_presentation_vsync === false ? tr("studioAccess.diag-presentation-async", {}) : tr("studioAccess.common-unknown", {}))
    ]);
  });
  const surfaceGroups = surfaces.map(entry => {
    const s = obj(entry);
    highlights.push({
      text: tr("studioAccess.diag-tearing-surface-line", {
        title: dash(s.title) || dash(s.id),
        app: dash(s.app_id),
        output: dash(s.output),
        hint: enumLabel(tr, "diag-hint", s.hint),
        eligible: boolText(tr, s.eligible)
      })
    });
    return group(dash(s.title) || dash(s.id), [
      item(tr, "f-id", dash(s.id)),
      item(tr, "f-app-id", dash(s.app_id)),
      item(tr, "f-title", dash(s.title)),
      item(tr, "f-output", dash(s.output)),
      item(tr, "f-hint", enumLabel(tr, "diag-hint", s.hint)),
      item(tr, "f-fullscreen", boolText(tr, s.fullscreen)),
      item(tr, "f-eligible", boolText(tr, s.eligible)),
      item(tr, "f-rule-override", tearingRuleText(tr, s.rule_override))
    ]);
  });
  return {
    summary: [
      item(tr, "f-tearing-protocol", boolText(tr, d.protocol)),
      item(tr, "f-output-count", String(outputs.length)),
      item(tr, "f-surface-count", String(surfaces.length))
    ],
    highlights: highlights,
    advanced: [
      section(tr("studioAccess.s-tearing-engine", {}), [item(tr, "f-tearing-protocol", boolText(tr, d.protocol))]),
      groupsSection(tr("studioAccess.s-outputs", {}), outputGroups),
      groupsSection(tr("studioAccess.s-surfaces", {}), surfaceGroups)
    ]
  };
}

function modelEffects(data, tr) {
  const d = obj(data);
  const presets = arr(d.presets);
  const pools = arr(d.pools);
  const owners = arr(d.owners);
  const cursor = obj(d.cursor);
  const highlights = [];
  const presetGroups = presets.map(entry => {
    const preset = obj(entry);
    highlights.push({
      text: tr("studioAccess.diag-effect-preset-line", {
        name: dash(preset.name),
        kind: enumLabel(tr, "diag-effect-kind", preset.kind),
        state: enumLabel(tr, "diag-effect-state", preset.state)
      }),
      tone: preset.state === "failed" ? "error" : preset.state === "compiled" ? "success" : preset.state === "inert" ? "warning" : ""
    });
    return group(dash(preset.name), [
      item(tr, "f-name", dash(preset.name)),
      item(tr, "f-preset-kind", enumLabel(tr, "diag-effect-kind", preset.kind)),
      item(tr, "f-preset-state", enumLabel(tr, "diag-effect-state", preset.state)),
      item(tr, "f-overlay", Object.prototype.hasOwnProperty.call(preset, "overlay") ? dash(preset.overlay) : tr("studioAccess.common-not-applicable", {}))
    ]);
  });
  const poolGroups = pools.map(entry => {
    const pool = obj(entry);
    const members = arr(pool.members);
    const memberText = members.length
      ? members.map(member => dash(obj(member).name) + " (" + tr("studioAccess.diag-held-count", { n: numberText(obj(member).held) }) + ")").join(", ")
      : "—";
    highlights.push({
      text: tr("studioAccess.diag-effect-pool-line", {
        name: dash(pool.name),
        kind: enumLabel(tr, "diag-effect-kind", pool.kind),
        policy: dash(pool.policy),
        count: String(members.length)
      })
    });
    return group(dash(pool.name), [
      item(tr, "f-name", dash(pool.name)),
      item(tr, "f-pool-kind", enumLabel(tr, "diag-effect-kind", pool.kind)),
      item(tr, "f-pool-policy", dash(pool.policy)),
      item(tr, "f-members", memberText)
    ]);
  });
  const ownerGroups = owners.map(entry => {
    const owner = obj(entry);
    const slots = obj(owner.slots);
    const label = owner.type === "window"
      ? tr("studioAccess.diag-owner-window", { id: dash(owner.id), app: dash(owner.app_id) })
      : tr("studioAccess.diag-owner-output", { name: dash(owner.name) });
    const items = [item(tr, "f-owner-type", dash(owner.type))];
    if (owner.type === "window") {
      items.push(item(tr, "f-owner-id", dash(owner.id)));
      items.push(item(tr, "f-app-id", dash(owner.app_id)));
    } else {
      items.push(item(tr, "f-name", dash(owner.name)));
    }
    for (const key of Object.keys(slots)) {
      const slotLabel = enumLabel(tr, "diag-slot", key);
      items.push(rawItem(slotLabel, slotText(tr, slots[key])));
    }
    if (Object.keys(slots).length === 0)
      items.push(item(tr, "f-owner-slots", "—"));
    return group(label, items);
  });
  return {
    summary: [
      item(tr, "f-presets", String(presets.length)),
      item(tr, "f-pools", String(pools.length)),
      item(tr, "f-owners", String(owners.length)),
      item(tr, "f-cursor-effect", slotText(tr, cursor))
    ],
    highlights: highlights,
    advanced: [
      groupsSection(tr("studioAccess.s-presets", {}), presetGroups),
      groupsSection(tr("studioAccess.s-pools", {}), poolGroups),
      section(tr("studioAccess.s-cursor", {}), [
        item(tr, "f-effect-name", dash(cursor.name)),
        item(tr, "f-effect-pool", dash(cursor.pool)),
        item(tr, "f-effect-source", enumLabel(tr, "diag-source", cursor.source)),
        item(tr, "f-effect-suppressed", boolText(tr, cursor.suppressed)),
        item(tr, "f-effect-overlay", Object.prototype.hasOwnProperty.call(cursor, "overlay") ? dash(cursor.overlay) : tr("studioAccess.common-not-applicable", {}))
      ]),
      groupsSection(tr("studioAccess.s-owners", {}), ownerGroups)
    ]
  };
}

function model(key, data, tr) {
  switch (key) {
  case "version":
    return modelVersion(data, tr);
  case "config-validate":
    return modelConfigValidate(data, tr);
  case "outputs":
    return modelOutputs(data, tr);
  case "keyboard-layouts":
    return modelKeyboardLayouts(data, tr);
  case "workspaces":
    return modelWorkspaces(data, tr);
  case "windows":
    return modelWindows(data, tr);
  case "layers":
    return modelLayers(data, tr);
  case "color":
    return modelColor(data, tr);
  case "tearing":
    return modelTearing(data, tr);
  case "effects":
    return modelEffects(data, tr);
  default:
    return { summary: [], highlights: [], advanced: [] };
  }
}
