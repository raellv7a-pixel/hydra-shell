import QtQuick
import qs.Commons
import qs.Widgets
import "NotificationUtils.js" as NotifUtils

Item {
  id: root

  property string imageSource: ""
  property string label: ""
  property bool circular: true
  property real radius: root.circular ? width / 2 : Math.round(Style.radiusS * Style.uiScaleRatio)

  Accessible.ignored: true
  implicitWidth: 30
  implicitHeight: 30

  Rectangle {
    id: fallback

    anchors.fill: parent
    radius: root.radius
    color: HydraColor.mPrimaryContainer
    border.width: Style.borderS
    border.color: Qt.alpha(HydraColor.mOutline, 0.14)

    NText {
      anchors.centerIn: parent
      text: NotifUtils.initials(root.label)
      pointSize: root.height <= 22 * Style.uiScaleRatio ? Style.fontSizeXXS : (root.height <= 34 * Style.uiScaleRatio ? Style.fontSizeXS : Style.fontSizeS)
      font.weight: Style.fontWeightSemiBold
      color: HydraColor.mOnPrimaryContainer
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
    }
  }

  NImageRounded {
    id: avatar

    anchors.fill: parent
    visible: root.imageSource !== "" && status === Image.Ready
    radius: root.radius
    imagePath: root.imageSource
    fallbackIcon: ""
    borderColor: "transparent"
    borderWidth: 0
  }
}
