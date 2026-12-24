import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.Location
DashboardCard {
  id: forecastRow

  property int dayIndex: 0
  property var dailyData: null
  property color iconColor: HydraColor.mPrimary
  property color surfaceColor: Style.materialFill(HydraColor.mSurfaceContainerHighest)
  readonly property bool isToday: dayIndex === 0

  Layout.preferredHeight: Math.round(54 * panelRoot.panelUnit)
  color: isToday ? Style.materialFill(HydraColor.blend(HydraColor.mSurfaceContainerHighest, HydraColor.mPrimary, 0.07)) : surfaceColor
  radius: Style.radiusS

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    Rectangle {
      Layout.preferredWidth: Math.max(2, Math.round(3 * panelRoot.panelUnit))
      Layout.preferredHeight: Math.round(20 * panelRoot.panelUnit)
      radius: width / 2
      color: HydraColor.mPrimary
      visible: forecastRow.isToday
      Accessible.ignored: true
    }

    NText {
      Layout.preferredWidth: Math.round(48 * panelRoot.panelUnit)
      text: panelRoot.weatherDayLabel(forecastRow.dailyData?.time?.[forecastRow.dayIndex])
      color: forecastRow.isToday ? HydraColor.mPrimary : HydraColor.mOnSurface
      font.weight: Style.fontWeightSemiBold
      elide: Text.ElideNone
    }

    NIcon {
      icon: LocationService.weatherSymbolFromCode(forecastRow.dailyData?.weathercode?.[forecastRow.dayIndex] || 0)
      pointSize: Style.fontSizeXL
      color: forecastRow.iconColor
    }

    Item {
      Layout.fillWidth: true
    }

    NText {
      text: panelRoot.weatherTemperature(forecastRow.dailyData?.temperature_2m_max?.[forecastRow.dayIndex])
      color: HydraColor.mOnSurface
      font.weight: Style.fontWeightSemiBold
      elide: Text.ElideNone
    }

    NText {
      text: panelRoot.weatherTemperature(forecastRow.dailyData?.temperature_2m_min?.[forecastRow.dayIndex])
      color: HydraColor.mOnSurfaceVariant
      elide: Text.ElideNone
    }
  }
}
