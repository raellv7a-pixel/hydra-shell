pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Rectangle {
  id: root

  property string chord: ""
  property string mod: "Super"
  signal keyboardRequested()

  readonly property real _scale: Math.max(0.05, Style.uiScaleRatio)
  readonly property var _keyList: _parse()
  readonly property int _keyHeight: root._keyList.length > 3
                                       ? Math.round(32 * root._scale)
                                       : Math.round(46 * root._scale)
  readonly property bool hovered: cardHover.hovered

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

  implicitWidth: Math.round(520 * _scale)
  implicitHeight: Math.round(135 * _scale)
  radius: Luminous.radius
  color: Luminous.surface
  border.width: Style.borderS
  border.color: Luminous.outline
  clip: true
  Layout.fillWidth: true
  Layout.minimumWidth: 0

  Accessible.role: Accessible.Grouping
  Accessible.name: StudioText.t("Shortcut keys", "Teclas de atalho")

  NTopographyBackground {
    anchors.fill: parent
    cornerRadius: root.radius
    z: 0
    Accessible.ignored: true
  }

  HoverHandler {
    id: cardHover
  }

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM
    z: 1

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.alignment: Qt.AlignVCenter
      spacing: Style.marginXS

      NText {
        Layout.fillWidth: true
        text: StudioText.t("Shortcut keys", "Teclas de atalho")
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        elide: Text.ElideRight
        maximumLineCount: 1
      }

      NText {
        Layout.fillWidth: true
        visible: root.width >= Math.round(330 * root._scale)
        text: StudioText.t("Inspect keys and modifiers in the visual map.",
                           "Veja teclas e modificadores no mapa visual.")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
      }

      NButton {
        text: StudioText.t("Open key map", "Abrir mapa de teclas")
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeM
        onClicked: root.keyboardRequested()
      }
    }

    Item {
      id: stage
      Layout.alignment: Qt.AlignVCenter
      Layout.preferredWidth: Math.min(Math.round(330 * root._scale),
                                      Math.max(Math.round(130 * root._scale), root.width * 0.46))
      Layout.minimumWidth: Math.round(96 * root._scale)
      Layout.preferredHeight: Math.round(86 * root._scale)
      clip: false

      Rectangle {
        id: glow
        anchors.centerIn: chordRow
        width: Math.min(stage.width, chordRow.width * chordRow.scale + Math.round(52 * root._scale))
        height: Math.round(56 * root._scale)
        radius: height / 2
        opacity: root.hovered ? 0.95 : 0.55
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop {
            position: 0.0
            color: Qt.rgba(Luminous.accent.r, Luminous.accent.g, Luminous.accent.b, 0.0)
          }
          GradientStop {
            position: 0.35
            color: Qt.rgba(Luminous.accent.r, Luminous.accent.g, Luminous.accent.b, 0.28)
          }
          GradientStop {
            position: 0.65
            color: Qt.rgba(Luminous.echo.r, Luminous.echo.g, Luminous.echo.b, 0.24)
          }
          GradientStop {
            position: 1.0
            color: Qt.rgba(Luminous.echo.r, Luminous.echo.g, Luminous.echo.b, 0.0)
          }
        }

        Behavior on opacity {
          enabled: Luminous.motion
          NumberAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
      }

      Row {
        id: chordRow
        anchors.centerIn: parent
        spacing: Style.marginXS
        width: childrenRect.width
        scale: Math.min(1, (stage.width - Math.round(8 * root._scale)) / Math.max(1, width))
        transformOrigin: Item.Center

        NText {
          visible: root._keyList.length === 0
          text: "—"
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeL
          Accessible.ignored: true
        }

        Repeater {
          model: root._keyList
          delegate: NKeycap {
            required property var modelData
            readonly property string keyLabel: String(modelData)

            legend: keyLabel
            selected: true
            occupied: false
            conflict: false
            pressedKey: false
            interactive: true
            height: root._keyHeight
            width: Math.max(root._keyHeight,
                            root._keyHeight + Math.max(0, keyLabel.length - 1) * Math.round(7 * root._scale))
            onTapped: root.keyboardRequested()
          }
        }
      }
    }
  }
}
