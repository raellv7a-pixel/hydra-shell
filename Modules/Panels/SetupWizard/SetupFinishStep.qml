import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Hydra
import qs.Widgets

NScrollView {
  id: root
  property bool telemetryOnly: false
  property bool telemetryEnabled: false
  property string monitorSummary: ""
  property string styleSummary: ""
  property string colorsSummary: ""
  property string controlsSummary: ""
  signal telemetrySelected(bool enabled)

  readonly property var intelligenceAgents: IntelligenceService.agents || []
  readonly property var presentAgents: root.intelligenceAgents.filter(agent => agent && agent.present === true)
  readonly property var wiredAgents: root.intelligenceAgents.filter(agent => agent && agent.wired === true)
  readonly property bool allPresentWired: root.presentAgents.length > 0 && root.presentAgents.every(agent => agent.wired === true)
  readonly property string agentNames: root.presentAgents.map(agent => agent && agent.name ? agent.name : (agent ? agent.id : "")).filter(name => name !== "").join(", ")
  property bool agentsConsent: false

  Component.onCompleted: {
    if (root.telemetryOnly)
      return;
    IntelligenceService.refresh();
    root.syncAgentsConsent();
  }

  Connections {
    target: IntelligenceService
    function onAgentsChanged() {
      if (!IntelligenceService.actionBusy)
        root.syncAgentsConsent();
    }
    function onStatusLoadingChanged() {
      if (!IntelligenceService.statusLoading)
        root.syncAgentsConsent();
    }
  }

  function syncAgentsConsent() {
    root.agentsConsent = root.allPresentWired;
  }

  function toggleAgents(connect) {
    root.agentsConsent = connect;
    if (connect) {
      const ids = root.presentAgents.filter(agent => !agent.wired).map(agent => agent.id);
      if (ids.length > 0)
        IntelligenceService.wireAgents(ids);
    } else {
      const ids = root.wiredAgents.map(agent => agent.id);
      if (ids.length > 0)
        IntelligenceService.unwireAgents(ids);
    }
  }

  horizontalPolicy: ScrollBar.AlwaysOff
  verticalPolicy: ScrollBar.AlwaysOff

  ColumnLayout {
    width: root.availableWidth
    spacing: Style.marginXL

    NIcon {
      icon: root.telemetryOnly ? "shield-check" : "circle-check"
      pointSize: Style.fontSizeXXXL * 1.5
      color: HydraColor.mPrimary
      Layout.topMargin: Style.marginM
    }
    NText {
      text: I18n.tr(root.telemetryOnly ? "setup.hydra.privacy-title" : "setup.hydra.ready-title")
      pointSize: Style.fontSizeXXXL
      font.weight: Style.fontWeightBold
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
    }
    NText {
      text: I18n.tr(root.telemetryOnly ? "setup.hydra.privacy-description" : "setup.hydra.ready-description")
      color: HydraColor.mOnSurfaceVariant
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
    }

    ColumnLayout {
      visible: !root.telemetryOnly
      Layout.fillWidth: true
      spacing: Style.marginXL
      Repeater {
        model: [
          { key: "displays", icon: "device-desktop", value: root.monitorSummary },
          { key: "style", icon: "palette", value: root.styleSummary },
          { key: "colors", icon: "color-picker", value: root.colorsSummary },
          { key: "controls", icon: "keyboard", value: root.controlsSummary }
        ]
        delegate: RowLayout {
          required property var modelData
          Layout.fillWidth: true
          spacing: Style.marginL
          NIcon { icon: modelData.icon; color: HydraColor.mPrimary; pointSize: Style.fontSizeXL }
          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXS
            NText { text: I18n.tr("setup.hydra.summary-" + modelData.key); color: HydraColor.mOnSurfaceVariant }
            NText { text: modelData.value; Layout.fillWidth: true; wrapMode: Text.WordWrap; font.weight: Style.fontWeightMedium }
          }
        }
      }
    }

    ColumnLayout {
      visible: !root.telemetryOnly
      Layout.fillWidth: true
      spacing: Style.marginS

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NIcon {
          icon: "sparkles"
          pointSize: Style.fontSizeL
          color: HydraColor.mPrimary
        }

        NText {
          Layout.fillWidth: true
          wrapMode: Text.WordWrap
          text: I18n.tr("setup.hydra.intelligence-title")
          font.weight: Style.fontWeightSemiBold
          pointSize: Style.fontSizeL
        }
      }

      NText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.tr("setup.hydra.intelligence-description")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
      }

      RowLayout {
        visible: IntelligenceService.statusLoading && !IntelligenceService.loaded
        Layout.fillWidth: true
        spacing: Style.marginS

        NBusyIndicator {
          running: IntelligenceService.statusLoading
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NText {
          Layout.fillWidth: true
          wrapMode: Text.WordWrap
          text: I18n.tr("setup.hydra.intelligence-pending")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
        }
      }

      NText {
        Layout.fillWidth: true
        visible: IntelligenceService.loaded
        wrapMode: Text.WrapAnywhere
        text: IntelligenceService.ready ? I18n.tr("setup.hydra.intelligence-ready") : I18n.tr("setup.hydra.intelligence-offline")
        color: IntelligenceService.ready ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
      }

      NToggle {
        Layout.fillWidth: true
        visible: IntelligenceService.ready && root.presentAgents.length > 0
        label: I18n.tr("setup.hydra.intelligence-agents-toggle")
        description: I18n.tr("setup.hydra.intelligence-agents-description", {
                               "agents": root.agentNames
                             })
        checked: root.agentsConsent
        enabled: !IntelligenceService.actionBusy
        onToggled: checked => root.toggleAgents(checked)
      }

      NText {
        Layout.fillWidth: true
        visible: IntelligenceService.actionError !== ""
        wrapMode: Text.WrapAnywhere
        text: IntelligenceService.actionError
        color: HydraColor.mError
        pointSize: Style.fontSizeS
      }
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("setup.hydra.telemetry-label")
      description: I18n.tr("setup.hydra.telemetry-description")
      checked: root.telemetryEnabled
      onToggled: enabled => root.telemetrySelected(enabled)
    }
    NText {
      text: I18n.tr("setup.hydra.change-later")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
    }
  }
}
