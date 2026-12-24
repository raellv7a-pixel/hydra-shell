import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../Modules/Panels/Settings/Tabs/Umbriel/Chords.js" as Chords
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets

Item {
  id: root

  property string label: ""
  property string description: ""
  property var currentKeybinds: []
  property string defaultKeybind: ""
  property bool allowEmpty: false
  property color labelColor: HydraColor.mOnSurface
  property color descriptionColor: HydraColor.mOnSurfaceVariant
  property string settingsPath: ""
  property bool luminous: Luminous.inSettings(root)

  property int maxKeybinds: 2
  property bool requireModifierForNormalKeys: true
  signal keybindsChanged(var newKeybinds)

  implicitHeight: contentLayout.implicitHeight

  // -1 = not recording, >= 0 = re-recording at index, -2 = adding new
  property int recordingIndex: -1
  property bool hasConflict: false

  property bool _inhibiting: false
  property string _captureMode: "physical"
  property string _draftChord: ""
  property string _feedback: ""
  property bool _feedbackIsError: false

  readonly property real _pillHeight: root.luminous ? Luminous.height : Style.baseWidgetSize * 1.1 * Style.uiScaleRatio
  readonly property string _modName: {
    if (typeof ShortcutStudioStore === "undefined")
      return "Super";
    const value = String(ShortcutStudioStore.mod || "");
    return value !== "" ? value : "Super";
  }
  readonly property var _globalRows: root._readStudioRows()
  readonly property var _defaultList: root._defaultKeybinds()
  readonly property bool _isDefaultChanged: {
    const defaults = root._defaultList;
    if (!defaults || defaults.length === 0)
      return false;
    const current = root._currentList();
    if (current.length !== defaults.length)
      return true;
    for (let i = 0; i < current.length; ++i) {
      if (!root._sameChord(current[i], defaults[i]))
        return true;
    }
    return false;
  }
  readonly property string _defaultTooltip: {
    const defaults = root._defaultList;
    if (!defaults || defaults.length === 0)
      return "";
    return I18n.tr("panels.indicator.default-value", {
                     "value": defaults.join(", ")
                   });
  }

  onRecordingIndexChanged: {
    if (root.recordingIndex !== -1)
      root._beginCapture();
    else
      root._endCapture();
  }

  Component.onDestruction: {
    captureTimer.stop();
    conflictTimer.stop();
    if (root._inhibiting) {
      root._inhibiting = false;
      PanelService.isKeybindRecording = false;
    }
  }

  function _currentCount() {
    const list = root.currentKeybinds;
    return list && list.length !== undefined ? list.length : 0;
  }

  function _currentChord(index) {
    const list = root.currentKeybinds;
    if (!list || list.length === undefined || index < 0 || index >= list.length)
      return "";
    const value = list[index];
    return value === undefined || value === null ? "" : String(value);
  }

  function _hasChord(index) {
    return root._currentChord(index).trim() !== "";
  }

  function _currentList() {
    const list = root.currentKeybinds;
    const result = [];
    if (!list || list.length === undefined)
      return result;
    for (let i = 0; i < list.length; ++i) {
      const value = list[i];
      const text = value === undefined || value === null ? "" : String(value).trim();
      if (text !== "")
        result.push(text);
    }
    return result;
  }

  function _cleanList(values) {
    const result = [];
    if (!values || values.length === undefined)
      return result;
    for (let i = 0; i < values.length && result.length < root.maxKeybinds; ++i) {
      const value = values[i];
      const text = value === undefined || value === null ? "" : String(value).trim();
      if (text !== "")
        result.push(text);
    }
    return result;
  }

  function _defaultKeybinds() {
    let source = [];
    if (root.settingsPath !== "" && typeof Settings !== "undefined" && typeof Settings.getDefaultValue === "function") {
      const stored = Settings.getDefaultValue(root.settingsPath);
      if (stored && typeof stored !== "string" && stored.length !== undefined && stored.length > 0) {
        for (let i = 0; i < stored.length; ++i)
          source.push(stored[i]);
      }
    }
    if (source.length === 0 && root.defaultKeybind !== "")
      source = [root.defaultKeybind];
    const result = [];
    for (let i = 0; i < source.length && result.length < root.maxKeybinds; ++i) {
      const parsed = root._parseChord(source[i]);
      if (parsed.ok && result.indexOf(parsed.canonical) === -1)
        result.push(parsed.canonical);
    }
    return result;
  }

  function _normalizeKeyName(token) {
    const value = String(token === undefined || token === null ? "" : token).trim();
    if (value === "")
      return "";
    if (value.length === 1) {
      if (value === "+")
        return "";
      const code = value.charCodeAt(0);
      if (code > 32 && code < 127) {
        const upper = value.toUpperCase();
        if (/[A-Z0-9]/.test(upper))
          return upper;
        return value;
      }
      return "";
    }
    const low = value.toLowerCase();
    const names = {
      "esc": "Esc",
      "escape": "Esc",
      "return": "Return",
      "enter": "Enter",
      "space": "Space",
      "spacebar": "Space",
      "tab": "Tab",
      "backspace": "Backspace",
      "del": "Del",
      "delete": "Del",
      "ins": "Ins",
      "insert": "Ins",
      "home": "Home",
      "end": "End",
      "pgup": "PgUp",
      "pageup": "PgUp",
      "prior": "PgUp",
      "pgdn": "PgDn",
      "pagedown": "PgDn",
      "next": "PgDn",
      "left": "Left",
      "right": "Right",
      "up": "Up",
      "down": "Down",
      "print": "Print",
      "pause": "Pause",
      "comma": ",",
      "period": ".",
      "slash": "/",
      "backslash": "\\",
      "bracketleft": "[",
      "bracketright": "]",
      "quoteleft": "`",
      "grave": "`"
    };
    if (names[low] !== undefined)
      return names[low];
    if (/^f([1-9]|[12][0-9]|3[0-5])$/.test(low))
      return low.toUpperCase();
    return "";
  }

  function _normalizeModifier(token) {
    const low = String(token === undefined || token === null ? "" : token).trim().toLowerCase();
    if (low === "ctrl" || low === "control")
      return "Ctrl";
    if (low === "alt")
      return "Alt";
    if (low === "shift")
      return "Shift";
    if (low === "meta" || low === "mod" || low === "super" || low === "win" || low === "logo")
      return "Meta";
    return "";
  }

  function _parseChord(value) {
    const raw = String(value === undefined || value === null ? "" : value).trim();
    if (raw === "")
      return { "ok": false, "reason": "empty" };
    if (/[,\t\n\r]/.test(raw))
      return { "ok": false, "reason": "multiple" };
    const parts = raw.split("+");
    for (let i = 0; i < parts.length; ++i) {
      if (parts[i].trim() === "")
        return { "ok": false, "reason": "malformed" };
    }
    const modifiers = {};
    let key = "";
    for (let i = 0; i < parts.length; ++i) {
      const part = parts[i].trim();
      const modifier = root._normalizeModifier(part);
      if (modifier !== "") {
        if (i === parts.length - 1)
          return { "ok": false, "reason": "modifier-only" };
        modifiers[modifier] = true;
        continue;
      }
      if (key !== "")
        return { "ok": false, "reason": "multiple-keys" };
      key = root._normalizeKeyName(part);
      if (key === "")
        return { "ok": false, "reason": "unknown-key" };
    }
    if (key === "")
      return { "ok": false, "reason": "modifier-only" };
    const order = ["Ctrl", "Alt", "Shift", "Meta"];
    const mods = [];
    for (let i = 0; i < order.length; ++i) {
      if (modifiers[order[i]])
        mods.push(order[i]);
    }
    return {
      "ok": true,
      "mods": mods,
      "key": key,
      "canonical": mods.concat([key]).join("+")
    };
  }

  function _sameChord(first, second) {
    const a = root._parseChord(first);
    const b = root._parseChord(second);
    if (a.ok && b.ok)
      return a.canonical.toLowerCase() === b.canonical.toLowerCase();
    return String(first === undefined || first === null ? "" : first).trim().toLowerCase() === String(second === undefined || second === null ? "" : second).trim().toLowerCase();
  }

  function _meetsModifierRule(parsed) {
    if (!parsed || !parsed.ok)
      return false;
    if (!root.requireModifierForNormalKeys)
      return true;
    if (parsed.mods.indexOf("Ctrl") !== -1 || parsed.mods.indexOf("Alt") !== -1 || parsed.mods.indexOf("Meta") !== -1)
      return true;
    return /^F([1-9]|[12][0-9]|3[0-5])$/.test(parsed.key) || ["Up", "Down", "Left", "Right", "Home", "End", "PgUp", "PgDn", "Ins", "Del", "Backspace", "Tab", "Return", "Enter", "Esc", "Space"].indexOf(parsed.key) !== -1;
  }

  function _chordFromEvent(event) {
    const key = event.key;
    if (key === Qt.Key_Control || key === Qt.Key_Shift || key === Qt.Key_Alt || key === Qt.Key_Meta)
      return "";
    let base = Keybinds.getKeybindString(event);
    if (!base) {
      if (key >= Qt.Key_F13 && key <= Qt.Key_F35)
        base = "F" + (key - Qt.Key_F1 + 1);
      else
        return "";
    }
    const chord = (event.modifiers & Qt.MetaModifier) ? ("Meta+" + base) : base;
    const parsed = root._parseChord(chord);
    return parsed.ok ? parsed.canonical : "";
  }

  function _toStudioChord(value) {
    const parsed = root._parseChord(value);
    if (!parsed.ok)
      return "";
    const modifierOrder = ["Meta", "Ctrl", "Alt", "Shift"];
    const mods = [];
    for (let i = 0; i < modifierOrder.length; ++i) {
      if (parsed.mods.indexOf(modifierOrder[i]) !== -1)
        mods.push(modifierOrder[i] === "Meta" ? "Mod" : modifierOrder[i]);
    }
    const keyMap = {
      "Esc": "Escape",
      "Return": "Return",
      "Enter": "Return",
      "Del": "Delete",
      "Ins": "Insert",
      "PgUp": "Prior",
      "PgDn": "Next",
      "Backspace": "BackSpace",
      "Space": "Space",
      "Tab": "Tab",
      "Home": "Home",
      "End": "End",
      "Left": "Left",
      "Right": "Right",
      "Up": "Up",
      "Down": "Down",
      "Print": "Print",
      ",": "Comma",
      ".": "Period"
    };
    let key = keyMap[parsed.key] !== undefined ? keyMap[parsed.key] : parsed.key;
    if (key.length === 1)
      key = key.toUpperCase();
    return mods.concat([key]).join("+");
  }

  function _fromStudioChord(value) {
    const raw = String(value === undefined || value === null ? "" : value).trim();
    if (raw === "")
      return "";
    const parts = raw.split("+");
    const out = [];
    const keyMap = {
      "escape": "Esc",
      "esc": "Esc",
      "return": "Return",
      "enter": "Enter",
      "space": "Space",
      "spacebar": "Space",
      "tab": "Tab",
      "backspace": "Backspace",
      "delete": "Del",
      "del": "Del",
      "insert": "Ins",
      "ins": "Ins",
      "home": "Home",
      "end": "End",
      "prior": "PgUp",
      "pageup": "PgUp",
      "pgup": "PgUp",
      "next": "PgDn",
      "pagedown": "PgDn",
      "pgdn": "PgDn",
      "left": "Left",
      "right": "Right",
      "up": "Up",
      "down": "Down",
      "comma": ",",
      "period": ".",
      "print": "Print",
      "pause": "Pause"
    };
    for (let i = 0; i < parts.length; ++i) {
      const part = parts[i].trim();
      if (part === "")
        return "";
      const low = part.toLowerCase();
      const modifier = root._normalizeModifier(part);
      if (modifier !== "") {
        out.push(modifier);
      } else if (keyMap[low] !== undefined) {
        out.push(keyMap[low]);
      } else if (part.length === 1) {
        out.push(part.toUpperCase());
      } else {
        out.push(part);
      }
    }
    const parsed = root._parseChord(out.join("+"));
    return parsed.ok ? parsed.canonical : out.join("+");
  }

  function _readStudioRows() {
    if (typeof ShortcutStudioStore === "undefined")
      return [];
    const rows = ShortcutStudioStore.rows;
    if (!rows || rows.length === undefined)
      return [];
    const result = [];
    for (let i = 0; i < rows.length; ++i)
      result.push(rows[i]);
    return result;
  }

  function _studioRowLabel(row) {
    if (!row || typeof row !== "object")
      return "";
    const label = String(row.label || "").trim();
    if (label !== "")
      return label;
    const action = String(row.action || "").trim();
    if (action !== "")
      return action;
    return String(row.id || "");
  }

  function _studioConflict(localChord) {
    if (typeof ShortcutStudioStore === "undefined")
      return null;
    const target = Chords.normalize(root._toStudioChord(localChord));
    if (target === "")
      return null;
    const rows = root._readStudioRows();
    for (let i = 0; i < rows.length; ++i) {
      const row = rows[i];
      if (!row || typeof row !== "object")
        continue;
      if (row.enabled === false)
        continue;
      if (String(row.submap || "") !== "" || String(row.release || "") !== "")
        continue;
      const chord = Chords.normalize(row.chord);
      if (chord !== "" && chord === target)
        return row;
    }
    return null;
  }

  function _findConflict(chord, ignoreIndex) {
    const count = root._currentCount();
    for (let i = 0; i < count; ++i) {
      if (i === ignoreIndex)
        continue;
      if (!root._sameChord(root._currentChord(i), chord))
        continue;
      return {
        "kind": "internal",
        "title": I18n.tr("panels.general.keybinds-conflict-title"),
        "message": I18n.tr("panels.general.keybinds-conflict-description", {
                             "action": root.label || "This action"
                           })
      };
    }
    const external = Keybinds.getKeybindConflict(chord, root.settingsPath, Settings.data);
    if (external) {
      return {
        "kind": "external",
        "title": I18n.tr("panels.general.keybinds-conflict-title"),
        "message": I18n.tr("panels.general.keybinds-conflict-description", {
                             "action": external
                           })
      };
    }
    const global = root._studioConflict(chord);
    if (global) {
      const name = root._studioRowLabel(global);
      return {
        "kind": "global",
        "title": StudioText.t("Global shortcut conflict", "Conflito com atalho global"),
        "message": StudioText.t("This shortcut is already used by a global shortcut:", "Este atalho já está em uso por um atalho global:") + (name !== "" ? (" " + name) : "")
      };
    }
    return null;
  }

  function _rejectCapture(title, message) {
    if (root.recordingIndex !== -1) {
      root.hasConflict = true;
      root._feedback = message;
      root._feedbackIsError = true;
      conflictTimer.restart();
      captureTimer.restart();
    }
    ToastService.showWarning(title, message);
  }

  function _restartCaptureTimeout() {
    if (root.recordingIndex !== -1)
      captureTimer.restart();
  }

  function _handleTimeout() {
    if (root.recordingIndex === -1)
      return;
    root.cancelRecording();
    ToastService.showWarning(StudioText.t("Recording timed out", "Tempo de gravação esgotado"), StudioText.t("No shortcut was recorded.", "Nenhum atalho foi gravado."));
  }

  function _setMode(mode) {
    root._captureMode = mode;
    root._feedback = "";
    root._feedbackIsError = false;
    root.hasConflict = false;
    root._restartCaptureTimeout();
    Qt.callLater(function () {
      if (!capturePopup.opened)
        return;
      if (root._captureMode === "manual" && manualInput && manualInput.inputItem)
        manualInput.inputItem.forceActiveFocus();
      else if (root._captureMode === "physical")
        captureScope.forceActiveFocus();
    });
  }

  function _beginCapture() {
    captureTimer.stop();
    conflictTimer.stop();
    root.hasConflict = false;
    root._feedback = "";
    root._feedbackIsError = false;
    root._captureMode = "physical";
    root._draftChord = root.recordingIndex >= 0 ? root._currentChord(root.recordingIndex) : "";
    root._inhibiting = true;
    PanelService.isKeybindRecording = true;
    capturePopup.open();
    Qt.callLater(function () {
      if (capturePopup.opened)
        captureScope.forceActiveFocus();
    });
    captureTimer.restart();
  }

  function _endCapture() {
    captureTimer.stop();
    conflictTimer.stop();
    root.hasConflict = false;
    root._feedback = "";
    root._feedbackIsError = false;
    root._captureMode = "physical";
    root._draftChord = "";
    if (capturePopup.opened)
      capturePopup.close();
    if (root._inhibiting) {
      root._inhibiting = false;
      PanelService.isKeybindRecording = false;
    }
  }

  function cancelRecording() {
    captureTimer.stop();
    if (root.recordingIndex !== -1)
      root.recordingIndex = -1;
    else
      root._endCapture();
  }

  function _activateSlot(index) {
    if (!root.enabled)
      return;
    if (root.recordingIndex === index) {
      root.cancelRecording();
      return;
    }
    root.recordingIndex = index;
  }

  function _applyKeybind(keyStr) {
    if (root.recordingIndex === -1)
      return;
    const parsed = root._parseChord(keyStr);
    if (!parsed.ok) {
      root._rejectCapture(StudioText.t("Shortcut not applied", "Atalho não aplicado"), StudioText.t("That is not a valid shortcut.", "Esse não é um atalho válido."));
      return;
    }
    root._draftChord = parsed.canonical;
    if (!root._meetsModifierRule(parsed)) {
      root._rejectCapture(I18n.tr("panels.general.keybinds-modifier-title"), I18n.tr("panels.general.keybinds-modifier-description"));
      return;
    }
    const ignoreIndex = root.recordingIndex >= 0 ? root.recordingIndex : -1;
    const conflict = root._findConflict(parsed.canonical, ignoreIndex);
    if (conflict) {
      root._rejectCapture(conflict.title, conflict.message);
      return;
    }
    const source = Array.from(root.currentKeybinds || []);
    const existing = root._currentList();
    if (root.recordingIndex === -2) {
      if (existing.length >= root.maxKeybinds) {
        root._rejectCapture(StudioText.t("Shortcut not applied", "Atalho não aplicado"), StudioText.t("This action already has the maximum number of shortcuts.", "Esta ação já atingiu o número máximo de atalhos."));
        return;
      }
      source.push(parsed.canonical);
    } else {
      if (root.recordingIndex < 0 || root.recordingIndex >= root.maxKeybinds) {
        root._rejectCapture(StudioText.t("Shortcut not applied", "Atalho não aplicado"), StudioText.t("This action already has the maximum number of shortcuts.", "Esta ação já atingiu o número máximo de atalhos."));
        return;
      }
      if (root.recordingIndex >= existing.length && existing.length >= root.maxKeybinds) {
        root._rejectCapture(StudioText.t("Shortcut not applied", "Atalho não aplicado"), StudioText.t("This action already has the maximum number of shortcuts.", "Esta ação já atingiu o número máximo de atalhos."));
        return;
      }
      source[root.recordingIndex] = parsed.canonical;
    }
    const next = root._cleanList(source);
    if (next.length === 0 && !root.allowEmpty) {
      root._rejectCapture(StudioText.t("Shortcut not applied", "Atalho não aplicado"), StudioText.t("This action needs at least one shortcut.", "Esta ação precisa de pelo menos um atalho."));
      return;
    }
    root.hasConflict = false;
    root._feedback = "";
    root._feedbackIsError = false;
    root._draftChord = "";
    root.recordingIndex = -1;
    root.keybindsChanged(next);
  }

  function _removeAt(index) {
    if (root.recordingIndex !== -1)
      return;
    const source = Array.from(root.currentKeybinds || []);
    if (index < 0 || index >= source.length)
      return;
    source.splice(index, 1);
    const next = root._cleanList(source);
    if (next.length === 0 && !root.allowEmpty)
      return;
    root.hasConflict = false;
    root._feedback = "";
    root.keybindsChanged(next);
  }

  function _restoreDefaults() {
    if (root.recordingIndex !== -1)
      return;
    const defaults = root._defaultKeybinds();
    if (defaults.length === 0)
      return;
    for (let i = 0; i < defaults.length; ++i) {
      const external = Keybinds.getKeybindConflict(defaults[i], root.settingsPath, Settings.data);
      if (external) {
        root._rejectCapture(I18n.tr("panels.general.keybinds-conflict-title"), I18n.tr("panels.general.keybinds-conflict-description", {
                                                                                         "action": external
                                                                                       }));
        return;
      }
      const global = root._studioConflict(defaults[i]);
      if (global) {
        const name = root._studioRowLabel(global);
        root._rejectCapture(StudioText.t("Global shortcut conflict", "Conflito com atalho global"), StudioText.t("This shortcut is already used by a global shortcut:", "Este atalho já está em uso por um atalho global:") + (name !== "" ? (" " + name) : ""));
        return;
      }
    }
    root.hasConflict = false;
    root._feedback = "";
    root.keybindsChanged(defaults);
  }

  Timer {
    id: conflictTimer
    interval: 2600
    repeat: false
    onTriggered: root.hasConflict = false
  }

  Timer {
    id: captureTimer
    interval: 20000
    repeat: false
    onTriggered: root._handleTimeout()
  }

  ColumnLayout {
    id: contentLayout
    width: root.width
    spacing: Style.marginS

    GridLayout {
      id: rowLayout
      width: parent.width
      columns: root.width > 0 && root.width < Math.round(660 * Style.uiScaleRatio) ? 1 : 2
      columnSpacing: Style.marginL
      rowSpacing: Style.marginS

      NLabel {
        id: labelContainer
        label: root.label
        description: root.description
        labelColor: root.labelColor
        descriptionColor: root.descriptionColor
        visible: root.label !== "" || root.description !== ""
        showIndicator: root._isDefaultChanged
        indicatorTooltip: root._defaultTooltip
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter | Qt.AlignLeft
      }

      RowLayout {
        id: slotsRow
        spacing: Style.marginS
        Layout.alignment: rowLayout.columns === 1 || !labelContainer.visible ? Qt.AlignLeft : (Qt.AlignRight | Qt.AlignVCenter)
        Layout.fillWidth: rowLayout.columns === 1

        Repeater {
          model: root.maxKeybinds

          Rectangle {
            id: slotArea
            readonly property bool isOccupied: root._hasChord(index)
            readonly property bool isRecordingThis: root.recordingIndex === index
            readonly property string keybind: root._currentChord(index)

            width: Math.round(180 * Style.uiScaleRatio)
            height: root._pillHeight
            radius: root.luminous ? Luminous.radius : Style.iRadiusS
            color: root.hasConflict && isRecordingThis ? HydraColor.mError : (isRecordingThis ? (root.luminous ? Luminous.hover : HydraColor.mSecondary) : (slotMouse.containsMouse ? (root.luminous ? Luminous.hover : Qt.alpha(HydraColor.mSecondary, 0.15)) : (root.luminous ? Luminous.surface : HydraColor.mSurface)))
            border.color: (root.hasConflict && isRecordingThis) ? HydraColor.mError : (activeFocus ? (root.luminous ? Luminous.accent : HydraColor.mPrimary) : (isRecordingThis ? (root.luminous ? Luminous.accent : HydraColor.mPrimary) : (slotMouse.containsMouse ? (root.luminous ? Luminous.accent : HydraColor.mSecondary) : (root.luminous ? Luminous.outline : HydraColor.mOutline))))
            border.width: activeFocus ? Style.borderM : Style.borderS
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: (root.label !== "" ? root.label + ": " : "") + (isRecordingThis ? I18n.tr("placeholders.keybind-recording") : (isOccupied ? keybind : I18n.tr("placeholders.add-new-keybind")))
            Accessible.description: StudioText.t("Activate to record a shortcut", "Ative para gravar um atalho")
            Accessible.onPressAction: root._activateSlot(index)
            Keys.onReturnPressed: event => {
              event.accepted = true;
              root._activateSlot(index);
            }
            Keys.onEnterPressed: event => {
              event.accepted = true;
              root._activateSlot(index);
            }
            Keys.onSpacePressed: event => {
              event.accepted = true;
              root._activateSlot(index);
            }

            Behavior on color {
              enabled: !root.luminous || Luminous.motion
              ColorAnimation {
                duration: root.luminous ? Luminous.fast : Style.animationFast
                easing.type: root.luminous ? Easing.OutCubic : Easing.Linear
              }
            }
            Behavior on border.color {
              enabled: !root.luminous || Luminous.motion
              ColorAnimation {
                duration: root.luminous ? Luminous.fast : Style.animationFast
                easing.type: root.luminous ? Easing.OutCubic : Easing.Linear
              }
            }

            MouseArea {
              id: slotMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                slotArea.forceActiveFocus(Qt.MouseFocusReason);
                root._activateSlot(index);
              }
            }

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.marginM
              anchors.rightMargin: Style.marginS
              spacing: Style.marginXS

              NIcon {
                visible: slotArea.isRecordingThis || slotArea.isOccupied || root.hasConflict
                icon: root.hasConflict && slotArea.isRecordingThis ? "alert-circle" : (slotArea.isRecordingThis ? "circle-dot" : "keyboard")
                color: root.hasConflict && slotArea.isRecordingThis && root.luminous ? HydraColor.mOnError : (slotArea.isRecordingThis ? (root.luminous ? HydraColor.mOnSurface : HydraColor.mOnSecondary) : HydraColor.mOnSurfaceVariant)
                opacity: 0.8
              }

              NText {
                visible: slotArea.isRecordingThis
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: I18n.tr("placeholders.keybind-recording")
                color: root.hasConflict && root.luminous ? HydraColor.mOnError : (slotArea.isRecordingThis && !root.luminous ? HydraColor.mOnSecondary : HydraColor.mOnSurface)
                font.pointSize: Style.fontSizeS
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
              }

              NKeyChord {
                visible: !slotArea.isRecordingThis && slotArea.isOccupied
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                chord: slotArea.isOccupied ? slotArea.keybind : ""
                mod: root._modName
                Accessible.ignored: true
              }

              NText {
                visible: !slotArea.isRecordingThis && !slotArea.isOccupied
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: I18n.tr("placeholders.add-new-keybind")
                color: HydraColor.mOnSurfaceVariant
                opacity: 0.6
                font.pointSize: Style.fontSizeS
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
              }

              Item {
                Layout.preferredWidth: Math.round(root._pillHeight * 0.7)
                Layout.fillHeight: true
                visible: slotArea.isOccupied && root.recordingIndex === -1

                NIconButton {
                  anchors.centerIn: parent
                  visible: root._currentCount() > 1 || root.allowEmpty
                  icon: "x"
                  tooltipText: StudioText.t("Remove shortcut", "Remover atalho")
                  colorBg: "transparent"
                  colorBgHover: Qt.alpha(HydraColor.mError, 0.1)
                  colorFg: HydraColor.mOnSurfaceVariant
                  colorFgHover: HydraColor.mError
                  border.width: 0
                  baseSize: Style.baseWidgetSize * 0.7
                  onClicked: root._removeAt(index)
                }
              }
            }
          }
        }

        NIconButton {
          visible: root._isDefaultChanged && root.recordingIndex === -1
          icon: "refresh"
          tooltipText: StudioText.t("Restore default", "Restaurar padrão")
          baseSize: Math.round(Style.baseWidgetSize * 0.8)
          Layout.alignment: Qt.AlignVCenter
          colorBg: "transparent"
          colorBgHover: root.luminous ? Luminous.hover : Qt.alpha(HydraColor.mPrimary, 0.12)
          colorFg: HydraColor.mOnSurfaceVariant
          colorFgHover: root.luminous ? Luminous.accent : HydraColor.mPrimary
          border.width: 0
          onClicked: root._restoreDefaults()
        }
      }
    }
  }

  Popup {
    id: capturePopup
    modal: true
    focus: true
    dim: true
    closePolicy: Popup.NoAutoClose
    anchors.centerIn: Overlay.overlay
    width: Overlay.overlay ? Math.min(Math.round(560 * Style.uiScaleRatio), Overlay.overlay.width - Style.marginXL * 2) : Math.round(520 * Style.uiScaleRatio)
    height: Math.min(Overlay.overlay ? Overlay.overlay.height - Style.marginXL * 2 : Math.round(640 * Style.uiScaleRatio), captureContent.implicitHeight + padding * 2)
    padding: Style.marginL

    background: NMaterialSurface {
      color: root.luminous ? Luminous.surface : HydraColor.mSurface
      radius: Style.radiusL
      border.color: root.hasConflict ? HydraColor.mError : (root.luminous ? Luminous.outline : HydraColor.mPrimary)
      border.width: Style.borderS
    }

    contentItem: FocusScope {
      id: captureScope
      focus: true

      Keys.onPressed: event => {
        if (root._captureMode !== "physical") {
          if (event.key === Qt.Key_Escape) {
            event.accepted = true;
            root.cancelRecording();
          }
          return;
        }
        if (!capturePopup.opened)
          return;
        if (event.isAutoRepeat) {
          event.accepted = true;
          return;
        }
        event.accepted = true;
        if (event.key === Qt.Key_Control || event.key === Qt.Key_Shift || event.key === Qt.Key_Alt || event.key === Qt.Key_Meta)
          return;
        const chord = root._chordFromEvent(event);
        if (!chord) {
          root._rejectCapture(StudioText.t("Shortcut not applied", "Atalho não aplicado"), StudioText.t("That key cannot be used in a shortcut.", "Essa tecla não pode ser usada em um atalho."));
          return;
        }
        root._applyKeybind(chord);
      }

      ColumnLayout {
        id: captureContent
        anchors.fill: parent
        spacing: Style.marginL

        NText {
          Layout.fillWidth: true
          text: root.label !== "" ? StudioText.t("Record shortcut", "Gravar atalho") + " — " + root.label : StudioText.t("Record shortcut", "Gravar atalho")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          horizontalAlignment: Text.AlignHCenter
          Accessible.role: Accessible.StaticText
        }

        NText {
          Layout.fillWidth: true
          text: root._captureMode === "physical" ? StudioText.t("Press a key combination now.", "Pressione uma combinação de teclas agora.") : root._captureMode === "manual" ? StudioText.t("Type a shortcut, for example Ctrl+Shift+K.", "Digite um atalho, por exemplo Ctrl+Shift+K.") : StudioText.t("Choose the shortcut keys on the virtual keyboard.", "Escolha as teclas do atalho no teclado virtual.")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeM
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          horizontalAlignment: Text.AlignHCenter
        }

        Item {
          Layout.fillWidth: true
          Layout.preferredHeight: root._pillHeight

          NText {
            anchors.centerIn: parent
            visible: root._draftChord === ""
            text: StudioText.t("No shortcut yet", "Nenhum atalho ainda")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
          }

          NKeyChord {
            anchors.centerIn: parent
            visible: root._draftChord !== ""
            chord: root._draftChord
            mod: root._modName
          }
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.marginS

          NButton {
            readonly property bool isActive: root._captureMode === "physical"
            text: StudioText.t("Physical", "Físico")
            icon: isActive ? "check" : ""
            outlined: !isActive
            backgroundColor: HydraColor.mPrimary
            luminous: root.luminous
            activeFocusOnTab: true
            Accessible.selected: isActive
            onClicked: root._setMode("physical")
          }

          NButton {
            readonly property bool isActive: root._captureMode === "manual"
            text: StudioText.t("Manual", "Manual")
            icon: isActive ? "check" : ""
            outlined: !isActive
            backgroundColor: HydraColor.mPrimary
            luminous: root.luminous
            activeFocusOnTab: true
            Accessible.selected: isActive
            onClicked: root._setMode("manual")
          }

          NButton {
            readonly property bool isActive: root._captureMode === "virtual"
            text: StudioText.t("Virtual keyboard", "Teclado virtual")
            icon: isActive ? "check" : ""
            outlined: !isActive
            backgroundColor: HydraColor.mPrimary
            luminous: root.luminous
            activeFocusOnTab: true
            Accessible.selected: isActive
            onClicked: root._setMode("virtual")
          }
        }

        RowLayout {
          visible: root._captureMode === "manual"
          Layout.fillWidth: true
          spacing: Style.marginS

          NTextInput {
            id: manualInput
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            label: ""
            description: ""
            fontFamily: Settings.data.ui.fontFixed
            placeholderText: StudioText.t("e.g. Ctrl+K, Alt+Left, Meta+Space", "ex.: Ctrl+K, Alt+Left, Meta+Space")
            showClearButton: true
            luminous: root.luminous
            enabled: root.recordingIndex !== -1
            onTextChanged: {
              if (root.recordingIndex !== -1 && root._captureMode === "manual")
                root._restartCaptureTimeout();
            }
            onAccepted: root._applyKeybind(manualInput.text.trim())
          }

          NButton {
            text: StudioText.t("Apply", "Aplicar")
            icon: "check"
            outlined: true
            backgroundColor: HydraColor.mPrimary
            luminous: root.luminous
            activeFocusOnTab: true
            enabled: manualInput.text.trim() !== ""
            Layout.alignment: Qt.AlignVCenter
            onClicked: root._applyKeybind(manualInput.text.trim())
          }
        }

        NVirtualKeyboard {
          visible: root._captureMode === "virtual"
          Layout.fillWidth: true
          chord: root._draftChord !== "" ? root._toStudioChord(root._draftChord) : ""
          mod: root._modName
          rows: root._globalRows
          submap: ""
          onChosen: value => root._applyKeybind(root._fromStudioChord(value))
        }

        NText {
          Layout.fillWidth: true
          visible: root._feedback !== ""
          text: root._feedback
          color: root._feedbackIsError ? HydraColor.mError : HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: Accessible.AlertMessage
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          Item {
            Layout.fillWidth: true
          }

          NButton {
            text: StudioText.t("Cancel", "Cancelar")
            icon: "x"
            outlined: true
            backgroundColor: HydraColor.mOnSurfaceVariant
            luminous: root.luminous
            activeFocusOnTab: true
            onClicked: root.cancelRecording()
          }
        }
      }
    }

    onOpened: {
      if (manualInput)
        manualInput.text = root._draftChord;
      if (root._captureMode === "physical")
        captureScope.forceActiveFocus();
    }

    onClosed: {
      if (root.recordingIndex !== -1)
        root.cancelRecording();
    }
  }
}
