import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.System
DashboardCard {
  id: performanceDetailsCard

  styleKey: "performance"
  styleRoot: true
  detailTransition: true
  detailTransitionDirection: "right"
  clip: true

  readonly property string currentDiskPath: {
    const configured = Settings.data.controlCenter.diskPath || "/";
    if (SystemStatService.diskPercents[configured] !== undefined)
      return configured;
    const keys = Object.keys(SystemStatService.diskPercents || {});
    return keys.length > 0 ? keys[0] : configured;
  }
  readonly property var currentDiskHistory: {
    const histories = SystemStatService.diskHistories;
    return histories && histories[performanceDetailsCard.currentDiskPath] ? histories[performanceDetailsCard.currentDiskPath] : [];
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
        onClicked: panelRoot.activeDetailView = ""
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: panelRoot.tr("performance")
        pointSize: Style.fontSizeXL
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      NText {
        text: panelRoot.tr("live")
        pointSize: Style.fontSizeS
        font.family: Settings.data.ui.fontFixed
        color: HydraColor.mPrimary
      }
    }

    GridLayout {
      Layout.fillWidth: true
      columns: 2
      columnSpacing: Style.marginM
      rowSpacing: Style.marginM

      DetailMetricTile {
        panelRoot: performanceDetailsCard.panelRoot
        Layout.fillWidth: true
        titleText: panelRoot.tr("cpu")
        valueText: panelRoot.percentText(SystemStatService.cpuUsage)
        numericValue: SystemStatService.cpuUsage
        numericSuffix: "%"
        detailText: Math.round(SystemStatService.cpuTemp) + "°C · " + SystemStatService.cpuFreq
        iconName: "cpu"
        fillColor: SystemStatService.cpuColor
        history: SystemStatService.cpuHistory
      }

      DetailMetricTile {
        panelRoot: performanceDetailsCard.panelRoot
        Layout.fillWidth: true
        titleText: panelRoot.tr("ram")
        valueText: panelRoot.percentText(SystemStatService.memPercent)
        numericValue: SystemStatService.memPercent
        numericSuffix: "%"
        detailText: panelRoot.formatGb(SystemStatService.memGb) + " / " + panelRoot.formatGb(SystemStatService.memTotalGb)
        iconName: "device-desktop-analytics"
        fillColor: SystemStatService.memColor
        history: SystemStatService.memHistory
      }

      DetailMetricTile {
        panelRoot: performanceDetailsCard.panelRoot
        Layout.fillWidth: true
        titleText: panelRoot.tr("disk")
        valueText: panelRoot.percentText(panelRoot.primaryDiskPercent())
        numericValue: panelRoot.primaryDiskPercent()
        numericSuffix: "%"
        detailText: panelRoot.diskLabel(Settings.data.controlCenter.diskPath || "/")
        iconName: "database"
        fillColor: SystemStatService.getDiskColor(Settings.data.controlCenter.diskPath || "/")
        history: performanceDetailsCard.currentDiskHistory
      }

      DetailMetricTile {
        panelRoot: performanceDetailsCard.panelRoot
        Layout.fillWidth: true
        titleText: panelRoot.tr("gpu")
        valueText: panelRoot.gpuCompactText()
        valuePointSize: Style.fontSizeL
        detailText: panelRoot.gpuNameText()
        iconName: "device-desktop"
        fillColor: SystemStatService.gpuColor
        history: SystemStatService.gpuAvailable ? SystemStatService.gpuTempHistory : []
      }
    }

    ProcessUsageCard {
      panelRoot: performanceDetailsCard.panelRoot
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.minimumHeight: Math.round(230 * panelRoot.panelUnit)
    }

    DashboardCard {
      panelRoot: performanceDetailsCard.panelRoot
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(120 * panelRoot.panelUnit)
      color: panelRoot.m3SurfaceContainerHigh
      radius: Style.radiusS

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: panelRoot.tr("resources")
          color: HydraColor.mOnSurface
          font.weight: Style.fontWeightSemiBold
          elide: Text.ElideNone
        }

        ResourceLine {
          iconName: "cpu"
          labelText: panelRoot.tr("cores")
          valueText: String(SystemStatService.nproc || "--")
        }

        ResourceLine {
          iconName: "activity"
          labelText: panelRoot.tr("loadAverage")
          valueText: SystemStatService.loadAvg1.toFixed(2) + " / " + SystemStatService.loadAvg5.toFixed(2) + " / " + SystemStatService.loadAvg15.toFixed(2)
        }

        ResourceLine {
          iconName: "database"
          labelText: panelRoot.tr("swap")
          valueText: panelRoot.formatGb(SystemStatService.swapGb) + " / " + panelRoot.formatGb(SystemStatService.swapTotalGb)
        }

        ResourceLine {
          iconName: "device-desktop"
          labelText: panelRoot.tr("system")
          valueText: HostService.osPretty || "Linux"
        }
      }
    }
  }
}
