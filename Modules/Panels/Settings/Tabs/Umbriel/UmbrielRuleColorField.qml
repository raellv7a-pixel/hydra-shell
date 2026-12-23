pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

// Guided per-rule border color with inherited global state, validation and
// alpha control. The rule stores an optional CSS hex color; clearing the
// value makes the rule inherit the global border color again.
ColumnLayout {
  id: root

  property var rule: ({})
  property var draft: ({})
  property string fieldKey: ""
  property string label: ""
  property string description: ""
  property bool editable: true

  signal changed(string key, var value)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  readonly property var state: Patterns.borderColorState(root.rule, root.draft, root.fieldKey)
  readonly property string effectiveHex: root.state.effective
  readonly property var effectiveParsed: root.parseHex(root.effectiveHex)
  readonly property color effectiveColor: Qt.rgba(root.effectiveParsed.r / 255,
                                                  root.effectiveParsed.g / 255,
                                                  root.effectiveParsed.b / 255,
                                                  root.effectiveParsed.a / 255)
  readonly property bool custom: root.state.custom
  readonly property bool valid: root.state.valid
  readonly property int alphaPercent: Math.round(root.effectiveParsed.a / 255 * 100)
  readonly property string stateText: {
    if (!root.valid)
      return I18n.tr("panels.umbriel.studioReview.rule.state-invalid", { "value": root.state.inherited });
    if (root.custom)
      return I18n.tr("panels.umbriel.studioReview.rule.state-custom");
    return I18n.tr("panels.umbriel.studioReview.rule.state-inherited", { "value": root.state.inherited });
  }

  function parseHex(value) {
    let text = String(value || "").trim();
    if (text.charAt(0) === "#")
      text = text.slice(1);
    if (text.length === 3)
      text = text.split("").map(part => part + part).join("");
    if (text.length === 6)
      text += "ff";
    if (!/^[0-9a-fA-F]{8}$/.test(text))
      return { "r": 0, "g": 0, "b": 0, "a": 255 };
    return {
      "r": parseInt(text.slice(0, 2), 16),
      "g": parseInt(text.slice(2, 4), 16),
      "b": parseInt(text.slice(4, 6), 16),
      "a": parseInt(text.slice(6, 8), 16)
    };
  }

  function byteHex(value) {
    const clamped = Math.max(0, Math.min(255, Math.round(Number(value) || 0)));
    return clamped.toString(16).padStart(2, "0");
  }

  function hexString(r, g, b, a) {
    return "#" + root.byteHex(r) + root.byteHex(g) + root.byteHex(b) + root.byteHex(a);
  }

  function applyColor(color) {
    if (!root.editable)
      return;
    root.changed(root.fieldKey, root.hexString(color.r * 255, color.g * 255, color.b * 255, color.a * 255));
  }

  function openPicker() {
    if (!root.editable)
      return;
    colorDialog.selectedColor = root.effectiveColor;
    colorDialog.open();
  }

  function applyAlpha(value) {
    if (!root.editable)
      return;
    const parsed = root.effectiveParsed;
    root.changed(root.fieldKey, root.hexString(parsed.r, parsed.g, parsed.b, Math.round(value * 255 / 100)));
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    Rectangle {
      Layout.preferredWidth: Math.round(32 * Style.uiScaleRatio)
      Layout.preferredHeight: Layout.preferredWidth
      Layout.alignment: Qt.AlignTop
      radius: Math.min(Luminous.radius, Layout.preferredWidth / 2)
      color: root.effectiveColor
      border.color: root.valid ? Luminous.outline : HydraColor.mError
      border.width: Style.borderS
      Accessible.ignored: true
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: root.label
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightMedium
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        text: root.description
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        text: root.stateText + " · " + root.effectiveHex.toUpperCase()
        pointSize: Style.fontSizeS
        color: !root.valid ? HydraColor.mError : root.custom ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  Rectangle {
    id: pickerButton
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: Luminous.height
    radius: Luminous.radius
    color: pickerMouse.containsMouse && root.editable ? Luminous.hover : Luminous.surface
    border.color: activeFocus ? HydraColor.mPrimary : Luminous.outline
    border.width: activeFocus ? Style.borderM : Style.borderS
    opacity: root.editable ? 1 : 0.6
    activeFocusOnTab: root.editable
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.onPressAction: root.openPicker()

    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation { duration: Luminous.fast; easing.type: Easing.OutCubic }
    }

    Keys.onReturnPressed: root.openPicker()
    Keys.onEnterPressed: root.openPicker()
    Keys.onSpacePressed: root.openPicker()

    MouseArea {
      id: pickerMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        pickerButton.forceActiveFocus();
        root.openPicker();
      }
    }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.marginL
      anchors.rightMargin: Style.marginL
      spacing: Style.marginS

      Rectangle {
        Layout.preferredWidth: Math.round(Luminous.height * 0.58)
        Layout.preferredHeight: Layout.preferredWidth
        radius: Math.min(Luminous.radius, Layout.preferredWidth / 2)
        color: root.effectiveColor
        border.color: Luminous.outline
        border.width: Style.borderS
        Accessible.ignored: true
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.effectiveHex.toUpperCase()
        family: Settings.data.ui.fontFixed
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        elide: Text.ElideRight
      }

      NIcon {
        icon: "color-picker"
        color: Luminous.accent
        pointSize: Style.fontSizeM
        Accessible.ignored: true
      }
    }
  }

  UmbrielColorPicker {
    id: colorDialog
    onAcceptedChanged: {
      if (accepted)
        root.applyColor(selectedColor);
    }
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.custom && root.editable

    NButton {
      fontSize: Style.fontSizeS
      fontWeight: Style.fontWeightMedium
      icon: "restore"
      outlined: true
      text: I18n.tr("panels.umbriel.studioReview.rule.reset-global")
      onClicked: root.changed(root.fieldKey, undefined)
    }
  }

  NValueSlider {
    Layout.fillWidth: true
    visible: root.custom && root.valid && root.editable
    label: I18n.tr("panels.umbriel.studioReview.rule.color-alpha-label")
    description: I18n.tr("panels.umbriel.studioReview.rule.color-alpha-description")
    from: 0
    to: 100
    stepSize: 1
    value: root.alphaPercent
    text: root.alphaPercent + "%"
    onMoved: value => root.applyAlpha(value)
  }
}
