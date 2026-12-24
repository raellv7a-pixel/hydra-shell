import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

// One label/value line of the X-Wallpaper details card.
RowLayout {
  id: root

  property string icon: ""
  property string label: ""
  property string value: ""
  property bool elideMiddle: false

  Layout.fillWidth: true
  spacing: Style.marginS

  NIcon {
    visible: root.icon !== ""
    Layout.alignment: Qt.AlignTop
    Layout.topMargin: Math.round(2 * Style.uiScaleRatio)
    icon: root.icon
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
  }

  NText {
    visible: root.label !== ""
    Layout.alignment: Qt.AlignTop
    Layout.maximumWidth: Math.round(96 * Style.uiScaleRatio)
    text: root.label
    pointSize: Style.fontSizeS
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurfaceVariant
    elide: Text.ElideRight
  }

  NText {
    Layout.fillWidth: true
    Layout.alignment: Qt.AlignTop
    Layout.minimumWidth: 0
    text: root.value
    pointSize: Style.fontSizeS
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
    horizontalAlignment: root.label !== "" ? Text.AlignRight : Text.AlignLeft
    wrapMode: root.elideMiddle ? Text.NoWrap : Text.WrapAnywhere
    maximumLineCount: root.elideMiddle ? 1 : 3
    elide: root.elideMiddle ? Text.ElideMiddle : Text.ElideRight
  }

  HoverHandler {
    id: valueHover

    enabled: root.elideMiddle && root.value !== ""

    onHoveredChanged: {
      if (hovered) {
        TooltipService.show(root, root.value, "left");
      } else {
        TooltipService.hide(root);
      }
    }
  }

  Component.onDestruction: TooltipService.hide(root)
}
