.pragma library

.import "UmbrielPadLogic.js" as PadLogic
.import "Chords.js" as Chords

// Bridges the Shortcuts Studio profile rows (the editable draft) with the
// scratchpad page diagnostics and legacy keybind action helpers.

function clone(value) {
  return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
}

function rowTarget(row) {
  if (!row || typeof row !== "object" || row.type !== "umbriel")
    return null;
  if (typeof row.action !== "string" || row.action === "")
    return null;
  return PadLogic.targetForAction(row.action);
}

function normalizedChord(row) {
  if (!row || typeof row !== "object")
    return "";
  return Chords.normalize(row.chord);
}

function bindingKey(row, chord) {
  const submap = typeof row.submap === "string" ? row.submap : "";
  return submap !== "" ? "submap[" + submap + "]," + chord : chord;
}

// Builds the legacy keybinds map shape expected by PadLogic.analyzePads from
// the scratchpad-targeting profile rows. Each entry is a plain {action} value
// so the page treats these bindings as managed (editable) profile rows.
function rowsToKeybinds(rows) {
  const map = {};
  if (!Array.isArray(rows))
    return map;
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (!rowTarget(row))
      continue;
    const chord = normalizedChord(row);
    if (chord === "")
      continue;
    map[bindingKey(row, chord)] = { "action": row.action };
  }
  return map;
}

function padRows(rows, padName, command) {
  const result = [];
  if (!Array.isArray(rows) || typeof padName !== "string" || padName === "")
    return result;
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    const target = rowTarget(row);
    if (!target || target.pad !== padName)
      continue;
    if (command && target.command !== command)
      continue;
    result.push(row);
  }
  return result;
}

function hasPadReference(rows, padName) {
  return padRows(rows, padName, "").length > 0;
}

function slug(value) {
  const text = String(value ?? "").toLowerCase();
  let out = "";
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if ((ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") || ch === "_" || ch === "-")
      out += ch;
    else
      out += "-";
  }
  out = out.replace(/-+/g, "-").replace(/^-+|-+$/g, "");
  return out || "pad";
}

function uniqueId(rows, base) {
  const used = {};
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (row && typeof row.id === "string")
      used[row.id] = true;
  }
  let id = base;
  let suffix = 2;
  while (used[id]) {
    id = base + "-" + suffix;
    suffix++;
  }
  return id;
}

function findRowById(rows, id) {
  if (!id)
    return null;
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (row && row.id === id)
      return row;
  }
  return null;
}

// Assigns one chord to the scratchpad toggle/move action. Existing rows that
// already target the same pad and command are reused (metadata preserved) and
// any duplicates are disabled with an empty chord. A new custom row is added
// when the pad has no binding yet. Conflicts are validated with Chords.conflicts.
function assignShortcut(rows, padName, kind, rawChord, label) {
  const command = PadLogic.commandForKind(kind);
  if (!command)
    return { "ok": false, "error": "invalid-kind" };
  const normalized = Chords.normalize(rawChord);
  if (normalized === "")
    return { "ok": false, "error": "invalid-chord" };
  const source = Array.isArray(rows) ? rows : [];
  const next = source.map(row => row && typeof row === "object" ? clone(row) : row);

  const targetIndexes = [];
  for (let i = 0; i < next.length; i++) {
    const row = next[i];
    const target = rowTarget(row);
    if (target && target.pad === padName && target.command === command)
      targetIndexes.push(i);
  }

  let primaryIndex = -1;
  for (let i = 0; i < targetIndexes.length; i++) {
    const row = next[targetIndexes[i]];
    if (normalizedChord(row) !== "" && row.enabled === true) {
      primaryIndex = targetIndexes[i];
      break;
    }
  }
  if (primaryIndex === -1) {
    for (let i = 0; i < targetIndexes.length; i++) {
      const row = next[targetIndexes[i]];
      if (normalizedChord(row) !== "") {
        primaryIndex = targetIndexes[i];
        break;
      }
    }
  }
  if (primaryIndex === -1 && targetIndexes.length > 0)
    primaryIndex = targetIndexes[0];

  let assignedId = "";
  if (primaryIndex >= 0) {
    const row = next[primaryIndex];
    if (row.release && !Chords.releaseAllowedForChord(row.release, normalized))
      return { "ok": false, "error": "invalid-chord" };
    row.chord = normalized;
    row.enabled = true;
    assignedId = typeof row.id === "string" ? row.id : "";
  } else {
    assignedId = uniqueId(next, "custom.scratchpad." + kind + "." + slug(padName));
    const created = {
      "id": assignedId,
      "label": typeof label === "string" && label !== "" ? label : padName,
      "category": "Umbriel",
      "chord": normalized,
      "type": "umbriel",
      "action": PadLogic.formatPadAction(command, padName),
      "enabled": true,
      "source": "custom",
      "custom": true,
      "favorite": false,
      "repeat": false,
      "release": "",
      "submap": "",
      "allow_when_locked": false,
      "allow_when_inhibited": false,
      "cooldown_ms": 0,
      "compact": false
    };
    next.push(created);
  }

  for (let i = 0; i < targetIndexes.length; i++) {
    const index = targetIndexes[i];
    if (index === primaryIndex)
      continue;
    const row = next[index];
    row.chord = "";
    row.enabled = false;
  }

  if (assignedId !== "") {
    const conflictMap = Chords.conflicts(next);
    const conflictId = conflictMap[assignedId];
    if (conflictId) {
      return {
        "ok": false,
        "error": "conflict",
        "conflict": findRowById(next, conflictId),
        "conflictId": conflictId
      };
    }
  }

  return {
    "ok": true,
    "rows": next,
    "chord": normalized,
    "id": assignedId,
    "previous": targetIndexes.map(index => source[index] ? source[index].chord : "")
  };
}

// Clears matching scratchpad bindings by disabling the rows and emptying their
// chords, preserving every other field and the row id.
function clearShortcut(rows, padName, kind) {
  const command = PadLogic.commandForKind(kind);
  if (!command)
    return { "rows": Array.isArray(rows) ? rows : [], "removed": 0 };
  const source = Array.isArray(rows) ? rows : [];
  const targets = padRows(source, padName, command);
  if (targets.length === 0)
    return { "rows": source, "removed": 0 };
  const next = source.map(row => row && typeof row === "object" ? clone(row) : row);
  let removed = 0;
  for (let i = 0; i < next.length; i++) {
    const row = next[i];
    const target = rowTarget(row);
    if (!target || target.pad !== padName || target.command !== command)
      continue;
    if (row.chord === "" && row.enabled === false)
      continue;
    row.chord = "";
    row.enabled = false;
    removed++;
  }
  return { "rows": removed > 0 ? next : source, "removed": removed };
}
