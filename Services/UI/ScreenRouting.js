.pragma library

// Pure screen-routing policy helpers shared by PanelService and the routing UI.
// Multi-screen components reuse the existing monitor lists stored in settings;
// single-screen panels keep a policy ("pointer" | "primary" | "output") and the
// chosen output name. Every resolver falls back to a connected screen so an
// unplugged output never leaves a component without a destination.

var SINGLE_POLICIES = ["pointer", "primary", "output"]

var PANEL_COMPONENTS = {
  "launcherPanel": "launcher",
  "controlCenterPanel": "controlCenter",
  "settingsPanel": "settings",
  "sessionMenuPanel": "panels",
  "wallpaperPanel": "panels",
  "notificationHistoryPanel": "panels",
  "clockPanel": "panels",
  "batteryPanel": "panels",
  "mediaPlayerPanel": "panels",
  "brightnessPanel": "panels",
  "networkPanel": "panels",
  "bluetoothPanel": "panels",
  "obsControlPanel": "panels",
  "systemStatsPanel": "panels",
  "tamagotchiPanel": "panels",
  "usbDriveManagerPanel": "panels",
  "screenSharePanel": "panels",
  "screenSharePrivacyPanel": "panels",
  "screenToolkitPanel": "panels",
  "changelogPanel": "panels"
}

function toNameList(value) {
  var list = [];
  if (!value || value.length === undefined)
    return list;
  for (var i = 0; i < value.length; i++) {
    var name = value[i] === undefined || value[i] === null ? "" : String(value[i]);
    if (name !== "" && list.indexOf(name) < 0)
      list.push(name);
  }
  return list;
}

function connectedNames(screens) {
  var names = [];
  if (!screens || screens.length === undefined)
    return names;
  for (var i = 0; i < screens.length; i++) {
    var screen = screens[i];
    if (!screen || !screen.name)
      continue;
    var name = String(screen.name);
    if (names.indexOf(name) < 0)
      names.push(name);
  }
  return names;
}

// Hydra's primary screen is the one at the layout origin (0, 0).
function primaryScreen(screens) {
  if (!screens || screens.length === undefined)
    return null;
  var first = null;
  for (var i = 0; i < screens.length; i++) {
    var screen = screens[i];
    if (!screen || !screen.name)
      continue;
    if (!first)
      first = screen;
    if (screen.x === 0 && screen.y === 0)
      return screen;
  }
  return first;
}

function primaryScreenName(screens) {
  var primary = primaryScreen(screens);
  return primary && primary.name ? String(primary.name) : "";
}

function normalizeSingle(entry) {
  var source = entry || {};
  var rawPolicy = source.policy === undefined || source.policy === null ? "" : String(source.policy);
  var policy = SINGLE_POLICIES.indexOf(rawPolicy) >= 0 ? rawPolicy : "pointer";
  var output = source.output === undefined || source.output === null ? "" : String(source.output);
  return {
    "policy": policy,
    "output": output
  };
}

function monitorSelection(selected, connected) {
  var list = toNameList(selected);
  var names = toNameList(connected);
  var connectedSelected = [];
  var disconnectedSelected = [];
  for (var i = 0; i < list.length; i++) {
    if (names.indexOf(list[i]) >= 0)
      connectedSelected.push(list[i]);
    else
      disconnectedSelected.push(list[i]);
  }
  var all = list.length === 0;
  var fallbackAll = !all && connectedSelected.length === 0;
  return {
    "all": all,
    "connected": connectedSelected,
    "disconnected": disconnectedSelected,
    "fallbackAll": fallbackAll,
    "effective": all || fallbackAll ? names : connectedSelected.slice()
  };
}

function visibleOnMonitors(selected, screenName, connected) {
  var selection = monitorSelection(selected, connected);
  if (selection.all || selection.fallbackAll)
    return true;
  return selection.connected.indexOf(String(screenName || "")) >= 0;
}

function firstConnected(preferred, alternate, fallback, connected) {
  if (preferred !== "" && connected.indexOf(preferred) >= 0)
    return preferred;
  if (alternate !== "" && connected.indexOf(alternate) >= 0)
    return alternate;
  return connected.length > 0 ? connected[0] : fallback;
}

function resolveSingleDetailed(entry, requestedName, connected, primaryName) {
  var normalized = normalizeSingle(entry);
  var names = toNameList(connected);
  var requested = String(requestedName || "");
  var primary = String(primaryName || "");
  if (requested !== "" && names.indexOf(requested) < 0)
    requested = "";
  if (primary !== "" && names.indexOf(primary) < 0)
    primary = "";
  var first = names.length > 0 ? names[0] : "";
  var target = "";
  var missing = "";
  var fallback = false;
  var policy = normalized.policy;
  var output = normalized.output;

  if (policy === "output") {
    if (output !== "" && names.indexOf(output) >= 0) {
      target = output;
    } else {
      missing = output;
      fallback = true;
      target = primary || requested || first;
    }
  } else if (policy === "primary") {
    if (primary !== "") {
      target = primary;
    } else {
      fallback = true;
      target = requested || first;
    }
  } else {
    target = requested || primary || first;
  }

  return {
    "policy": policy,
    "output": output,
    "screen": target,
    "missing": missing,
    "fallback": fallback && target !== ""
  };
}

function resolveSingle(entry, requestedName, connected, primaryName) {
  return resolveSingleDetailed(entry, requestedName, connected, primaryName).screen;
}

function componentKeyForPanel(panelName) {
  if (!panelName)
    return "";
  return PANEL_COMPONENTS[String(panelName)] || "";
}
