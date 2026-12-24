import QtQuick
import QtQuick.Controls.Basic
import qs.Commons
import qs.Widgets

RadioButton {
  id: root

  property real pointSize: Style.fontSizeM
  property bool luminous: Luminous.inSettings(root)

  implicitWidth: outerCircle.implicitWidth + Style.marginS + contentItem.implicitWidth

  background: NStateLayer {
    radius: Math.min(width, height) / 2
    hovering: root.hovered
    pressed: root.down
    focusVisible: root.visualFocus
  }

  indicator: Rectangle {
    id: outerCircle

    implicitWidth: Style.baseWidgetSize * 0.625 * pointSize / Style.fontSizeM
    implicitHeight: Style.baseWidgetSize * 0.625 * pointSize / Style.fontSizeM
    radius: Math.min(Style.iRadiusL, width / 2)
    color: root.luminous ? Luminous.surface : "transparent"
    border.color: root.luminous ? (root.checked ? Luminous.accent : Luminous.outline) : (root.checked ? HydraColor.mPrimary : HydraColor.mOnSurface)
    border.width: Style.borderM
    anchors.verticalCenter: parent.verticalCenter

    Behavior on color {
      enabled: root.luminous && Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }

    Rectangle {
      anchors.fill: parent
      anchors.margins: parent.width * 0.3

      radius: Math.min(Style.iRadiusL, width / 2)
      color: Qt.alpha(root.luminous ? Luminous.accent : HydraColor.mPrimary, root.checked ? 1 : 0)

      Behavior on color {
        enabled: !root.luminous || Luminous.motion
        ColorAnimation {
          duration: root.luminous ? Luminous.fast : Style.animationFast
          easing.type: root.luminous ? Easing.OutCubic : Easing.Linear
        }
      }
    }

    Behavior on border.color {
      enabled: !root.luminous || Luminous.motion
      ColorAnimation {
        duration: root.luminous ? Luminous.fast : Style.animationFast
        easing.type: root.luminous ? Easing.OutCubic : Easing.Linear
      }
    }
  }

  contentItem: NText {
    text: root.text
    pointSize: root.pointSize
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: outerCircle.right
    anchors.right: parent.right
    anchors.leftMargin: Style.marginS
  }
}
