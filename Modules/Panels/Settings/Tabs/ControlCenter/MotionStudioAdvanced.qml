import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Progressive disclosure for the Luminous effects studio: keeps uncommon
// tuning out of the way until requested while preserving editable values.
ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property bool expanded: false
  default property alias content: contentLayout.data

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  NButton {
    Layout.fillWidth: true
    outlined: true
    text: root.label
    icon: root.expanded ? "chevron-down" : "chevron-right"
    horizontalAlignment: Qt.AlignLeft
    onClicked: root.expanded = !root.expanded
  }

  ColumnLayout {
    id: contentLayout
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM
    visible: root.expanded

    NText {
      Layout.fillWidth: true
      text: root.description
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      visible: root.description !== ""
    }
  }
}
