import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Compact disclosure row used by the inspector for playback and download
// groups; keeps keyboard activation and a quiet hover state.
Rectangle {
  id: root

  property string title: ""
  property string icon: ""
  property bool expanded: false

  signal toggled

  implicitHeight: Math.round(30 * Style.uiScaleRatio)
  radius: Style.iRadiusS
  color: mouseArea.containsMouse || mouseArea.pressed ? Qt.alpha(HydraColor.mOnSurface, Style.stateHoverOpacity) : "transparent"

  Accessible.role: Accessible.Button
  Accessible.name: title
  Accessible.checkable: true
  Accessible.checked: expanded

  function activate() {
    root.toggled();
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: Style.marginXS
    anchors.rightMargin: Style.marginXS
    spacing: Style.marginS

    NIcon {
      visible: root.icon !== ""
      icon: root.icon
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
    }

    NText {
      text: root.title
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      Layout.fillWidth: true
      elide: Text.ElideRight
    }

    NIcon {
      icon: root.expanded ? "chevron-up" : "chevron-down"
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.activate()
  }
}
