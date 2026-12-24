import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import Quickshell.Io
import Quickshell.Widgets
import qs.Services.System
DashboardCard {
  id: processUsageCard

  styleKey: "performance"
  color: panelRoot.m3SurfaceContainerHigh
  radius: Style.radiusS
  property bool hasSample: false
  readonly property real highestValue: processModel.count > 0 ? Math.max(0.01, Number(processModel.get(0).usage[panelRoot.processUsageMetric] || 0)) : 1
  readonly property int currentMetricIndex: panelRoot.processUsageMetric === "ram" ? 1 : (panelRoot.processUsageMetric === "gpu" ? 2 : 0)
  readonly property var metricTabs: [
    {
      "key": "cpu",
      "label": panelRoot.tr("cpu"),
      "icon": "cpu"
    },
    {
      "key": "ram",
      "label": panelRoot.tr("ram"),
      "icon": "device-desktop-analytics"
    },
    {
      "key": "gpu",
      "label": panelRoot.tr("gpu"),
      "icon": "device-desktop"
    }
  ]

  function selectMetric(index) {
    panelRoot.processUsageMetric = index === 1 ? "ram" : (index === 2 ? "gpu" : "cpu");
  }


  function refreshModel() {
    const rows = panelRoot.rankedProcessUsageRows();
    for (let targetIndex = 0; targetIndex < rows.length; targetIndex++) {
      let sourceIndex = -1;
      for (let currentIndex = targetIndex; currentIndex < processModel.count; currentIndex++) {
        if (processModel.get(currentIndex).usage.processName === rows[targetIndex].processName) {
          sourceIndex = currentIndex;
          break;
        }
      }

      if (sourceIndex < 0)
        processModel.insert(targetIndex, {
                              "usage": rows[targetIndex]
                            });
      else if (sourceIndex !== targetIndex)
        processModel.move(sourceIndex, targetIndex, 1);

      processModel.setProperty(targetIndex, "usage", rows[targetIndex]);
    }

    while (processModel.count > rows.length)
      processModel.remove(processModel.count - 1);
  }

  Component.onCompleted: {
    hasSample = panelRoot.processUsageRows && panelRoot.processUsageRows.length > 0;
    refreshModel();
  }

  Connections {
    target: panelRoot
    function onProcessUsageRowsChanged() {
      processUsageCard.hasSample = true;
      processUsageCard.refreshModel();
    }
    function onProcessUsageMetricChanged() {
      processUsageCard.refreshModel();
    }
  }

  ListModel {
    id: processModel
    dynamicRoles: true
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 0

        NText {
          Layout.fillWidth: true
          text: panelRoot.tr("applicationUsage")
          color: HydraColor.mOnSurface
          font.weight: Style.fontWeightSemiBold
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: panelRoot.tr("applicationUsageSubtitle")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeXS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NIcon {
        icon: "activity"
        pointSize: Style.fontSizeL
        color: HydraColor.mPrimary
      }
    }

    DashboardTabs {
      Layout.preferredHeight: Math.round(30 * panelRoot.panelUnit)
      entries: processUsageCard.metricTabs
      currentIndex: processUsageCard.currentMetricIndex
      motionActive: processUsageCard.motionActive
      onActivated: index => processUsageCard.selectMetric(index)
    }

    ListView {
      id: processList
      Layout.fillWidth: true
      Layout.fillHeight: true
      visible: processModel.count > 0
      model: processModel
      spacing: Style.marginXXS
      interactive: contentHeight > height
      clip: true

      delegate: Rectangle {
        id: processRow

        required property var usage
        required property int index

        width: ListView.view.width
        height: Math.max(Math.round(44 * panelRoot.panelUnit), (ListView.view.height - Math.max(0, processModel.count - 1) * processList.spacing) / Math.max(1, processModel.count))
        radius: Style.radiusS
        color: panelRoot.m3SurfaceContainerHighest
        readonly property real metricValue: Number(usage[panelRoot.processUsageMetric] || 0)
        readonly property real metricRatio: panelRoot.clamp(metricValue / processUsageCard.highestValue, 0, 1)

        RowLayout {
          anchors.fill: parent
          anchors.margins: Style.marginS
          spacing: Style.marginS

          Rectangle {
            Layout.preferredWidth: Math.round(30 * panelRoot.panelUnit)
            Layout.preferredHeight: Layout.preferredWidth
            radius: Style.radiusS
            color: Qt.alpha(HydraColor.mPrimary, 0.12)

            IconImage {
              anchors.fill: parent
              anchors.margins: Style.marginXS
              source: ThemeIcons.iconFromName(processRow.usage.icon, "application-x-executable")
              asynchronous: true
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: processRow.usage.displayName
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                elide: Text.ElideRight
              }

              NText {
                text: panelRoot.processUsageValue(processRow.usage, panelRoot.processUsageMetric)
                color: HydraColor.mPrimary
                pointSize: Style.fontSizeS
                font.family: Settings.data.ui.fontFixed
                font.weight: Style.fontWeightSemiBold
              }
            }

            Item {
              Layout.fillWidth: true
              Layout.preferredHeight: Math.max(4, Math.round(5 * panelRoot.panelUnit))

              Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Qt.alpha(HydraColor.mOutline, 0.16)
              }

              Rectangle {
                width: parent.width * processRow.metricRatio
                height: parent.height
                radius: height / 2
                color: HydraColor.mPrimary

                Behavior on width {
                  enabled: processUsageCard.motionActive
                  NumberAnimation {
                    duration: Style.animationNormal
                    easing.type: Easing.OutCubic
                  }
                }
              }
            }
          }
        }
      }

      displaced: Transition {
        NumberAnimation {
          properties: "y"
          duration: processUsageCard.motionActive ? Style.animationNormal : 0
          easing.type: Easing.OutCubic
        }
      }
    }

    Item {
      visible: processModel.count === 0
      Layout.fillWidth: true
      Layout.fillHeight: true

      RowLayout {
        anchors.centerIn: parent
        spacing: Style.marginS

        NIcon {
          icon: "hourglass-empty"
          pointSize: Style.fontSizeL
          color: HydraColor.mOnSurfaceVariant
        }

        NText {
          Layout.maximumWidth: Math.round(210 * panelRoot.panelUnit)
          text: processUsageCard.hasSample ? (panelRoot.processUsageMetric === "gpu" ? panelRoot.tr("noGpuProcesses") : panelRoot.tr("noActiveProcesses")) : panelRoot.tr("processCollecting")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          horizontalAlignment: Text.AlignHCenter
        }
      }
    }
  }
}
