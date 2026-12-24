pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Widgets
import "../../Modules/Panels/Settings/Tabs/Umbriel/Chords.js" as Chords

// Shared draft/state holder for Shortcut Studio. The backend owns validation,
// profile storage and the provisional apply watchdog; this store keeps a local
// editable copy, local undo/redo and never activates profiles on its own.
Singleton {
  id: root

  property var rows: []
  property var baseline: []
  property var original: []
  property var catalog: []
  property var ipc: ({})
  property var actions: []
  property var profiles: []
  property string active: ""
  property string profileName: ""
  property string name: ""
  property string profileId: ""
  property string revision: ""
  property bool sourceChanged: false
  property var history: []
  property string pending: ""
  property int remaining: 0
  property bool live: false
  property string mod: "Alt"
  property var warnings: []
  property var preview: []
  property string message: ""
  property bool busy: false
  property bool loaded: false
  property string error: ""

  property var _undoStack: []
  property var _redoStack: []
  property var _lastSnapshot: null
  property bool _restoring: false
  property bool _tracking: false
  property bool _isNewDraft: false
  property bool _draftOpen: false
  property bool _probeActive: false
  property int _probeFailures: 0
  property double _pendingDeadline: 0
  property string _currentOp: ""
  property int _idSeq: 1

  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_shortcut_studio.py"
  readonly property bool hasDraft: root._draftOpen || root.active !== ""
  readonly property bool editable: root.loaded && !root.busy && root.pending === "" && root.hasDraft
  readonly property var conflicts: {
    const enabledRows = [];
    for (const row of root.rows || []) {
      if (!row || row.enabled === false)
        continue;
      if (!Chords.normalize(row.chord || ""))
        continue;
      enabledRows.push(row);
    }
    return Chords.conflicts(enabledRows, root.mod);
  }
  readonly property bool hasConflicts: Object.keys(root.conflicts).length > 0
  readonly property bool canUndo: root.editable && root._undoStack.length > 0
  readonly property bool canRedo: root.editable && root._redoStack.length > 0
  readonly property bool dirty: {
    if (!root.loaded)
      return false;
    if (root._isNewDraft)
      return true;
    if (root.profileId !== root.active)
      return true;
    if (root.name !== root.profileName)
      return true;
    return root._canonical(root.rows) !== root._canonical(root.baseline);
  }
  readonly property int changedCount: {
    if (!root.loaded)
      return 0;
    const base = {};
    for (const row of root.baseline)
      base[root._rowId(row)] = root._canonical(row);
    const seen = {};
    let count = 0;
    for (const row of root.rows) {
      const id = root._rowId(row);
      seen[id] = true;
      if (!Object.prototype.hasOwnProperty.call(base, id) || base[id] !== root._canonical(row))
        count++;
    }
    for (const id of Object.keys(base)) {
      if (!seen[id])
        count++;
    }
    return count;
  }

  signal previewReady(var items)

  onRowsChanged: root._recordChange()
  onNameChanged: root._recordChange()
  onProfileIdChanged: root._recordChange()

  function _clone(value) {
    if (value === undefined)
      return undefined;
    return JSON.parse(JSON.stringify(value));
  }

  function _canonical(value) {
    if (Array.isArray(value)) {
      const items = [];
      for (let i = 0; i < value.length; i++)
        items.push(root._canonical(value[i]));
      return "[" + items.join(",") + "]";
    }
    if (value !== null && typeof value === "object") {
      const keys = Object.keys(value).sort();
      const parts = [];
      for (const key of keys)
        parts.push(JSON.stringify(key) + ":" + root._canonical(value[key]));
      return "{" + parts.join(",") + "}";
    }
    const encoded = JSON.stringify(value === undefined ? null : value);
    return encoded === undefined ? "null" : encoded;
  }

  function _rowId(row) {
    if (!row || row.id === undefined || row.id === null)
      return "";
    return String(row.id);
  }

  function _snapshot() {
    return {
      "rows": root._clone(root.rows),
      "name": root.name,
      "profileId": root.profileId,
      "isNew": root._isNewDraft
    };
  }

  function _snapshotKey(snapshot) {
    return root._canonical({
                             "rows": snapshot ? snapshot.rows : [],
                             "name": snapshot ? snapshot.name : "",
                             "profileId": snapshot ? snapshot.profileId : "",
                             "isNew": snapshot ? snapshot.isNew === true : false
                           });
  }

  function _resetHistory() {
    root._undoStack = [];
    root._redoStack = [];
    root._lastSnapshot = root._snapshot();
    root._tracking = true;
  }

  function _recordChange() {
    if (root._restoring || !root._tracking || !root.loaded || root._lastSnapshot === null)
      return;
    const next = root._snapshot();
    if (root._snapshotKey(next) === root._snapshotKey(root._lastSnapshot))
      return;
    const stack = root._undoStack.slice();
    stack.push(root._lastSnapshot);
    if (stack.length > 100)
      stack.shift();
    root._undoStack = stack;
    root._redoStack = [];
    root._lastSnapshot = next;
  }

  function _nextId(list) {
    const used = {};
    const scan = candidate => {
      const id = root._rowId(candidate);
      if (id !== "")
        used[id] = true;
    };
    for (const row of list || [])
      scan(row);
    for (const row of root.baseline || [])
      scan(row);
    for (const row of root.catalog || [])
      scan(row);
    let index = root._idSeq;
    while (used["custom." + index])
      index++;
    root._idSeq = index + 1;
    return "custom." + index;
  }

  function _prepareRow(input, id, existing) {
    const row = existing
      ? root._clone(existing)
      : {
          "id": id,
          "label": "",
          "category": "",
          "chord": "",
          "type": "command",
          "action": "",
          "enabled": false,
          "source": "",
          "custom": false,
          "favorite": false,
          "repeat": false,
          "release": "",
          "submap": "",
          "allow_when_locked": false,
          "allow_when_inhibited": false,
          "cooldown_ms": 0,
          "compact": false
        };
    const patch = input && typeof input === "object" ? root._clone(input) : {};
    for (const key of Object.keys(patch)) {
      if (key !== "id")
        row[key] = patch[key];
    }
    row.id = id;
    if (typeof row.label !== "string")
      row.label = "";
    if (typeof row.category !== "string")
      row.category = "";
    if (typeof row.action !== "string")
      row.action = "";
    if (typeof row.source !== "string")
      row.source = "";
    if (typeof row.release !== "string")
      row.release = "";
    if (typeof row.submap !== "string")
      row.submap = "";
    if (row.type !== "hydra" && row.type !== "umbriel" && row.type !== "command")
      row.type = "command";
    row.chord = typeof row.chord === "string" ? row.chord.trim() : "";
    if (row.chord !== "") {
      const normalized = Chords.normalize(row.chord);
      if (normalized !== "")
        row.chord = normalized;
    }
    if (row.chord === "") {
      row.enabled = false;
    } else if (typeof row.enabled !== "boolean") {
      row.enabled = true;
    }
    if (typeof row.enabled !== "boolean")
      row.enabled = false;
    for (const field of ["custom", "favorite", "repeat", "allow_when_locked",
                         "allow_when_inhibited", "compact"]) {
      if (typeof row[field] !== "boolean")
        row[field] = false;
    }
    const cooldown = Number(row.cooldown_ms);
    row.cooldown_ms = Number.isFinite(cooldown) ? Math.max(0, Math.floor(cooldown)) : 0;
    return row;
  }

  function init() {
    if (root.loaded || root.busy)
      return;
    root.request("resume", {});
  }

  function request(op, args) {
    if (root.busy)
      return false;
    const operation = String(op === undefined || op === null ? "" : op).trim();
    if (operation === "")
      return false;
    if (operation === "apply" || operation === "confirm" || operation === "rollback") {
      root._probeFailures = 0;
      root._probeActive = false;
    }
    const payload = { "op": operation };
    if (args && typeof args === "object" && !Array.isArray(args)) {
      for (const key of Object.keys(args))
        payload[key] = root._clone(args[key]);
    }
    root._currentOp = operation;
    root.busy = true;
    root.error = "";
    root.message = "";
    rpc.payload = JSON.stringify(payload);
    rpc.stdinEnabled = true;
    rpc.running = true;
    return true;
  }

  function refresh() {
    return root.request("status", {});
  }

  function apply() {
    if (!root.editable || root.hasConflicts || !root.dirty)
      return false;
    return root.request("apply", {
                          "rows": root._clone(root.rows),
                          "name": root.name,
                          "id": root.profileId,
                          "revision": root.revision
                        });
  }

  function begin(list, draftName, draftId) {
    if (!root.loaded || root.busy || root.pending !== "")
      return false;
    const id = draftId === undefined || draftId === null ? "" : String(draftId);
    root._restoring = true;
    root.rows = Array.isArray(list) ? root._clone(list) : root._clone(root.rows);
    root.name = draftName === undefined || draftName === null ? "" : String(draftName);
    root.profileId = id;
    root._isNewDraft = id === "";
    root._draftOpen = true;
    root._restoring = false;
    root._resetHistory();
    root.error = "";
    return true;
  }

  function _partners(rows, prepared) {
    const result = [];
    if (!Array.isArray(rows) || !prepared)
      return result;
    const chord = Chords.effective(prepared.chord || "", root.mod);
    if (chord === "")
      return result;
    const scope = typeof prepared.submap === "string" ? prepared.submap : "";
    const id = root._rowId(prepared);
    for (let i = 0; i < rows.length; i++) {
      const other = rows[i];
      if (!other || other.enabled === false)
        continue;
      if (root._rowId(other) === id)
        continue;
      const otherChord = Chords.effective(other.chord || "", root.mod);
      if (otherChord === "" || otherChord !== chord)
        continue;
      const otherScope = typeof other.submap === "string" ? other.submap : "";
      if (otherScope !== scope)
        continue;
      result.push(i);
    }
    return result;
  }

  function _swapError(list, index, oldRow, prepared, conflictIndexes) {
    if (!oldRow)
      return StudioText.t("To swap, edit an existing active shortcut with a valid previous combination.", "Para trocar, edite um atalho existente ativo com uma combinação anterior válida.");
    const oldChord = typeof oldRow.chord === "string" ? oldRow.chord : "";
    const oldEffective = Chords.effective(oldChord, root.mod);
    if (oldRow.enabled === false || oldEffective === "")
      return StudioText.t("To swap, the shortcut must be active with a valid previous combination.", "Para trocar, o atalho precisa estar ativo e com uma combinação anterior válida.");
    const chord = Chords.effective(prepared.chord || "", root.mod);
    if (oldEffective === chord)
      return StudioText.t("Choose a different combination to swap.", "Escolha uma combinação diferente para trocar.");
    const oldScope = typeof oldRow.submap === "string" ? oldRow.submap : "";
    const scope = typeof prepared.submap === "string" ? prepared.submap : "";
    if (oldScope !== scope)
      return StudioText.t("Swapping is only possible within the same submap.", "A troca só é possível dentro do mesmo submapa.");
    if (conflictIndexes.length === 0)
      return StudioText.t("No other shortcut uses this combination to swap with.", "Nenhum outro atalho usa esta combinação para trocar.");
    if (conflictIndexes.length > 1)
      return StudioText.t("More than one shortcut uses this combination. Use Replace or choose another combination.", "Mais de um atalho usa esta combinação. Use Substituir ou escolha outra combinação.");
    const partnerIndex = conflictIndexes[0];
    const partner = list[partnerIndex];
    if (!partner || partner.enabled === false)
      return StudioText.t("No other shortcut uses this combination to swap with.", "Nenhum outro atalho usa esta combinação para trocar.");
    if (!Chords.releaseAllowedForChord(String(prepared.release || ""), chord)
        || !Chords.releaseAllowedForChord(String(partner.release || ""), oldEffective))
      return StudioText.t("The swap is not possible because a release action is incompatible with the new combination.", "A troca não é possível porque uma ação ao soltar é incompatível com a nova combinação.");
    const swapped = Chords.normalize(oldChord);
    if (swapped === "")
      return StudioText.t("To swap, the shortcut must have a valid previous combination.", "Para trocar, o atalho precisa ter uma combinação anterior válida.");
    const oldPrepared = { "id": root._rowId(prepared), "chord": oldChord, "submap": oldScope };
    const holders = root._partners(list, oldPrepared).filter(candidate => candidate !== index && candidate !== partnerIndex);
    if (holders.length > 0)
      return StudioText.t("Swapping would create another shortcut conflict. Use Replace or choose another combination.", "A troca criaria outro conflito de atalhos. Use Substituir ou escolha outra combinação.");
    return "";
  }

  function canSwap(row) {
    if (!row || typeof row !== "object" || !Array.isArray(root.rows))
      return false;
    const id = root._rowId(row);
    if (id === "")
      return false;
    let index = -1;
    for (let i = 0; i < root.rows.length; i++) {
      if (root._rowId(root.rows[i]) === id) {
        index = i;
        break;
      }
    }
    if (index < 0)
      return false;
    const oldRow = root.rows[index];
    const prepared = root._prepareRow(row, id, oldRow);
    const chord = Chords.effective(prepared.chord || "", root.mod);
    if (chord === "" || prepared.enabled !== true)
      return false;
    const conflictIndexes = root._partners(root.rows, prepared);
    return root._swapError(root.rows, index, oldRow, prepared, conflictIndexes) === "";
  }

  function update(row, resolution) {
    if (!root.editable || !row || typeof row !== "object")
      return false;
    const updated = root._clone(root.rows);
    let id = root._rowId(row);
    if (id === "")
      id = root._nextId(updated);
    let index = -1;
    for (let i = 0; i < updated.length; i++) {
      if (root._rowId(updated[i]) === id) {
        index = i;
        break;
      }
    }
    const oldRow = index >= 0 ? updated[index] : null;
    const oldChord = oldRow && typeof oldRow.chord === "string" ? oldRow.chord : "";
    const prepared = root._prepareRow(row, id, oldRow);
    const chord = Chords.effective(prepared.chord || "", root.mod);
    const mode = resolution === "replace" || resolution === "swap" ? resolution : "";
    if (mode !== "" && (chord === "" || prepared.enabled !== true || prepared.action.trim() === "")) {
      root.error = StudioText.t("Choose a valid combination and action to resolve the conflict.", "Escolha uma combinação e uma ação válidas para resolver o conflito.");
      return false;
    }
    const preparedIndex = index >= 0 ? index : updated.length;
    if (index >= 0)
      updated[index] = prepared;
    else
      updated.push(prepared);
    if (mode !== "") {
      const conflictIndexes = root._partners(updated, prepared);
      if (mode === "replace") {
        for (const conflictIndex of conflictIndexes)
          updated[conflictIndex].enabled = false;
      } else {
        const swapError = root._swapError(updated, preparedIndex, oldRow, prepared, conflictIndexes);
        if (swapError !== "") {
          root.error = swapError;
          return false;
        }
        const partner = updated[conflictIndexes[0]];
        partner.chord = Chords.normalize(oldChord);
        partner.enabled = oldRow.enabled !== false;
      }
    }
    root._restoring = true;
    root.rows = updated;
    root._restoring = false;
    root._recordChange();
    root.error = "";
    return true;
  }

  function remove(id) {
    if (!root.editable)
      return false;
    const target = String(id === undefined || id === null ? "" : id);
    if (target === "")
      return false;
    const current = root.rows || [];
    const next = [];
    for (const row of current) {
      if (root._rowId(row) !== target)
        next.push(root._clone(row));
    }
    if (next.length === current.length)
      return false;
    root._restoring = true;
    root.rows = next;
    root._restoring = false;
    root._recordChange();
    root.error = "";
    return true;
  }

  function setRows(list) {
    if (!root.editable || !Array.isArray(list))
      return false;
    root._restoring = true;
    root.rows = root._clone(list);
    root._restoring = false;
    root._recordChange();
    root.error = "";
    return true;
  }

  function undo() {
    if (!root.canUndo)
      return false;
    const previous = root._undoStack[root._undoStack.length - 1];
    const current = root._snapshot();
    root._restoring = true;
    root.rows = root._clone(previous.rows);
    root.name = previous.name;
    root.profileId = previous.profileId;
    root._isNewDraft = previous.isNew === true;
    root._restoring = false;
    root._undoStack = root._undoStack.slice(0, -1);
    root._redoStack = root._redoStack.concat([current]);
    root._lastSnapshot = root._snapshot();
    root.error = "";
    return true;
  }

  function redo() {
    if (!root.canRedo)
      return false;
    const next = root._redoStack[root._redoStack.length - 1];
    const current = root._snapshot();
    root._restoring = true;
    root.rows = root._clone(next.rows);
    root.name = next.name;
    root.profileId = next.profileId;
    root._isNewDraft = next.isNew === true;
    root._restoring = false;
    root._undoStack = root._undoStack.concat([current]);
    root._redoStack = root._redoStack.slice(0, -1);
    root._lastSnapshot = root._snapshot();
    root.error = "";
    return true;
  }

  function discard() {
    if (!root.loaded || root.busy)
      return false;
    root._restoring = true;
    root.rows = root._clone(root.baseline);
    root.name = root.profileName;
    root.profileId = root.active;
    root._isNewDraft = false;
    root._draftOpen = root.active !== "";
    root._restoring = false;
    root._resetHistory();
    root.error = "";
    return true;
  }

  function _applyMetadata(data) {
    if (Array.isArray(data.catalog))
      root.catalog = root._clone(data.catalog);
    if (data.ipc && typeof data.ipc === "object" && !Array.isArray(data.ipc))
      root.ipc = root._clone(data.ipc);
    if (Array.isArray(data.actions))
      root.actions = root._clone(data.actions);
    if (Array.isArray(data.profiles))
      root.profiles = root._clone(data.profiles);
    if (Array.isArray(data.original))
      root.original = root._clone(data.original);
    if (Array.isArray(data.history))
      root.history = root._clone(data.history);
    if (Array.isArray(data.warnings))
      root.warnings = data.warnings.map(item => String(item));
    if (typeof data.sourceChanged === "boolean")
      root.sourceChanged = data.sourceChanged;
    if (typeof data.live === "boolean")
      root.live = data.live;
    if (typeof data.mod === "string" && data.mod !== "")
      root.mod = data.mod;
    if (typeof data.revision === "string")
      root.revision = data.revision;
    if (typeof data.message === "string")
      root.message = data.message;
    if (Object.prototype.hasOwnProperty.call(data, "preview") && Array.isArray(data.preview))
      root.preview = root._clone(data.preview);
  }

  function _applyTransaction(data, full) {
    if (full) {
      root.pending = typeof data.pending === "string" ? data.pending : "";
      const total = Number(data.remaining);
      root.remaining = Number.isFinite(total) ? Math.max(0, Math.floor(total)) : 0;
      if (root.pending === "")
        root.remaining = 0;
      root._pendingDeadline = root.pending !== "" ? Date.now() + root.remaining * 1000 : 0;
      return;
    }
    if (Object.prototype.hasOwnProperty.call(data, "pending")) {
      root.pending = typeof data.pending === "string" ? data.pending : "";
      if (root.pending === "") {
        root.remaining = 0;
        root._pendingDeadline = 0;
      } else {
        const total = Number(data.remaining);
        if (Number.isFinite(total)) {
          root.remaining = Math.max(0, Math.floor(total));
          root._pendingDeadline = Date.now() + root.remaining * 1000;
        }
      }
      return;
    }
    if (Object.prototype.hasOwnProperty.call(data, "remaining")) {
      const total = Number(data.remaining);
      if (Number.isFinite(total)) {
        root.remaining = Math.max(0, Math.floor(total));
        if (root.pending !== "")
          root._pendingDeadline = Date.now() + root.remaining * 1000;
      }
    }
  }

  function _acceptFull(data) {
    root._restoring = true;
    root._applyMetadata(data);
    root._applyTransaction(data, true);
    const list = Array.isArray(data.rows) ? root._clone(data.rows) : [];
    root.active = typeof data.active === "string" ? data.active : root.active;
    root.profileName = typeof data.profileName === "string" ? data.profileName : root.profileName;
    root.baseline = root._clone(list);
    root.rows = root._clone(list);
    root.profileId = root.active;
    root.name = root.profileName;
    root._isNewDraft = false;
    root._draftOpen = root.active !== "";
    root._restoring = false;
    root.loaded = true;
    root.error = "";
    root._resetHistory();
  }

  function _acceptMetadata(data) {
    root._restoring = true;
    root._applyMetadata(data);
    root._applyTransaction(data, false);
    root._restoring = false;
    root.loaded = true;
    root.error = "";
  }

  function _acceptResponse(op, data) {
    const wasDirty = root.dirty;
    const previewOp = op === "import" || op === "preview" || op === "history" || op === "original";
    if (previewOp) {
      const keepRevision = root.revision;
      root._acceptMetadata(data);
      root.revision = keepRevision;
      return;
    }
    const full = op === "resume" || op === "apply" || op === "confirm"
      || op === "rollback" || op === "delete";
    if (!Array.isArray(data.rows)) {
      if (op === "confirm" || op === "rollback") {
        root._acceptMetadata(data);
        if (!root.busy)
          root.refresh();
        return;
      }
      if (full) {
        root.error = StudioText.t("Invalid Shortcut Studio response", "Resposta inválida do Shortcut Studio");
        return;
      }
      root._acceptMetadata(data);
      return;
    }
    if (full || !wasDirty) {
      root._acceptFull(data);
      return;
    }
    root._acceptMetadata(data);
  }

  function _handleProbe(op, failed) {
    if (op !== "status" || !root._probeActive)
      return;
    root._probeActive = false;
    if (failed || root.pending !== "") {
      root._probeFailures++;
      if (root._probeFailures < 5)
        rollbackProbe.restart();
    } else {
      root._probeFailures = 0;
    }
  }

  function _finishRequest(code, outText, errText) {
    const op = root._currentOp;
    root._currentOp = "";
    root.busy = false;
    if (code !== 0) {
      const detail = String(errText || "").trim();
      root.error = detail !== "" ? detail
        : StudioText.t("Shortcut Studio request failed", "Falha na requisição do Shortcut Studio");
      root._handleProbe(op, true);
      return;
    }
    let data = null;
    try {
      data = JSON.parse(String(outText || "").trim());
    } catch (e) {
      root.error = StudioText.t("Invalid Shortcut Studio response", "Resposta inválida do Shortcut Studio");
      root._handleProbe(op, true);
      return;
    }
    if (!data || typeof data !== "object" || Array.isArray(data)) {
      root.error = StudioText.t("Invalid Shortcut Studio response", "Resposta inválida do Shortcut Studio");
      root._handleProbe(op, true);
      return;
    }
    root._acceptResponse(op, data);
    const previewOp = op === "import" || op === "preview" || op === "history" || op === "original";
    if (previewOp && Array.isArray(data.preview))
      root.previewReady(root._clone(data.preview));
    root._handleProbe(op, root.error !== "");
  }

  function _scheduleProbe() {
    if (root._probeActive || root._probeFailures >= 5)
      return;
    if (!rollbackProbe.running)
      rollbackProbe.restart();
  }

  function _runProbe() {
    if (!root.loaded)
      return;
    if (root.busy) {
      rollbackProbe.restart();
      return;
    }
    root._probeActive = true;
    if (!root.refresh())
      root._probeActive = false;
  }

  Timer {
    id: countdown
    interval: 200
    repeat: true
    running: root.pending !== "" && root.remaining > 0
    onTriggered: {
      if (root._pendingDeadline <= 0)
        return;
      const left = root._pendingDeadline - Date.now();
      const seconds = Math.max(0, Math.ceil(left / 1000));
      if (seconds !== root.remaining)
        root.remaining = seconds;
      if (seconds <= 0)
        root._scheduleProbe();
    }
  }

  Timer {
    id: rollbackProbe
    interval: 300
    repeat: false
    onTriggered: root._runProbe()
  }

  Process {
    id: rpc
    command: ["python3", root.script]
    property string payload: ""
    stdinEnabled: false
    onStarted: {
      rpc.write(rpc.payload + "\n");
      rpc.stdinEnabled = false;
      rpc.payload = "";
    }
    stdout: StdioCollector { id: rpcOutput }
    stderr: StdioCollector { id: rpcError }
    onExited: code => root._finishRequest(code, rpcOutput.text, rpcError.text)
  }
}
