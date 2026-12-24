pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

RowLayout {
  id: root

  property string chord: ""
  property string mod: "Super"

  readonly property real _scale: Math.max(0.05, Style.uiScaleRatio)
  readonly property int keyHeight: Math.round(34 * _scale)
  readonly property var keys: _parse()
  readonly property int modIndex: _modIndex()
  readonly property string _display: root.keys.length > 0
                                         ? root.keys.join(" + ")
                                         : StudioText.t("Unbound", "Sem atalho")

  spacing: Style.marginXS
  Accessible.role: Accessible.StaticText
  Accessible.name: StudioText.t("Shortcut %1", "Atalho %1").arg(root._display)

  function _rawParts() {
    const raw = String(root.chord || "").trim();
    if (raw === "")
      return [];
    const parts = raw.split("+");
    const out = [];
    for (let i = 0; i < parts.length; ++i) {
      const part = parts[i].trim();
      if (part !== "")
        out.push(part);
    }
    return out;
  }

  function _parse() {
    const parts = _rawParts();
    const physical = String(root.mod || "").trim();
    const out = [];
    for (let i = 0; i < parts.length; ++i) {
      let part = parts[i];
      if (part.toLowerCase() === "mod")
        part = physical !== "" ? physical : "Mod";
      out.push(part);
    }
    return out;
  }

  function _modIndex() {
    const parts = _rawParts();
    for (let i = 0; i < parts.length; ++i) {
      if (parts[i].toLowerCase() === "mod")
        return i;
    }
    return -1;
  }

  NText {
    visible: root.keys.length === 0
    Layout.alignment: Qt.AlignVCenter
    text: "—"
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeM
    Accessible.ignored: true
  }

  Repeater {
    model: root.keys
    delegate: NKeycap {
      required property var modelData
      required property int index
      readonly property string keyLabel: String(modelData)

      interactive: false
      legend: keyLabel
      selected: index === root.modIndex
      occupied: false
      conflict: false
      pressedKey: false
      Layout.preferredHeight: root.keyHeight
      Layout.preferredWidth: Math.max(root.keyHeight,
                                      root.keyHeight + Math.max(0, keyLabel.length - 1) * Math.round(7 * root._scale))
    }
  }
}
