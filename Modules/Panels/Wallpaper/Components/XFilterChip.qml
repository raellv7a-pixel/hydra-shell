import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Compact selectable pill used by XExplore's filter pane.
FocusScope {
  id: root

  property string label: ""
  property bool selected: false
  property bool swatch: false
  property color swatchColor: "transparent"
  property bool keyboardPressed: false

  signal activated

  readonly property bool hovered: mouseArea.containsMouse
  readonly property real scale: Style.uiScaleRatio

  activeFocusOnTab: false
  Accessible.role: Accessible.Button
  Accessible.name: label
  Accessible.checked: selected
  Accessible.onPressAction: if (root.enabled)
                              root.activated()
  implicitWidth: root.swatch ? Math.round(30 * root.scale) : Math.max(Math.round(44 * root.scale), Math.ceil(labelMetrics.width) + Style.marginM * 2)
  implicitHeight: root.swatch ? Math.round(30 * root.scale) : Math.max(Math.round(28 * root.scale), Math.round(labelMetrics.height + Style.marginS * 2))
  opacity: enabled ? 1.0 : 0.45

  function activateFromKeyboard(event) {
    if (!event.isAutoRepeat && root.enabled) {
      root.keyboardPressed = true;
      root.activated();
    }
  }
  Keys.onReturnPressed: event => root.activateFromKeyboard(event)
  Keys.onEnterPressed: event => root.activateFromKeyboard(event)
  Keys.onSpacePressed: event => root.activateFromKeyboard(event)
  Keys.onReleased: event => {
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
      root.keyboardPressed = false;
    } else {
      event.accepted = false;
    }
  }
  onActiveFocusChanged: if (!activeFocus)
                          root.keyboardPressed = false

  TextMetrics {
    id: labelMetrics
    font: labelText.font
    text: root.swatch ? "" : root.label
  }

  NStateLayer {
    id: visual
    anchors.fill: parent
    radius: height / 2
    baseColor: root.selected ? HydraColor.mPrimaryContainer : (root.swatch ? HydraColor.mSurfaceContainerHigh : HydraColor.mSurfaceContainerHigh)
    stateColor: root.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
    hovering: root.enabled && root.hovered
    pressed: mouseArea.pressed || root.keyboardPressed
    focus: true
    focusPolicy: Qt.StrongFocus
    border.width: root.selected ? Style.borderS : 0
    border.color: root.selected ? Qt.alpha(HydraColor.mPrimary, 0.55) : "transparent"

    Rectangle {
      visible: root.swatch
      anchors.centerIn: parent
      width: Math.round(18 * root.scale)
      height: width
      radius: width / 2
      color: root.swatchColor
      border.width: Style.borderS
      border.color: Qt.alpha(HydraColor.mOnSurface, 0.35)
    }

    NIcon {
      visible: root.swatch && root.selected
      anchors.centerIn: parent
      icon: "check"
      pointSize: Style.fontSizeXS
      color: root.swatchColor.hslLightness > 0.6 ? HydraColor.mSurfaceContainerLowest : HydraColor.mOnPrimary
    }

    NText {
      id: labelText
      visible: !root.swatch
      anchors.centerIn: parent
      text: root.label
      pointSize: Style.fontSizeS
      font.weight: root.selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
      color: root.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: {
      visual.forceActiveFocus(Qt.MouseFocusReason);
      root.activated();
    }
  }
}
