import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

RowLayout {
  id: resourceLine

  property string iconName: ""
  property string labelText: ""
  property string valueText: ""

  Layout.fillWidth: true
  spacing: Style.marginS

  NIcon {
    icon: resourceLine.iconName
    pointSize: Style.fontSizeM
    color: HydraColor.mPrimary
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: resourceLine.labelText
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    elide: Text.ElideRight
  }

  NText {
    Layout.maximumWidth: Math.round(160 * Style.uiScaleRatio)
    text: resourceLine.valueText
    color: HydraColor.mOnSurface
    pointSize: Style.fontSizeS
    font.family: Settings.data.ui.fontFixed
    horizontalAlignment: Text.AlignRight
    elide: Text.ElideRight
  }
}
