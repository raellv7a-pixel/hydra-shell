import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Collapsible filter group: title row owned by the pane, content supplied by
// the caller through the default property.
ColumnLayout {
  id: root

  property string title: ""
  property bool expanded: true
  default property alias content: body.data

  signal toggleRequested

  spacing: Style.marginS
  Layout.fillWidth: true

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      text: root.title
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightSemiBold
      color: HydraColor.mOnSurfaceVariant
      elide: Text.ElideRight
    }

    NIconButton {
      icon: root.expanded ? "chevron-up" : "chevron-down"
      tooltipText: root.title
      baseSize: 24
      colorBg: "transparent"
      colorBgHover: HydraColor.mSurfaceContainerHigh
      colorFg: HydraColor.mOnSurfaceVariant
      colorFgHover: HydraColor.mOnSurface
      colorBorder: "transparent"
      colorBorderHover: "transparent"
      onClicked: {
        root.expanded = !root.expanded;
        root.toggleRequested();
      }
    }
  }

  ColumnLayout {
    id: body
    Layout.fillWidth: true
    visible: root.expanded
    spacing: Style.marginS
  }
}
