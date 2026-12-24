import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.System
DashboardCard {
  id: performanceCard

  styleKey: "performance"
  styleRoot: true
  detailTransition: true
  detailTransitionDirection: "left"

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: panelRoot.tr("performance")
        pointSize: Style.fontSizeXL
        font.weight: Style.fontWeightSemiBold
        color: panelRoot.componentText("performance", true)
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      SubmoduleButton {
        panelRoot: performanceCard.panelRoot
        targetView: "performance"
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      StatTile {
        panelRoot: performanceCard.panelRoot
        Layout.fillWidth: true
        labelText: panelRoot.tr("cpu")
        valueText: Math.round(SystemStatService.cpuUsage) + "%"
        numericValue: SystemStatService.cpuUsage
        numericSuffix: "%"
        detailText: Math.round(SystemStatService.cpuTemp) + "°C"
        iconName: "cpu"
        ratio: SystemStatService.cpuUsage / 100
        fillColor: SystemStatService.cpuColor
        history: SystemStatService.cpuHistory
      }

      StatTile {
        panelRoot: performanceCard.panelRoot
        Layout.fillWidth: true
        labelText: panelRoot.tr("ram")
        valueText: Math.round(SystemStatService.memPercent) + "%"
        numericValue: SystemStatService.memPercent
        numericSuffix: "%"
        detailText: SystemStatService.memGb.toFixed(1) + " / " + SystemStatService.memTotalGb.toFixed(1) + " GiB"
        iconName: "device-desktop-analytics"
        ratio: SystemStatService.memPercent / 100
        fillColor: SystemStatService.memColor
        history: SystemStatService.memHistory
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      DiskPager {
        panelRoot: performanceCard.panelRoot
        Layout.fillWidth: true
      }

      MiniMeter {
        panelRoot: performanceCard.panelRoot
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(76 * panelRoot.panelUnit)
        labelText: panelRoot.tr("gpu")
        iconName: "device-desktop"
        valueText: panelRoot.gpuCompactText()
        detailText: panelRoot.gpuNameText()
        fillColor: SystemStatService.gpuColor
        history: SystemStatService.gpuAvailable ? SystemStatService.gpuTempHistory : []
      }
    }

    DashboardCard {
      panelRoot: performanceCard.panelRoot
      Layout.fillWidth: true
      Layout.fillHeight: true
      color: panelRoot.m3SurfaceContainerHigh
      radius: Style.radiusS

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          text: panelRoot.tr("networkTraffic")
          color: HydraColor.mOnSurface
          font.weight: Style.fontWeightSemiBold
          elide: Text.ElideNone
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginM

          TrafficTile {
            panelRoot: performanceCard.panelRoot
            Layout.fillWidth: true
            iconName: "download"
            titleText: panelRoot.tr("down")
            valueText: panelRoot.formatBytes(SystemStatService.rxSpeed)
            numericValue: SystemStatService.rxSpeed
            valueFormatter: panelRoot.formatBytes
            history: SystemStatService.rxSpeedHistory
          }

          TrafficTile {
            panelRoot: performanceCard.panelRoot
            Layout.fillWidth: true
            iconName: "upload"
            titleText: panelRoot.tr("up")
            valueText: panelRoot.formatBytes(SystemStatService.txSpeed)
            numericValue: SystemStatService.txSpeed
            valueFormatter: panelRoot.formatBytes
            history: SystemStatService.txSpeedHistory
          }
        }
      }
    }
  }
}
