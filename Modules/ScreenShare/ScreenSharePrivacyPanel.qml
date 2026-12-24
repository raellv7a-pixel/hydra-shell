import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Modules.MainScreen
import qs.Services.Compositor
import qs.Services.Hardware
import qs.Widgets

SmartPanel {
  id: root

  preferredWidth: Math.round(480 * Style.uiScaleRatio)
  preferredHeight: Math.round(620 * Style.uiScaleRatio)

  readonly property bool controlsAvailable: CompositorService.screencastControlsAvailable
  readonly property bool sourcePresent: PrivacyIndicatorService.umbrielScreenNodePresent
  readonly property bool liveCapture: PrivacyIndicatorService.scrActive
  readonly property var command: CompositorService.screencastCommand
  readonly property string captureStatusText: liveCapture ? I18n.tr("panels.umbriel.sharing-status-live") : sourcePresent ? I18n.tr("panels.umbriel.sharing-status-idle") : I18n.tr("panels.umbriel.sharing-status-none")
  readonly property string unavailableReason: {
    if (!CompositorService.isUmbriel)
      return I18n.tr("panels.umbriel.sharing-unavailable-not-umbriel");
    if (!CompositorService.screencastEventsAvailable)
      return I18n.tr("panels.umbriel.sharing-unavailable-events");
    if (!PrivacyIndicatorService.umbrielScreenNodePresent)
      return I18n.tr("panels.umbriel.sharing-unavailable-source");
    return "";
  }
  readonly property string lastCommandText: {
    if (!command || command.serial <= 0)
      return I18n.tr("panels.umbriel.sharing-no-command");
    var summary = I18n.tr("panels.umbriel.sharing-last-command", {
      "serial": String(command.serial),
      "command": root.commandModeLabel(command.mode)
    });
    const target = CompositorService.screencastTargetLabel;
    if (target)
      summary += " · " + I18n.tr("panels.umbriel.sharing-command-target", {"target": target});
    return summary;
  }
  readonly property var actions: [
    {"id": "share-window"},
    {"id": "share-output"},
    {"id": "follow-window"},
    {"id": "follow-output"},
    {"id": "follow-stop"},
    {"id": "pause"}
  ]

  property string pendingAction: ""
  property string awaitingAction: ""
  property bool awaitingAck: false
  property int awaitingSerial: -1
  property string statusMessage: ""
  property bool statusIsError: false

  onOpened: {
    pendingAction = "";
    if (!awaitingAck) {
      statusMessage = "";
      statusIsError = false;
    }
  }

  onClosed: {
    pendingAction = "";
    if (!awaitingAck) {
      statusMessage = "";
      statusIsError = false;
    }
  }

  onControlsAvailableChanged: {
    if (!controlsAvailable)
      pendingAction = "";
  }

  onSourcePresentChanged: {
    if (!sourcePresent)
      pendingAction = "";
  }

  function actionLabel(actionId) {
    return actionId ? I18n.tr("panels.umbriel.sharing-action-" + actionId + "-label") : "";
  }

  function actionDescription(actionId) {
    return actionId ? I18n.tr("panels.umbriel.sharing-action-" + actionId + "-description") : "";
  }

  function commandModeLabel(mode) {
    switch (mode) {
    case "manual":
      return I18n.tr("panels.umbriel.sharing-command-manual");
    case "follow-window":
      return I18n.tr("panels.umbriel.sharing-command-follow-window");
    case "follow-output":
      return I18n.tr("panels.umbriel.sharing-command-follow-output");
    case "follow-stopped":
      return I18n.tr("panels.umbriel.sharing-command-follow-stopped");
    case "cleared":
      return I18n.tr("panels.umbriel.sharing-command-cleared");
    default:
      return I18n.tr("panels.umbriel.sharing-command-unknown");
    }
  }

  function expectedAck(actionId) {
    switch (actionId) {
    case "share-window":
      return {"mode": "manual", "targetKind": "window"};
    case "share-output":
      return {"mode": "manual", "targetKind": "output"};
    case "follow-window":
      return {"mode": "follow-window", "targetKind": "none"};
    case "follow-output":
      return {"mode": "follow-output", "targetKind": "none"};
    case "follow-stop":
      return {"mode": "follow-stopped", "targetKind": "none"};
    case "pause":
      return {"mode": "cleared", "targetKind": "none"};
    default:
      return null;
    }
  }

  function requestAction(actionId) {
    if (!controlsAvailable || awaitingAck)
      return;
    pendingAction = "";
    if (actionId === "pause") {
      submitAction(actionId);
      return;
    }
    pendingAction = actionId;
  }

  function submitAction(actionId) {
    if (!actionId || !controlsAvailable || awaitingAck)
      return;
    const serial = command ? command.serial : -1;
    pendingAction = "";
    awaitingAction = actionId;
    awaitingSerial = serial;
    awaitingAck = true;
    statusIsError = false;
    statusMessage = I18n.tr("panels.umbriel.sharing-awaiting-ack", {"action": actionLabel(actionId)});
    switch (actionId) {
    case "share-window":
      CompositorService.screencastSetWindow("");
      break;
    case "share-output":
      CompositorService.screencastSetOutput("");
      break;
    case "follow-window":
      CompositorService.screencastFollowWindow();
      break;
    case "follow-output":
      CompositorService.screencastFollowOutput();
      break;
    case "follow-stop":
      CompositorService.screencastFollowStop();
      break;
    case "pause":
      CompositorService.screencastPause();
      break;
    default:
      awaitingAck = false;
      awaitingAction = "";
      awaitingSerial = -1;
      return;
    }
    ackTimer.restart();
  }

  Connections {
    target: CompositorService
    function onScreencastCommandChanged() {
      if (!root.awaitingAck)
        return;
      const command = CompositorService.screencastCommand;
      const serial = command ? command.serial : -1;
      // Serial zero is only the initial placeholder, never a command event.
      if (serial <= 0 || serial <= root.awaitingSerial)
        return;
      const expected = root.expectedAck(root.awaitingAction);
      if (!expected || command.mode !== expected.mode || command.targetKind !== expected.targetKind)
        return;
      root.awaitingAck = false;
      root.awaitingAction = "";
      root.awaitingSerial = -1;
      ackTimer.stop();
      root.statusIsError = false;
      root.statusMessage = I18n.tr("panels.umbriel.sharing-ack-event", {"serial": String(serial)});
    }
  }

  Timer {
    id: ackTimer
    interval: 5000
    repeat: false
    onTriggered: {
      if (!root.awaitingAck)
        return;
      const action = root.awaitingAction;
      root.awaitingAck = false;
      root.awaitingAction = "";
      root.awaitingSerial = -1;
      root.statusIsError = true;
      root.statusMessage = I18n.tr("panels.umbriel.sharing-ack-timeout", {"action": root.actionLabel(action)});
    }
  }

  panelContent: Rectangle {
    id: panelContent
    color: "transparent"

    NScrollView {
      id: scrollView
      anchors.fill: parent
      anchors.margins: Style.marginL
      horizontalPolicy: ScrollBar.AlwaysOff
      verticalPolicy: ScrollBar.AsNeeded
      Connections {
        target: root
        function onPendingActionChanged() {
          if (root.pendingAction)
            scrollView.contentItem.contentY = 0;
        }
        function onAwaitingAckChanged() {
          if (root.awaitingAck)
            scrollView.contentItem.contentY = 0;
        }
      }

      ColumnLayout {
        width: scrollView.availableWidth
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.sharing-panel-title")
          pointSize: Style.fontSizeXL
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NBox {
          Layout.fillWidth: true
          Layout.preferredHeight: statusColumn.implicitHeight + Style.margin2M

          ColumnLayout {
            id: statusColumn
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginS

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS

              NIcon {
                icon: root.liveCapture ? "screen-share" : "screen-share-off"
                color: root.liveCapture ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeL
              }

              NText {
                Layout.fillWidth: true
                text: root.captureStatusText
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NText {
              Layout.fillWidth: true
              visible: root.liveCapture && PrivacyIndicatorService.scrApps.length > 0
              text: PrivacyIndicatorService.scrApps.join(", ")
              textFormat: Text.PlainText
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              text: root.lastCommandText
              textFormat: Text.PlainText
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.sharing-scope-global")
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.sharing-no-capability-note")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: !root.controlsAvailable
          text: I18n.tr("panels.umbriel.sharing-controls-unavailable", {"reason": root.unavailableReason})
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: root.statusMessage !== ""
          text: root.statusMessage
          color: root.statusIsError ? HydraColor.mError : HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NBox {
          Layout.fillWidth: true
          visible: root.pendingAction !== ""
          Layout.preferredHeight: confirmColumn.implicitHeight + Style.margin2M

          ColumnLayout {
            id: confirmColumn
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginS

            NText {
              Layout.fillWidth: true
              text: I18n.tr("panels.umbriel.sharing-confirm-title")
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              text: !root.pendingAction ? "" : I18n.tr("panels.umbriel.sharing-confirm-body", {
                "action": root.actionLabel(root.pendingAction),
                "description": root.actionDescription(root.pendingAction)
              })
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS

              NButton {
                Layout.fillWidth: true
                text: I18n.tr("panels.umbriel.sharing-confirm-cancel")
                backgroundColor: HydraColor.mSurfaceContainerHigh
                textColor: HydraColor.mOnSurface
                onClicked: root.pendingAction = ""
              }

              NButton {
                Layout.fillWidth: true
                text: I18n.tr("panels.umbriel.sharing-confirm-submit")
                enabled: root.controlsAvailable && !root.awaitingAck
                onClicked: root.submitAction(root.pendingAction)
              }
            }
          }
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.sharing-actions-heading")
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginM

          Repeater {
            model: root.actions

            ColumnLayout {
              id: actionDelegate
              required property var modelData
              Layout.fillWidth: true
              spacing: Style.marginXS

              readonly property string actionId: modelData.id

              NButton {
                Layout.fillWidth: true
                text: root.actionLabel(actionDelegate.actionId)
                enabled: root.controlsAvailable && !root.awaitingAck && (root.pendingAction === "" || actionDelegate.actionId === "pause")
                onClicked: root.requestAction(actionDelegate.actionId)
              }

              NText {
                Layout.fillWidth: true
                text: root.actionDescription(actionDelegate.actionId)
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }
        }
      }
    }
  }
}
