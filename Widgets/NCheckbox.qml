import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons

RowLayout {
  id: root

  // Public API
  property string label: ""
  property string description: ""
  property bool checked: false
  property bool hovering: false
  property color activeColor: HydraColor.mPrimary
  property color activeOnColor: HydraColor.mOnPrimary
  property int baseSize: root.defaultSize
  property real labelSize: Style.fontSizeL
  property bool luminous: Luminous.inSettings(root)

  readonly property int defaultSize: Style.baseWidgetSize * 0.7
  property color _luminousBoxColor: root.checked ? Luminous.accent : Luminous.surface
  property color _luminousBoxBorder: root.checked ? Luminous.accent : Luminous.outline
  readonly property color _luminousCheckColor: HydraColor.mOnPrimary

  signal toggled(bool checked)
  signal entered
  signal exited

  Layout.fillWidth: true
  layoutDirection: root.luminous ? Qt.RightToLeft : Qt.LeftToRight
  spacing: root.luminous ? Style.marginS : 5

  Behavior on _luminousBoxColor {
    enabled: root.luminous && Luminous.motion
    ColorAnimation {
      duration: Luminous.fast
      easing.type: Easing.OutCubic
    }
  }

  Behavior on _luminousBoxBorder {
    enabled: root.luminous && Luminous.motion
    ColorAnimation {
      duration: Luminous.fast
      easing.type: Easing.OutCubic
    }
  }

  NLabel {
    label: root.label
    labelSize: root.labelSize
    description: root.description
    visible: root.label !== "" || root.description !== ""
  }

  // Spacer to push the checkbox to the far right
  Item {
    Layout.fillWidth: true
    visible: !root.luminous
  }

  NStateLayer {
    id: box

    opacity: enabled ? 1.0 : 0.6
    Layout.margins: Style.borderS
    implicitWidth: Style.toOdd(root.baseSize)
    implicitHeight: Style.toOdd(root.baseSize)
    radius: root.luminous ? Math.round(Luminous.radius / 2) : Style.iRadiusXS * (root.baseSize / root.defaultSize)
    baseColor: root.luminous ? root._luminousBoxColor : (root.checked ? root.activeColor : HydraColor.mSurface)
    stateColor: root.luminous ? (root.checked ? Luminous.accent : Luminous.outline) : (root.checked ? root.activeOnColor : HydraColor.mOnSurface)
    focusColor: root.luminous ? Luminous.accent : (root.checked ? root.activeOnColor : HydraColor.mPrimary)
    hovering: root.hovering
    pressed: checkboxMouse.pressed
    focusPolicy: Qt.StrongFocus
    border.color: root.luminous ? root._luminousBoxBorder : HydraColor.mOutline
    border.width: Style.borderS
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.description: root.description
    Accessible.checked: root.checked
    Accessible.onPressAction: root.toggled(!root.checked)
    Keys.onReturnPressed: root.toggled(!root.checked)
    Keys.onEnterPressed: root.toggled(!root.checked)
    Keys.onSpacePressed: root.toggled(!root.checked)

    NIcon {
      visible: root.luminous || root.checked
      x: Style.pixelAlignCenter(parent.width, width)
      y: Style.pixelAlignCenter(parent.height, height)
      icon: "check"
      color: root.luminous ? root._luminousCheckColor : root.activeOnColor
      pointSize: Style.toOdd(root.baseSize * 0.5)
      opacity: root.luminous ? (root.checked ? 1 : 0) : 1
      scale: root.luminous ? (root.checked ? 1 : 0.7) : 1

      Behavior on opacity {
        enabled: root.luminous && Luminous.motion
        NumberAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }

      Behavior on scale {
        enabled: root.luminous && Luminous.motion
        NumberAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }

      Behavior on color {
        enabled: root.luminous && Luminous.motion
        ColorAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }
    }

    MouseArea {
      id: checkboxMouse
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      hoverEnabled: true
      onEntered: {
        root.hovering = true;
        root.entered();
      }
      onExited: {
        root.hovering = false;
        root.exited();
      }
      onClicked: {
        box.forceActiveFocus(Qt.MouseFocusReason);
        root.toggled(!root.checked);
      }
    }
  }
}
