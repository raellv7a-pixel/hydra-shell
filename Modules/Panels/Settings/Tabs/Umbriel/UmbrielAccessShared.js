.pragma library

function clone(value) {
  return value === undefined || value === null ? value : JSON.parse(JSON.stringify(value));
}

function stripDesktop(value) {
  const text = String(value || "");
  return text.endsWith(".desktop") ? text.slice(0, -".desktop".length) : text;
}

function appInfo(appId, applications) {
  const wanted = stripDesktop(appId).toLowerCase();
  if (!wanted)
    return null;
  for (const app of applications || []) {
    if (!app || !app.id)
      continue;
    const candidate = stripDesktop(app.id).toLowerCase();
    if (candidate === wanted || String(app.id).toLowerCase() === String(appId || "").toLowerCase())
      return app;
  }
  return null;
}

function appName(appId, applications, fallback) {
  const info = appInfo(appId, applications);
  if (info && info.name)
    return info.name;
  const text = String(appId || "");
  if (text)
    return text;
  return fallback || "";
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

function errorText(text, tr) {
  const raw = cleanError(text);
  const lower = raw.toLowerCase();
  if (!raw)
    return tr("studioAccess.err-generic", {});
  if (lower.indexOf("cannot find umbriel socket") !== -1 || lower.indexOf("cannot connect to umbriel socket") !== -1)
    return tr("studioAccess.err-disconnected", {});
  if (lower.indexOf("malformed response") !== -1 || lower.indexOf("failed to send request") !== -1 || lower.indexOf("failed to create socket") !== -1)
    return tr("studioAccess.err-response", {});
  if (lower.indexOf("unable to save global shortcut revocation") !== -1)
    return tr("studioAccess.err-shortcut-revoke-save", {});
  if (lower.indexOf("unable to revoke input capture permission") !== -1)
    return tr("studioAccess.err-capture-revoke", {});
  if (lower.indexOf("no editable approved shortcuts match") !== -1)
    return tr("studioAccess.err-shortcut-edit-none", {});
  if (lower.indexOf("unable to show shortcut review") !== -1)
    return tr("studioAccess.err-shortcut-review", {});
  if (lower.indexOf("invalid shortcut chord") !== -1)
    return tr("studioAccess.err-shortcut-chord", {});
  if (lower.indexOf("global shortcuts unavailable") !== -1)
    return tr("studioAccess.err-shortcuts-unavailable", {});
  if (lower.indexOf("unable to read global shortcut state") !== -1)
    return tr("studioAccess.err-shortcuts-state", {});
  if (lower.indexOf("is not installed or not on path") !== -1)
    return tr("studioAccess.err-missing-command", {});
  return raw;
}
