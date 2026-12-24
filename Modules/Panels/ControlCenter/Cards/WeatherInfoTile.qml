import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
DashboardCard {
  id: weatherInfoTile

  property string iconName: ""
  property string titleText: ""
  property string valueText: ""
  property color iconColor: HydraColor.mPrimary
  property color surfaceColor: panelRoot.m3SurfaceContainerHigh

  Layout.preferredHeight: Math.round(62 * panelRoot.panelUnit)
  color: surfaceColor
  radius: Style.radiusS

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    NIcon {
      Layout.alignment: Qt.AlignVCenter
      icon: weatherInfoTile.iconName
      pointSize: Style.fontSizeL
      color: weatherInfoTile.iconColor
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: 0

      NText {
        Layout.fillWidth: true
        text: weatherInfoTile.titleText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        text: weatherInfoTile.valueText
        color: HydraColor.mOnSurface
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
}
