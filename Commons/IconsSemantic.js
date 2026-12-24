.pragma library

// Pure semantic resolution shared by Commons/Icons.qml and its tests.
// The canonical name is the Tabler/Hydra semantic key after alias resolution.
// Hugeicons Free is the primary monochrome family; null or absent entries are
// explicit Tabler fallbacks for symbols without a curated Hugeicons equivalent.

function canonicalName(iconName, aliases) {
  if (iconName === undefined || iconName === null)
    return "";
  var name = String(iconName);
  if (name === "")
    return "";
  if (aliases && aliases[name] !== undefined)
    return String(aliases[name]);
  return name;
}

function resolve(iconName, aliases, hugeicons, tablerIcons) {
  var name = canonicalName(iconName, aliases);
  if (name === "")
    return { "kind": "missing", "name": "", "icon": "", "glyph": undefined };

  var mapped = hugeicons ? hugeicons[name] : undefined;
  if (typeof mapped === "string" && mapped !== "")
    return { "kind": "hugeicons", "name": mapped, "icon": name, "glyph": undefined };

  var glyph = tablerIcons ? tablerIcons[name] : undefined;
  if (glyph !== undefined)
    return { "kind": "tabler", "name": name, "icon": name, "glyph": glyph };

  return { "kind": "missing", "name": name, "icon": name, "glyph": undefined };
}

function hugeiconName(iconName, aliases, hugeicons, tablerIcons) {
  var result = resolve(iconName, aliases, hugeicons, tablerIcons);
  return result.kind === "hugeicons" ? result.name : "";
}

function tablerGlyph(iconName, aliases, tablerIcons) {
  var name = canonicalName(iconName, aliases);
  return name === "" || !tablerIcons ? undefined : tablerIcons[name];
}

function hasHugeicon(iconName, aliases, hugeicons) {
  var name = canonicalName(iconName, aliases);
  return name !== "" && hugeicons !== undefined && typeof hugeicons[name] === "string" && hugeicons[name] !== "";
}
