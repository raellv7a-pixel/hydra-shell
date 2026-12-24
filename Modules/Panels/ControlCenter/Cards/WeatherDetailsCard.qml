import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Modules.Cards
import qs.Services.Location
DashboardCard {
  id: weatherDetailsCard

  styleKey: "calendar"
  styleRoot: true
  detailTransition: true
  detailTransitionDirection: "right"
  clip: true

  readonly property bool weatherEnabled: Settings.data.location.weatherEnabled
  readonly property bool weatherReady: weatherEnabled && LocationService.data.weather !== null
  readonly property bool weatherLoading: weatherEnabled && !weatherReady && LocationService.locationConfigured
  readonly property var weatherData: weatherReady ? LocationService.data.weather : null
  readonly property var currentWeather: weatherReady ? weatherData.current_weather : null
  readonly property var currentDetails: weatherReady ? weatherData.current : null
  readonly property var dailyWeather: weatherReady ? weatherData.daily : null

  readonly property int weatherCode: weatherReady ? Number(currentWeather?.weathercode ?? 0) : -1
  readonly property bool isDay: weatherReady ? Number(currentWeather?.is_day ?? 1) !== 0 : true
  readonly property bool isThunder: weatherCode >= 95 && weatherCode <= 99
  readonly property bool isSnow: (weatherCode >= 71 && weatherCode <= 77) || (weatherCode >= 85 && weatherCode <= 86)
  readonly property bool isRain: (weatherCode >= 51 && weatherCode <= 67) || (weatherCode >= 80 && weatherCode <= 82)
  readonly property bool isFog: weatherCode >= 45 && weatherCode <= 48
  readonly property bool isCloudy: weatherCode === 2 || weatherCode === 3

  readonly property color atmospherePrimary: {
    if (!weatherReady)
      return HydraColor.mPrimary;
    if (weatherDetailsCard.isThunder)
      return HydraColor.mTertiary;
    if (weatherDetailsCard.isRain || weatherDetailsCard.isSnow || weatherDetailsCard.isFog)
      return HydraColor.mPrimary;
    if (weatherDetailsCard.isCloudy)
      return HydraColor.mSecondary;
    return weatherDetailsCard.isDay ? HydraColor.mPrimary : HydraColor.mSecondary;
  }
  readonly property color atmosphereSecondary: {
    if (!weatherReady)
      return HydraColor.mSecondary;
    if (weatherDetailsCard.isThunder)
      return HydraColor.mPrimary;
    if (weatherDetailsCard.isRain || weatherDetailsCard.isSnow || weatherDetailsCard.isFog)
      return HydraColor.mSecondary;
    if (weatherDetailsCard.isCloudy)
      return HydraColor.mTertiary;
    return weatherDetailsCard.isDay ? HydraColor.mTertiary : HydraColor.mPrimary;
  }
  readonly property color atmosphereIcon: HydraColor.blend(HydraColor.mPrimary, atmospherePrimary, 0.65)
  readonly property color atmosphereSurface: Style.materialFill(HydraColor.blend(HydraColor.mSurfaceContainerHigh, atmospherePrimary, 0.07))
  readonly property color atmosphereTileSurface: Style.materialFill(HydraColor.blend(HydraColor.mSurfaceContainerHigh, atmospherePrimary, 0.05))
  readonly property color atmosphereRowSurface: Style.materialFill(HydraColor.blend(HydraColor.mSurfaceContainerHighest, atmospherePrimary, 0.05))
  readonly property string unavailableText: {
    if (!weatherDetailsCard.weatherEnabled)
      return panelRoot.tr("noWeather");
    if (!LocationService.locationConfigured)
      return I18n.tr("common.weather-no-location");
    return I18n.tr("common.weather-loading");
  }

  Canvas {
    id: atmosphereCanvas
    anchors.fill: parent
    property bool active: weatherDetailsCard.weatherReady
    property color primaryColor: weatherDetailsCard.atmospherePrimary
    property color secondaryColor: weatherDetailsCard.atmosphereSecondary
    property real cornerRadius: weatherDetailsCard.radius
    onActiveChanged: requestPaint()
    onPrimaryColorChanged: requestPaint()
    onSecondaryColorChanged: requestPaint()
    onCornerRadiusChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.clearRect(0, 0, width, height);
      if (!active || width <= 0 || height <= 0)
        return;

      const radius = Math.max(0, Math.min(cornerRadius, Math.min(width, height) / 2));
      ctx.save();
      ctx.beginPath();
      ctx.moveTo(radius, 0);
      ctx.lineTo(width - radius, 0);
      ctx.quadraticCurveTo(width, 0, width, radius);
      ctx.lineTo(width, height - radius);
      ctx.quadraticCurveTo(width, height, width - radius, height);
      ctx.lineTo(radius, height);
      ctx.quadraticCurveTo(0, height, 0, height - radius);
      ctx.lineTo(0, radius);
      ctx.quadraticCurveTo(0, 0, radius, 0);
      ctx.closePath();
      ctx.clip();

      const centerX = width * 0.82;
      const centerY = height * 0.12;
      const reach = Math.max(width, height) * 0.72;
      const glow = ctx.createRadialGradient(centerX, centerY, 0, centerX, centerY, reach);
      const primary = primaryColor;
      const secondary = secondaryColor;
      glow.addColorStop(0, "rgba(" + Math.round(primary.r * 255) + "," + Math.round(primary.g * 255) + "," + Math.round(primary.b * 255) + ",0.16)");
      glow.addColorStop(0.5, "rgba(" + Math.round(secondary.r * 255) + "," + Math.round(secondary.g * 255) + "," + Math.round(secondary.b * 255) + ",0.06)");
      glow.addColorStop(1, "rgba(" + Math.round(secondary.r * 255) + "," + Math.round(secondary.g * 255) + "," + Math.round(secondary.b * 255) + ",0)");
      ctx.fillStyle = glow;
      ctx.fillRect(0, 0, width, height);
      ctx.restore();
    }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NIconButton {
        icon: "chevron-left"
        baseSize: Math.round(30 * panelRoot.panelUnit)
        tooltipText: panelRoot.tr("back")
        tooltipDirection: "top"
        onClicked: panelRoot.activeDetailView = ""
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 0

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: panelRoot.tr("weather")
          pointSize: Style.fontSizeXL
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: Accessible.Heading
        }

      }

      NText {
        text: weatherDetailsCard.weatherReady ? panelRoot.tr("live") : (weatherDetailsCard.weatherLoading ? I18n.tr("common.loading") : panelRoot.tr("idle"))
        pointSize: Style.fontSizeS
        font.family: Settings.data.ui.fontFixed
        color: weatherDetailsCard.weatherReady ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
      }
    }

    WeatherCard {
      visible: weatherDetailsCard.weatherReady
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(218 * panelRoot.panelUnit)
      forecastDays: 5
      showLocation: true
      radius: Style.radiusS
      color: weatherDetailsCard.atmosphereSurface
      border.color: "transparent"
    }

    Item {
      visible: !weatherDetailsCard.weatherReady
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(218 * panelRoot.panelUnit)

      ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - Style.margin2L, Math.round(250 * panelRoot.panelUnit))
        spacing: Style.marginS

        NIcon {
          Layout.alignment: Qt.AlignHCenter
          icon: !weatherDetailsCard.weatherEnabled ? "weather-cloud-off" : (!LocationService.locationConfigured ? "map-pin" : "hourglass-empty")
          pointSize: Style.fontSizeXXL
          color: HydraColor.mOnSurfaceVariant
        }

        NText {
          Layout.fillWidth: true
          text: weatherDetailsCard.unavailableText
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    GridLayout {
      visible: weatherDetailsCard.weatherReady
      Layout.fillWidth: true
      columns: 2
      columnSpacing: Style.marginM
      rowSpacing: Style.marginM

      WeatherInfoTile {
        panelRoot: weatherDetailsCard.panelRoot
        Layout.fillWidth: true
        iconName: "temperature"
        iconColor: weatherDetailsCard.atmosphereIcon
        surfaceColor: weatherDetailsCard.atmosphereTileSurface
        titleText: panelRoot.tr("temperature")
        valueText: panelRoot.weatherTemperature(currentWeather?.temperature)
      }

      WeatherInfoTile {
        panelRoot: weatherDetailsCard.panelRoot
        Layout.fillWidth: true
        iconName: "wind"
        iconColor: weatherDetailsCard.atmosphereIcon
        surfaceColor: weatherDetailsCard.atmosphereTileSurface
        titleText: panelRoot.tr("wind")
        valueText: Math.round(Number(currentWeather?.windspeed || 0)) + " km/h"
      }

      WeatherInfoTile {
        panelRoot: weatherDetailsCard.panelRoot
        Layout.fillWidth: true
        iconName: "droplet"
        iconColor: weatherDetailsCard.atmosphereIcon
        surfaceColor: weatherDetailsCard.atmosphereTileSurface
        titleText: panelRoot.tr("humidity")
        valueText: currentDetails?.relativehumidity_2m !== undefined ? Math.round(Number(currentDetails.relativehumidity_2m)) + "%" : "--"
      }

      WeatherInfoTile {
        panelRoot: weatherDetailsCard.panelRoot
        Layout.fillWidth: true
        iconName: "clock"
        iconColor: weatherDetailsCard.atmosphereIcon
        surfaceColor: weatherDetailsCard.atmosphereTileSurface
        titleText: panelRoot.tr("timezone")
        valueText: weatherData?.timezone_abbreviation || "--"
      }

      WeatherInfoTile {
        panelRoot: weatherDetailsCard.panelRoot
        Layout.fillWidth: true
        iconName: "sunrise"
        iconColor: weatherDetailsCard.atmosphereIcon
        surfaceColor: weatherDetailsCard.atmosphereTileSurface
        titleText: panelRoot.tr("sunrise")
        valueText: panelRoot.weatherTimeLabel(dailyWeather?.sunrise?.[0])
      }

      WeatherInfoTile {
        panelRoot: weatherDetailsCard.panelRoot
        Layout.fillWidth: true
        iconName: "sunset"
        iconColor: weatherDetailsCard.atmosphereIcon
        surfaceColor: weatherDetailsCard.atmosphereTileSurface
        titleText: panelRoot.tr("sunset")
        valueText: panelRoot.weatherTimeLabel(dailyWeather?.sunset?.[0])
      }
    }

    DashboardCard {
      panelRoot: weatherDetailsCard.panelRoot
      visible: weatherDetailsCard.weatherReady
      Layout.fillWidth: true
      Layout.fillHeight: true
      color: weatherDetailsCard.atmosphereTileSurface
      radius: Style.radiusS

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: panelRoot.tr("forecast")
          color: HydraColor.mOnSurface
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Flickable {
          Layout.fillWidth: true
          Layout.fillHeight: true
          contentWidth: width
          contentHeight: forecastColumn.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          ColumnLayout {
            id: forecastColumn
            width: parent.width
            spacing: Style.marginS

            Repeater {
              model: dailyWeather?.time ? Math.min(7, dailyWeather.time.length) : 0

              WeatherForecastRow {
                panelRoot: weatherDetailsCard.panelRoot
                Layout.fillWidth: true
                dayIndex: index
                dailyData: dailyWeather
                iconColor: weatherDetailsCard.atmosphereIcon
                surfaceColor: weatherDetailsCard.atmosphereRowSurface
              }
            }
          }
        }
      }
    }
  }
}
