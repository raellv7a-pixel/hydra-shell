pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "../Modules/Panels/Settings/Tabs/Umbriel/UmbrielFieldKeyboard.js" as KeyLayout
import "../Modules/Panels/Settings/Tabs/Umbriel/Chords.js" as Chords
import qs.Services.Keyboard

ColumnLayout {
  id: root

  property string chord: ""
  property string mod: "Super"
  property var rows: []
  property string submap: ""
  signal chosen(string value)
  property string layoutId: "br"
  property string variantId: "abnt2"

  readonly property real _scale: Math.max(0.05, Style.uiScaleRatio)
  readonly property int _gap: Math.max(2, Math.round(4 * _scale))
  readonly property int _keyHeight: Math.max(24, Math.round(36 * _scale))
  readonly property int _denseKeyHeight: Math.max(20, Math.round(27 * _scale))
  readonly property int _keyUnit: Math.max(24, Math.round(36 * _scale))
  readonly property bool _wide: root.width >= Math.round(660 * _scale)

  property var _modifiers: ({ "Mod": false, "Ctrl": false, "Shift": false, "Alt": false })
  property string _lastKey: ""
  property string _hoverKey: ""

  readonly property var _layoutRows: {
    const all = KeyLayout.rowsFor(root.layoutId, root.variantId);
    return Array.isArray(all) ? all.slice(0, 4) : [];
  }
  readonly property var _layouts: ["us", "br"]
  readonly property var _functionKeys: ["F1", "F2", "F3", "F4", "F5", "F6",
                                        "F7", "F8", "F9", "F10", "F11", "F12",
                                        "F13", "F14", "F15", "F16", "F17", "F18",
                                        "F19", "F20", "F21", "F22", "F23", "F24"]
  readonly property var _navKeys: ["Escape", "Tab", "CapsLock", "Return", "Backspace",
                                   "Insert", "Delete", "Home", "End", "PageUp",
                                   "PageDown", "Up", "Down", "Left", "Right"]
  readonly property var _numpadKeys: ["Num7", "Num8", "Num9", "Num/",
                                      "Num4", "Num5", "Num6", "Num*",
                                      "Num1", "Num2", "Num3", "Num-",
                                      "Num0", "Num.", "Num+", "NumEnter"]
  readonly property var _mediaKeys: ["MediaPlay", "MediaPause", "MediaNext", "MediaPrev",
                                     "VolumeUp", "VolumeDown", "VolumeMute"]
  readonly property var _wheelKeys: ["WheelUp", "WheelDown", "WheelLeft", "WheelRight"]

  readonly property string _hoverText: {
    const key = root._hoverKey;
    if (key === "")
      return StudioText.t("Choose modifiers, then a key.", "Escolha modificadores e depois uma tecla.");
    const m = root._modifierToken(key);
    if (m !== "")
      return root._modifierDetail(key);
    const candidate = root._buildChord(root._canonicalKey(key));
    const matches = root._matchRows(candidate);
    if (matches.length > 0)
      return root._ownerDetail(matches[0], candidate);
    return StudioText.t("%1 is available", "%1 está disponível").arg(candidate);
  }

  implicitWidth: Math.round(720 * _scale)
  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  Accessible.role: Accessible.Grouping
  Accessible.name: StudioText.t("Interactive keyboard", "Teclado interativo")

  onChordChanged: root._syncFromChord()
  onModChanged: root._syncFromChord()
  Component.onCompleted: {
    root._syncLayoutFromService();
    root._syncFromChord();
  }

  Connections {
    target: KeyboardLayoutService
    function onCurrentLayoutChanged() {
      root._syncLayoutFromService();
    }
  }

  function _modName() {
    const value = String(root.mod || "").trim();
    if (value === "Alt")
      return "Alt";
    if (value === "Super")
      return "Super";
    return value !== "" ? value : "Mod";
  }

  function _modifierToken(token) {
    switch (String(token || "")) {
    case "Mod":
    case "Super":
    case "Meta":
    case "❖":
      return "Mod";
    case "Ctrl":
    case "Control":
    case "⌃":
      return "Ctrl";
    case "Shift":
    case "⇧":
      return "Shift";
    case "Alt":
    case "⌥":
      return "Alt";
    default:
      return "";
    }
  }

  function _modifierFromChordToken(token) {
    const m = root._modifierToken(token);
    if (m === "Alt" && root._modName() === "Alt")
      return "Mod";
    return m;
  }

  function _canonicalKey(token) {
    const raw = String(token || "").trim();
    if (raw === "")
      return "";
    switch (raw) {
    case "⇥": return "Tab";
    case "⇪": return "CapsLock";
    case "↵": return "Return";
    case "⇧": return "Shift";
    case "␣": return "Space";
    case "⌃": return "Ctrl";
    case "❖": return "Mod";
    case "⌥": return "Alt";
    case "⌫": return "Backspace";
    case "⎋": return "Escape";
    case "↑": return "Up";
    case "↓": return "Down";
    case "←": return "Left";
    case "→": return "Right";
    default: break;
    }
    const m = root._modifierToken(raw);
    if (m !== "")
      return m;
    const canonical = Chords.key(raw);
    return canonical !== "" ? canonical : raw;
  }

  function _legend(token) {
    const raw = String(token || "");
    switch (raw) {
    case "Space": return StudioText.t("Space", "Espaço");
    case "Tab": return "⇥";
    case "CapsLock": return "⇪";
    case "Return": return "↵";
    case "Backspace": return "⌫";
    case "Escape": return "Esc";
    case "Insert": return "Ins";
    case "Delete": return "Del";
    case "Home": return "Home";
    case "End": return "End";
    case "PageUp": return "PgUp";
    case "PageDown": return "PgDn";
    case "Up": return "↑";
    case "Down": return "↓";
    case "Left": return "←";
    case "Right": return "→";
    case "Mod": return root._modName();
    case "Ctrl": return "Ctrl";
    case "Shift": return "Shift";
    case "Alt": return "Alt";
    case "NumLock": return "Num";
    case "Num/": return "/";
    case "Num*": return "*";
    case "Num-": return "-";
    case "Num+": return "+";
    case "NumEnter": return "↵";
    case "Num.": return ".";
    case "MediaPlay": return StudioText.t("Play", "Tocar");
    case "MediaPause": return StudioText.t("Pause", "Pausar");
    case "MediaNext": return StudioText.t("Next", "Próx.");
    case "MediaPrev": return StudioText.t("Prev", "Ant.");
    case "VolumeUp": return StudioText.t("Vol+", "Vol+");
    case "VolumeDown": return StudioText.t("Vol-", "Vol-");
    case "VolumeMute": return StudioText.t("Mute", "Mudo");
    case "WheelUp": return StudioText.t("Wheel ↑", "Roda ↑");
    case "WheelDown": return StudioText.t("Wheel ↓", "Roda ↓");
    case "WheelLeft": return StudioText.t("Wheel ←", "Roda ←");
    case "WheelRight": return StudioText.t("Wheel →", "Roda →");
    default:
      if (raw.indexOf("Num") === 0 && raw.length === 4)
        return raw.slice(3);
      return raw;
    }
  }

  function _keyWeight(token) {
    const canonical = root._canonicalKey(token);
    if (canonical === "Space")
      return 6.0;
    if (canonical === "Shift" || canonical === "CapsLock" || canonical === "Tab"
        || canonical === "Return" || canonical === "Backspace")
      return 1.6;
    if (root._modifierToken(token) !== "")
      return 1.25;
    return 1.0;
  }

  function _preferredKeyWidth(token, dense) {
    const base = dense ? Math.round(28 * root._scale) : root._keyUnit;
    return Math.max(Math.round(base * 0.7), Math.round(base * root._keyWeight(token)));
  }

  function _modifierSpecs() {
    const list = ["Mod", "Ctrl", "Shift"];
    if (root._modName() !== "Alt")
      list.push("Alt");
    return list;
  }

  function _isTokenSelected(token) {
    const m = root._modifierToken(token);
    if (m !== "") {
      if (m === "Alt" && root._modName() === "Alt")
        return root._modifiers.Mod === true;
      return root._modifiers[m] === true;
    }
    return root._lastKey !== "" && root._canonicalKey(token) === root._lastKey;
  }

  function _modifierDetail(token) {
    const m = root._modifierToken(token);
    if (m === "Mod")
      return StudioText.t("Umbriel modifier key: %1", "Tecla modificadora da Umbriel: %1").arg(root._modName());
    if (m === "Alt" && root._modName() === "Alt")
      return StudioText.t("Umbriel modifier key: Alt", "Tecla modificadora da Umbriel: Alt");
    return StudioText.t("Toggle %1", "Alternar %1").arg(m !== "" ? m : String(token));
  }

  function _physicalChord(value) {
    const normalized = Chords.normalize(value);
    if (!normalized)
      return "";
    const parts = normalized.split("+");
    const key = parts.pop();
    const mods = {};
    const modName = root._modName();
    for (const part of parts) {
      const physical = (part === "Mod" || (part === "Alt" && modName === "Alt"))
                       ? (modName === "Alt" ? "Alt" : "Mod")
                       : part;
      mods[physical] = true;
    }
    return ["Mod", "Ctrl", "Alt", "Shift"].filter(m => mods[m]).concat(key).join("+");
  }

  function _buildChord(key) {
    const parts = [];
    if (root._modifiers.Mod === true)
      parts.push("Mod");
    if (root._modifiers.Ctrl === true)
      parts.push("Ctrl");
    if (root._modifiers.Shift === true)
      parts.push("Shift");
    if (root._modifiers.Alt === true && root._modName() !== "Alt")
      parts.push("Alt");
    if (key) {
      const canonical = Chords.key(key);
      parts.push(canonical !== "" ? canonical : key);
    }
    return parts.join("+");
  }

  function _syncFromChord() {
    const next = ({ "Mod": false, "Ctrl": false, "Shift": false, "Alt": false });
    const normalized = Chords.normalize(root.chord);
    const raw = normalized !== "" ? normalized : String(root.chord || "").trim();
    let last = "";
    if (raw !== "") {
      const parts = raw.split("+");
      for (let i = 0; i < parts.length; ++i) {
        const part = parts[i].trim();
        if (part === "")
          continue;
        const m = root._modifierFromChordToken(part);
        if (m !== "")
          next[m] = true;
        else
          last = part;
      }
    }
    root._modifiers = next;
    root._lastKey = last;
  }

  function _matchRows(chord) {
    const out = [];
    const list = Array.isArray(root.rows) ? root.rows : [];
    const target = root._physicalChord(chord);
    const wantedSubmap = String(root.submap || "");
    if (target === "")
      return out;
    for (let i = 0; i < list.length; ++i) {
      const row = list[i];
      if (!row || row.enabled === false)
        continue;
      if (String(row.submap || "") !== wantedSubmap)
        continue;
      if (root._physicalChord(row.chord) === target)
        out.push(row);
    }
    return out;
  }

  function _ownerLabel(row) {
    if (!row)
      return "";
    const label = row.label ? String(row.label) : "";
    const action = row.action ? String(row.action) : "";
    return label !== "" ? label : (action !== "" ? action : String(row.id || ""));
  }

  function _ownerDetail(row, candidate) {
    const label = root._ownerLabel(row);
    const source = row && row.source ? String(row.source) : "";
    let text = StudioText.t("Owner: %1", "Dono: %1").arg(label);
    if (source !== "")
      text += " · " + source;
    if (candidate)
      text += " · " + candidate;
    return text;
  }

  function _keyStatus(key) {
    const candidate = root._buildChord(key);
    const matches = root._matchRows(candidate);
    if (matches.length === 0)
      return { "occupied": false, "conflict": false, "detail": "", "chord": candidate };
    const current = root._physicalChord(root.chord);
    const conflict = root._physicalChord(candidate) !== current;
    return {
      "occupied": true,
      "conflict": conflict,
      "detail": root._ownerDetail(matches[0], candidate),
      "chord": candidate
    };
  }

  function _toggleModifier(token) {
    let m = token;
    if (m === "Alt" && root._modName() === "Alt")
      m = "Mod";
    const next = ({
      "Mod": root._modifiers.Mod === true,
      "Ctrl": root._modifiers.Ctrl === true,
      "Shift": root._modifiers.Shift === true,
      "Alt": root._modifiers.Alt === true
    });
    next[m] = !next[m];
    root._modifiers = next;
    root._lastKey = "";
  }

  function _activateToken(token) {
    const m = root._modifierToken(token);
    if (m !== "") {
      root._toggleModifier(m);
      return;
    }
    const key = root._canonicalKey(token);
    if (key === "")
      return;
    root._lastKey = key;
    root.chosen(root._buildChord(key));
  }

  function _clear() {
    root._modifiers = ({ "Mod": false, "Ctrl": false, "Shift": false, "Alt": false });
    root._lastKey = "";
    root._hoverKey = "";
    root.chosen("");
  }

  function _trackHover(token, entered) {
    if (entered) {
      root._hoverKey = token;
    } else if (root._hoverKey === token) {
      root._hoverKey = "";
    }
  }

  function _layoutLabel(id) {
    switch (String(id || "")) {
    case "br": return StudioText.t("ABNT2 (BR)", "ABNT2 (BR)");
    case "us": return "US";
    case "de": return "DE";
    case "fr": return "FR";
    case "es": return "ES";
    case "pt": return "PT";
    case "gb": return StudioText.t("GB (UK)", "GB (UK)");
    case "it": return "IT";
    case "ru": return "RU";
    default: return String(id || "");
    }
  }

  function _variantLabel() {
    const v = String(root.variantId || "");
    switch (v) {
    case "": return StudioText.t("Default", "Padrão");
    case "abnt2": return "ABNT2";
    case "intl": return "Intl";
    case "altgr-intl": return "AltGr Intl";
    case "nodeadkeys": return StudioText.t("No dead keys", "Sem teclas mortas");
    case "colemak": return "Colemak";
    case "dvorak": return "Dvorak";
    case "neo": return "Neo";
    case "azerty": return "AZERTY";
    case "bepo": return "Bépo";
    case "catalan": return "Català";
    case "extd": return "Extended";
    case "phonetic": return "Phonetic";
    case "typewriter": return "Typewriter";
    default: return v;
    }
  }

  function _layoutFromService() {
    const code = String(KeyboardLayoutService.currentLayout || "").toUpperCase();
    const full = String(KeyboardLayoutService.fullLayoutName || "").toLowerCase();
    if (code === "BR" || /abnt|brazil|brasil/.test(full))
      return { "id": "br", "variant": "abnt2" };
    return { "id": "us", "variant": "" };
  }

  function _syncLayoutFromService() {
    const info = root._layoutFromService();
    if (root.layoutId !== info.id || root.variantId !== info.variant) {
      root.layoutId = info.id;
      root.variantId = info.variant;
      root._lastKey = "";
    }
  }

  function _cycleLayout() {
    let idx = root._layouts.indexOf(root.layoutId);
    const next = root._layouts[(idx + 1) % root._layouts.length];
    root.layoutId = next;
    root.variantId = next === "br" ? "abnt2" : "";
    root._lastKey = "";
  }

  function _cycleVariant() {
    const variants = KeyLayout.variantsFor(root.layoutId);
    if (!variants || variants.length === 0)
      return;
    let idx = 0;
    for (let i = 0; i < variants.length; ++i) {
      if (String(variants[i].id || "") === String(root.variantId || ""))
        idx = i;
    }
    const next = variants[(idx + 1) % variants.length];
    root.variantId = String(next.id || "");
    root._lastKey = "";
  }

  component StudioKey: NKeycap {
    id: key
    property var host: null
    property bool dense: false
    required property string token

    readonly property var status: {
      if (!host)
        return { "occupied": false, "conflict": false, "detail": "" };
      if (host._modifierToken(token) !== "")
        return { "occupied": false, "conflict": false, "detail": host._modifierDetail(token) };
      return host._keyStatus(host._canonicalKey(token));
    }

    legend: host ? host._legend(token) : token
    selected: host ? host._isTokenSelected(token) : false
    occupied: status.occupied === true
    conflict: status.conflict === true
    detail: status.detail || ""
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredHeight: host ? (dense ? host._denseKeyHeight : host._keyHeight) : 24
    Layout.preferredWidth: host ? host._preferredKeyWidth(token, dense) : 1
    onTapped: {
      if (host)
        host._activateToken(token);
    }
    onHoveredChanged: {
      if (host)
        host._trackHover(token, hovered);
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NButton {
      text: root._layoutLabel(root.layoutId)
      fontSize: Style.fontSizeS
      tooltipText: StudioText.t("Switch keyboard layout", "Alternar layout do teclado")
      onClicked: root._cycleLayout()
    }

    NButton {
      text: root._variantLabel()
      fontSize: Style.fontSizeS
      tooltipText: StudioText.t("Switch layout variant", "Alternar variante do layout")
      onClicked: root._cycleVariant()
    }

    Item {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
    }

    NButton {
      text: StudioText.t("Clear", "Limpar")
      fontSize: Style.fontSizeS
      tooltipText: StudioText.t("Clear modifiers and selection", "Limpar modificadores e seleção")
      onClicked: root._clear()
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: root._gap

    Repeater {
      model: root._modifierSpecs()
      delegate: StudioKey {
        host: root
        required property var modelData
        token: String(modelData)
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: root._gap

    Repeater {
      model: root._layoutRows
      delegate: RowLayout {
        id: layoutRow
        required property var modelData
        readonly property var tokens: modelData
        Layout.fillWidth: true
        spacing: root._gap

        Repeater {
          model: layoutRow.tokens
          delegate: StudioKey {
            host: root
            required property var modelData
            token: String(modelData)
          }
        }
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: root._gap

    StudioKey {
      host: root
      token: "Space"
    }
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root._wide ? 2 : 1
    columnSpacing: Style.marginM
    rowSpacing: Style.marginS

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: root._gap

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Function keys", "Teclas de função")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        elide: Text.ElideRight
      }

      GridLayout {
        Layout.fillWidth: true
        columns: 12
        columnSpacing: root._gap
        rowSpacing: root._gap

        Repeater {
          model: root._functionKeys
          delegate: StudioKey {
            host: root
            dense: true
            required property var modelData
            token: String(modelData)
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: root._gap

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Navigation and arrows", "Navegação e setas")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        elide: Text.ElideRight
      }

      GridLayout {
        Layout.fillWidth: true
        columns: 5
        columnSpacing: root._gap
        rowSpacing: root._gap

        Repeater {
          model: root._navKeys
          delegate: StudioKey {
            host: root
            dense: true
            required property var modelData
            token: String(modelData)
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: root._gap

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Numpad", "Teclado numérico")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        elide: Text.ElideRight
      }

      GridLayout {
        Layout.fillWidth: true
        columns: 4
        columnSpacing: root._gap
        rowSpacing: root._gap

        Repeater {
          model: root._numpadKeys
          delegate: StudioKey {
            host: root
            dense: true
            required property var modelData
            token: String(modelData)
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: root._gap

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Media and wheel", "Mídia e roda")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        elide: Text.ElideRight
      }

      GridLayout {
        Layout.fillWidth: true
        columns: 4
        columnSpacing: root._gap
        rowSpacing: root._gap

        Repeater {
          model: root._mediaKeys
          delegate: StudioKey {
            host: root
            dense: true
            required property var modelData
            token: String(modelData)
          }
        }

        Repeater {
          model: root._wheelKeys
          delegate: StudioKey {
            host: root
            dense: true
            required property var modelData
            token: String(modelData)
          }
        }
      }
    }
  }

  Rectangle {
    Layout.fillWidth: true
    Layout.preferredHeight: Math.round(28 * root._scale)
    radius: Math.round(7 * root._scale)
    color: HydraColor.blend(HydraColor.mSurfaceContainer, HydraColor.mSurfaceContainerHigh, 0.55)

    NText {
      anchors.fill: parent
      anchors.leftMargin: Style.marginS
      anchors.rightMargin: Style.marginS
      text: root._hoverText
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeXS
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      maximumLineCount: 1
    }
  }
}
