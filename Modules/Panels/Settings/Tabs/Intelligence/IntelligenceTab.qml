pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Modules.Panels.Settings.Tabs.Umbriel
import qs.Services.Hydra
import qs.Widgets

ColumnLayout {
  id: root

  readonly property var service: IntelligenceService
  property bool askAttempted: false
  readonly property var failedChecks: service.health.filter(check => check.ok !== true)
  property bool resumeAttempted: false
  property string pendingWireId: ""
  property string pendingUnwireId: ""
  property string pendingAgentText: ""
  property string confirmKind: ""
  property string selectedAgentId: ""
  property string queuedAgentText: ""
  readonly property var agentOptions: (root.service.agents || []).map(agent => ({
                                                                                 "key": String(agent.id || ""),
                                                                                 "name": String(agent.name || agent.id || "") + (agent.present === true ? "" : " (" + I18n.tr("panels.intelligence.agent-missing") + ")")
                                                                               }))

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: {
    root.service.refresh();
    root.ensureSelectedAgent();
    root.applyPendingRequests();
  }

  onVisibleChanged: {
    if (root.visible)
      root.applyPendingRequests();
  }

  Connections {
    target: root.service

    function onAskRequested(text) {
      if (!root.visible)
        return;
      root.service.takePendingAsk();
      askInput.text = text;
      root.askAttempted = true;
      root.service.ask(text);
    }

    function onAgentConsentRequested(text) {
      if (!root.visible)
        return;
      root.service.takePendingAgent();
      agentInput.text = text;
      root.promptAgentWhenReady(text);
    }

    function onAgentsChanged() {
      root.ensureSelectedAgent();
      root.flushQueuedAgent();
    }

    function onLoadedChanged() {
      root.ensureSelectedAgent();
      root.flushQueuedAgent();
    }
  }

  function ensureSelectedAgent() {
    const agents = root.service.agents || [];
    if (agents.length === 0) {
      root.selectedAgentId = "";
      return;
    }
    if (root.selectedAgentId !== "" && agents.some(agent => agent.id === root.selectedAgentId))
      return;
    const preferred = agents.find(agent => agent.wired === true && agent.present === true) || agents.find(agent => agent.present === true) || agents[0];
    root.selectedAgentId = preferred && preferred.id ? String(preferred.id) : "";
  }

  function selectedAgentName() {
    const agents = root.service.agents || [];
    const selected = agents.find(agent => agent.id === root.selectedAgentId);
    return root.agentLabel(selected);
  }

  function flushQueuedAgent() {
    if (root.queuedAgentText === "" || !root.service.loaded)
      return;
    if (root.selectedAgentId === "")
      return;
    const text = root.queuedAgentText;
    root.queuedAgentText = "";
    root.promptAgent(text);
  }

  function promptAgentWhenReady(text) {
    const value = String(text || "").trim();
    if (value === "")
      return;
    root.ensureSelectedAgent();
    if (root.service.loaded && root.selectedAgentId !== "") {
      root.queuedAgentText = "";
      root.promptAgent(value);
      return;
    }
    root.queuedAgentText = value;
    if (!root.service.loaded && !root.service.statusLoading)
      root.service.refresh();
  }

  function agentLabel(agent) {
    if (!agent)
      return "";
    if (agent.name && String(agent.name).trim() !== "")
      return String(agent.name);
    return String(agent.id || "");
  }

  function taskStateLabel(state) {
    const value = String(state || "");
    if (value === "open")
      return I18n.tr("panels.intelligence.state-open");
    if (value === "in_progress")
      return I18n.tr("panels.intelligence.state-in-progress");
    if (value === "done")
      return I18n.tr("panels.intelligence.state-done");
    if (value === "interrupted")
      return I18n.tr("panels.intelligence.state-interrupted");
    return value;
  }

  function submitAsk() {
    if (root.service.askBusy || !root.service.ready)
      return;
    const text = askInput.text.trim();
    if (text === "")
      return;
    root.askAttempted = true;
    root.service.ask(text);
  }

  function promptAgent(text) {
    const value = String(text || "").trim();
    if (value === "" || root.selectedAgentId === "")
      return;
    root.pendingWireId = "";
    root.pendingUnwireId = "";
    root.pendingAgentText = value;
    root.confirmKind = "agent";
    confirmDialog.ask(I18n.tr("panels.intelligence.agent-confirm-title"), I18n.tr("panels.intelligence.agent-confirm-body", {
                                                                                    "agent": root.selectedAgentName(),
                                                                                    "text": value
                                                                                  }), I18n.tr("panels.intelligence.agent-confirm-action"), true);
  }

  function requestAgent() {
    root.promptAgent(agentInput.text);
  }

  function requestWire(agent) {
    if (!agent || agent.wired || !agent.present || root.service.actionBusy)
      return;
    root.pendingWireId = agent.id;
    root.pendingUnwireId = "";
    root.pendingAgentText = "";
    root.confirmKind = "wire";
    confirmDialog.ask(I18n.tr("panels.intelligence.connect-title"), I18n.tr("panels.intelligence.connect-body", {
                                                                                "agent": root.agentLabel(agent)
                                                                              }), I18n.tr("panels.intelligence.connect-action"), false);
  }

  function requestUnwire(agent) {
    if (!agent || !agent.wired || root.service.actionBusy)
      return;
    root.pendingUnwireId = agent.id;
    root.pendingWireId = "";
    root.pendingAgentText = "";
    root.confirmKind = "unwire";
    confirmDialog.ask(I18n.tr("panels.intelligence.disconnect-title"), I18n.tr("panels.intelligence.disconnect-body", {
                                                                                   "agent": root.agentLabel(agent)
                                                                                 }), I18n.tr("panels.intelligence.disconnect-action"), true);
  }

  function clearPending() {
    root.pendingWireId = "";
    root.pendingUnwireId = "";
    root.pendingAgentText = "";
    root.confirmKind = "";
  }

  function confirmAction() {
    if (root.confirmKind === "wire" && root.pendingWireId !== "") {
      root.service.wireAgent(root.pendingWireId);
    } else if (root.confirmKind === "unwire" && root.pendingUnwireId !== "") {
      root.service.unwireAgent(root.pendingUnwireId);
    } else if (root.confirmKind === "agent" && root.pendingAgentText !== "") {
      root.service.agent(root.pendingAgentText, true, root.selectedAgentId);
    }
    root.clearPending();
  }

  function applyPendingRequests() {
    const pendingAsk = root.service.takePendingAsk();
    if (pendingAsk !== "") {
      askInput.text = pendingAsk;
      root.askAttempted = true;
      root.service.ask(pendingAsk);
    }
    const pendingAgent = root.service.takePendingAgent();
    if (pendingAgent !== "") {
      agentInput.text = pendingAgent;
      root.promptAgentWhenReady(pendingAgent);
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.intelligence.ask-title")
    icon: "message"
    description: I18n.tr("panels.intelligence.ask-description")

    NTextInput {
      id: askInput
      Layout.fillWidth: true
      label: I18n.tr("panels.intelligence.ask-label")
      placeholderText: I18n.tr("panels.intelligence.ask-placeholder")
      inputIconName: "message"
      onAccepted: root.submitAsk()
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NBusyIndicator {
        Layout.alignment: Qt.AlignVCenter
        running: root.service.askBusy
        visible: running
        size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.askBusy
        wrapMode: Text.WordWrap
        text: I18n.tr("panels.intelligence.ask-busy")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
      }

      Item {
        Layout.fillWidth: true
        visible: !root.service.askBusy
      }

      NButton {
        icon: "message"
        text: I18n.tr("panels.intelligence.ask-button")
        activeFocusOnTab: true
        enabled: !root.service.askBusy && root.service.ready && askInput.text.trim() !== ""
        onClicked: root.submitAsk()
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.askError !== ""
      wrapMode: Text.WrapAnywhere
      text: root.service.askError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
    }

    NBox {
      Layout.fillWidth: true
      visible: root.service.askOutput !== "" || (root.askAttempted && !root.service.askBusy && root.service.askError === "")
      implicitHeight: askContent.implicitHeight + Style.marginL * 2

      ColumnLayout {
        id: askContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.marginL
        spacing: 0

        NText {
          Layout.fillWidth: true
          visible: root.service.askOutput !== ""
          wrapMode: Text.WrapAnywhere
          text: root.service.askOutput
          pointSize: Style.fontSizeS
        }

        NText {
          Layout.fillWidth: true
          visible: root.service.askOutput === ""
          wrapMode: Text.WordWrap
          text: I18n.tr("panels.intelligence.ask-empty")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
        }
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.intelligence.status-title")
    icon: "shield-check"
    description: I18n.tr("panels.intelligence.status-description")

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NBusyIndicator {
        Layout.alignment: Qt.AlignVCenter
        running: root.service.statusLoading
        visible: running
        size: Math.round(Style.baseWidgetSize * 0.6 * Style.uiScaleRatio)
      }

      NIcon {
        Layout.alignment: Qt.AlignVCenter
        visible: !root.service.statusLoading
        icon: root.service.ready ? "circle-check" : "alert-triangle"
        color: root.service.ready ? HydraColor.mPrimary : HydraColor.mError
        pointSize: Style.fontSizeL
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          wrapMode: Text.WordWrap
          text: root.service.statusLoading ? I18n.tr("panels.intelligence.checking") : (root.service.ready ? I18n.tr("panels.intelligence.ready") : I18n.tr("panels.intelligence.not-ready"))
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
        }

        NText {
          Layout.fillWidth: true
          visible: root.service.vault !== ""
          wrapMode: Text.WrapAnywhere
          text: I18n.tr("panels.intelligence.vault", {
                          "path": root.service.vault
                        })
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
        }
      }

      NButton {
        icon: "refresh"
        text: I18n.tr("panels.intelligence.refresh")
        outlined: true
        activeFocusOnTab: true
        enabled: !root.service.statusLoading && !root.service.actionBusy
        onClicked: root.service.refresh()
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.statusError !== ""
      wrapMode: Text.WrapAnywhere
      text: root.service.statusError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM
      visible: root.service.loaded

      NText {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: I18n.tr("panels.intelligence.prowl-label")
        color: HydraColor.mOnSurfaceVariant
      }

      NIcon {
        Layout.alignment: Qt.AlignVCenter
        icon: root.service.prowl ? "circle-check" : "alert-triangle"
        color: root.service.prowl ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
      }

      NText {
        wrapMode: Text.WordWrap
        text: root.service.prowl ? I18n.tr("panels.intelligence.prowl-available") : I18n.tr("panels.intelligence.prowl-unavailable")
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.topMargin: Style.marginS
      visible: root.failedChecks.length > 0
      text: I18n.tr("panels.intelligence.health-title")
      font.weight: Style.fontWeightSemiBold
      color: HydraColor.mOnSurfaceVariant
    }

    Repeater {
      model: root.failedChecks

      delegate: RowLayout {
        id: healthRow
        required property var modelData

        Layout.fillWidth: true
        spacing: Style.marginS

        NIcon {
          Layout.alignment: Qt.AlignTop
          icon: healthRow.modelData.ok === true ? "circle-check" : "alert-triangle"
          color: healthRow.modelData.ok === true ? HydraColor.mPrimary : HydraColor.mError
          pointSize: Style.fontSizeS
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: String(healthRow.modelData.name || "")
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightMedium
          }

          NText {
            Layout.fillWidth: true
            visible: String(healthRow.modelData.detail || "") !== ""
            wrapMode: Text.WrapAnywhere
            text: String(healthRow.modelData.detail || "")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeXS
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.loaded && root.service.ready && root.service.health.length === 0
      wrapMode: Text.WordWrap
      text: I18n.tr("panels.intelligence.health-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NButton {
        icon: "refresh"
        text: I18n.tr("panels.intelligence.reindex")
        activeFocusOnTab: true
        enabled: !root.service.actionBusy
        onClicked: root.service.reindex()
      }

      NBusyIndicator {
        Layout.alignment: Qt.AlignVCenter
        running: root.service.actionBusy && root.service.activeAction === "index"
        visible: running
        size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.service.actionMessage !== ""
        wrapMode: Text.WordWrap
        text: root.service.actionMessage
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeS
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.actionError !== ""
      wrapMode: Text.WrapAnywhere
      text: root.service.actionError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.intelligence.diagnostic-title")
    icon: "stethoscope"
    description: I18n.tr("panels.intelligence.diagnostic-description")

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NButton {
        icon: "stethoscope"
        text: I18n.tr("panels.intelligence.diagnose")
        outlined: true
        activeFocusOnTab: true
        enabled: !root.service.actionBusy
        onClicked: root.service.diagnose()
      }

      NBusyIndicator {
        Layout.alignment: Qt.AlignVCenter
        running: root.service.actionBusy && root.service.activeAction === "doctor"
        visible: running
        size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
      }

      Item {
        Layout.fillWidth: true
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.doctorError !== ""
      wrapMode: Text.WrapAnywhere
      text: root.service.doctorError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
    }

    NBox {
      Layout.fillWidth: true
      visible: root.service.doctorOutput !== "" || (root.service.loaded && root.service.doctorError === "" && !root.service.actionBusy)
      implicitHeight: diagnosticContent.implicitHeight + Style.marginL * 2

      ColumnLayout {
        id: diagnosticContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.marginL
        spacing: 0

        NText {
          Layout.fillWidth: true
          visible: root.service.doctorOutput === ""
          wrapMode: Text.WordWrap
          text: I18n.tr("panels.intelligence.diagnostic-empty")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
        }

        NText {
          Layout.fillWidth: true
          visible: root.service.doctorOutput !== ""
          wrapMode: Text.WrapAnywhere
          text: root.service.doctorOutput
          family: Settings.data.ui.fontFixed
          pointSize: Style.fontSizeS
        }
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.intelligence.agent-title")
    icon: "terminal"
    description: I18n.tr("panels.intelligence.agent-description")

    NText {
      Layout.fillWidth: true
      visible: root.service.loaded && (root.service.agents || []).length === 0
      wrapMode: Text.WordWrap
      text: I18n.tr("panels.intelligence.agent-none")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
    }

    NComboBox {
      Layout.fillWidth: true
      visible: root.agentOptions.length > 0
      label: I18n.tr("panels.intelligence.agent-select-label")
      description: I18n.tr("panels.intelligence.agent-select-description")
      model: root.agentOptions
      currentKey: root.selectedAgentId
      onSelected: key => root.selectedAgentId = key
    }

    NTextInput {
      id: agentInput
      Layout.fillWidth: true
      label: I18n.tr("panels.intelligence.agent-label")
      placeholderText: I18n.tr("panels.intelligence.agent-placeholder")
      inputIconName: "terminal"
      onAccepted: root.requestAgent()
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      Item {
        Layout.fillWidth: true
      }

      NButton {
        icon: "terminal"
        text: I18n.tr("panels.intelligence.agent-button")
        activeFocusOnTab: true
        enabled: root.service.ready && root.selectedAgentId !== "" && agentInput.text.trim() !== ""
        onClicked: root.requestAgent()
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.intelligence.agents-title")
    icon: "plug-connected"
    description: I18n.tr("panels.intelligence.agents-description")

    NText {
      Layout.fillWidth: true
      visible: root.service.loaded && root.service.agents.length === 0
      wrapMode: Text.WordWrap
      text: I18n.tr("panels.intelligence.agents-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
    }

    Repeater {
      model: root.service.agents

      delegate: RowLayout {
        id: agentRow
        required property var modelData

        Layout.fillWidth: true
        spacing: Style.marginM

        NIcon {
          Layout.alignment: Qt.AlignVCenter
          icon: agentRow.modelData.wired ? "plug-connected" : "plug-connected-x"
          color: agentRow.modelData.wired ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeL
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: root.agentLabel(agentRow.modelData)
            font.weight: Style.fontWeightMedium
          }

          NText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            text: [agentRow.modelData.id, agentRow.modelData.wired ? I18n.tr("panels.intelligence.agent-wired") : I18n.tr("panels.intelligence.agent-unwired"), agentRow.modelData.present ? I18n.tr("panels.intelligence.agent-present") : I18n.tr("panels.intelligence.agent-missing")].join(" · ")
          }
        }

        NButton {
          Layout.alignment: Qt.AlignVCenter
          text: agentRow.modelData.wired ? I18n.tr("panels.intelligence.disconnect") : I18n.tr("panels.intelligence.connect")
          icon: agentRow.modelData.wired ? "plug-connected-x" : "plug-connected"
          outlined: true
          backgroundColor: agentRow.modelData.wired ? HydraColor.mError : HydraColor.mPrimary
          activeFocusOnTab: true
          enabled: !root.service.actionBusy && (agentRow.modelData.wired || agentRow.modelData.present)
          onClicked: {
            if (agentRow.modelData.wired)
              root.requestUnwire(agentRow.modelData);
            else
              root.requestWire(agentRow.modelData);
          }
        }
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.intelligence.tasks-title")
    icon: "list-check"
    description: I18n.tr("panels.intelligence.tasks-description")

    NText {
      Layout.fillWidth: true
      visible: root.service.loaded && root.service.tasks.length === 0
      wrapMode: Text.WordWrap
      text: I18n.tr("panels.intelligence.tasks-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.tasksError !== ""
      wrapMode: Text.WrapAnywhere
      text: root.service.tasksError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
    }

    Repeater {
      model: root.service.tasks

      delegate: RowLayout {
        id: taskRow
        required property var modelData

        Layout.fillWidth: true
        spacing: Style.marginM

        NIcon {
          Layout.alignment: Qt.AlignVCenter
          icon: "list-check"
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeM
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: String(taskRow.modelData.title || taskRow.modelData.id || "")
            font.weight: Style.fontWeightMedium
          }

          NText {
            Layout.fillWidth: true
            wrapMode: Text.WrapAnywhere
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            text: String(taskRow.modelData.id || "") + (String(taskRow.modelData.state || "") !== "" ? " · " + root.taskStateLabel(taskRow.modelData.state) : "")
          }
        }

        NBusyIndicator {
          Layout.alignment: Qt.AlignVCenter
          running: root.service.resumeBusy && root.service.resumingId === String(taskRow.modelData.id || "")
          visible: running
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NButton {
          Layout.alignment: Qt.AlignVCenter
          text: I18n.tr("panels.intelligence.resume")
          icon: "player-play"
          outlined: true
          activeFocusOnTab: true
          enabled: !root.service.resumeBusy && String(taskRow.modelData.id || "") !== ""
          onClicked: {
            root.resumeAttempted = true;
            root.service.resume(taskRow.modelData.id);
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.service.resumeError !== ""
      wrapMode: Text.WrapAnywhere
      text: root.service.resumeError
      color: HydraColor.mError
      pointSize: Style.fontSizeS
    }

    NBox {
      Layout.fillWidth: true
      visible: root.service.resumeOutput !== "" || (root.resumeAttempted && !root.service.resumeBusy && root.service.resumeError === "")
      implicitHeight: resumeContent.implicitHeight + Style.marginL * 2

      ColumnLayout {
        id: resumeContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.marginL
        spacing: 0

        NText {
          Layout.fillWidth: true
          visible: root.service.resumeOutput !== ""
          wrapMode: Text.WrapAnywhere
          text: root.service.resumeOutput
          pointSize: Style.fontSizeS
        }

        NText {
          Layout.fillWidth: true
          visible: root.service.resumeOutput === ""
          wrapMode: Text.WordWrap
          text: I18n.tr("panels.intelligence.resume-empty")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
        }
      }
    }
  }

  UmbrielAccessConfirmDialog {
    id: confirmDialog
    onConfirmed: root.confirmAction()
    onCancelled: root.clearPending()
  }
}
