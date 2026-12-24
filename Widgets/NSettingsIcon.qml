import QtQuick
import qs.Commons
import qs.Widgets

// Settings-panel icon renderer. Tabler monochrome is the default; colored
// artwork is an opt-in for this panel only, leaving Launcher and other
// surfaces on their own explicitly chosen icon renderer.
Item {
  id: root

  property string icon: ""
  property real size: Style.baseWidgetSize * Style.uiScaleRatio
  property real pointSize: Style.fontSizeL
  property color color: HydraColor.mOnSurface
  property bool applyUiScale: true

  readonly property bool colored: Settings.data.ui.settingsIconStyle === "colored"

  implicitWidth: root.icon !== "" ? root.size : 0
  implicitHeight: root.icon !== "" ? root.size : 0
  visible: root.icon !== ""
  Accessible.ignored: true

  NColorIcon {
    anchors.fill: parent
    visible: root.colored
    icon: root.icon
    size: Math.min(root.width, root.height)
  }

  NIcon {
    anchors.centerIn: parent
    visible: !root.colored
    icon: root.icon
    color: root.color
    pointSize: root.pointSize
    applyUiScale: root.applyUiScale
  }
}
