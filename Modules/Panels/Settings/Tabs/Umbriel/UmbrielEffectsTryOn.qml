pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  property var entry: null
  property string kind: ""
  property string slot: ""
  property bool slotLocked: false
  property string slotOwner: ""
  property int timeoutSeconds: 20

  property var status: ({})
  property bool busy: false
  property string activeAction: ""
  property string errorText: ""
  property string statusError: ""
  property string noticeText: ""

  readonly property string script: Quickshell.shellDir + "/Scripts/python/umbriel_effects_tryon.py"
  readonly property bool umbrielSession: typeof CompositorService !== "undefined" && CompositorService.isUmbriel
  readonly property bool effectivelyVisible: root.visible && (!Window.window || Window.window.visible)
  readonly property bool entryInstalled: root.entry !== null && root.entry !== undefined &&
    String(root.entry.source || "") === "installed"
  readonly property string entryShader: root.entry
    ? String(root.entry.shader || (root.entry.preset && root.entry.preset.shader) || "") : ""
  readonly property bool shaderReady: root.entryInstalled && root.entryShader !== "" &&
    root.entry.shaderExists !== false
  readonly property bool compatibleSlot: root.slot !== "" && root.slot !== undefined
  readonly property bool active: root.status && root.status.active === true
  readonly property bool activeForEntry: root.active && root.entryInstalled &&
    String(root.status.presetName || "") === (root.entry ? String(root.entry.name || "") : "") &&
    String(root.status.slot || "") === root.slot
  readonly property int remainingSeconds: root.active
    ? Math.max(0, Math.ceil(Number(root.status.remainingMs || 0) / 1000)) : 0
  readonly property string restoreErrorText: root.status && root.status.restoreError
    ? I18n.tr("panels.umbriel.effectsTryOn.restoreProblem", {
        "error": String(root.status.restoreError)
      }) : ""

  readonly property string unavailableReason: {
    if (!root.umbrielSession)
      return I18n.tr("panels.umbriel.effectsTryOn.unavailableNotUmbriel");
    if (!root.entryInstalled)
      return I18n.tr("panels.umbriel.effectsTryOn.unavailableNotInstalled");
    if (!root.shaderReady)
      return I18n.tr("panels.umbriel.effectsTryOn.unavailableNoShader");
    if (!root.compatibleSlot)
      return I18n.tr("panels.umbriel.effectsTryOn.unavailableNoSlot");
    if (root.slotLocked) {
      return I18n.tr("panels.umbriel.effectsTryOn.unavailableSlotOwned", {
        "slot": root.slotLabel(root.slot),
        "owner": root.slotOwner !== ""
          ? root.slotOwner : I18n.tr("panels.umbriel.effectsLibrary.externalOwnerFallback")
      });
    }
    return "";
  }
  readonly property bool available: root.unavailableReason === ""
  readonly property bool canStart: root.available && !root.busy && !root.active
  readonly property string activeStatusText: {
    if (!root.active) return "";
    const slotText = root.slotLabel(String(root.status.slot || ""));
    const name = String(root.status.presetName || "");
    const seconds = String(root.remainingSeconds);
    if (root.activeForEntry) {
      if (root.remainingSeconds <= 0)
        return I18n.tr("panels.umbriel.effectsTryOn.restoringStatus");
      return I18n.tr("panels.umbriel.effectsTryOn.activeStatus", {
        "name": name, "slot": slotText, "seconds": seconds
      });
    }
    if (root.remainingSeconds <= 0) {
      return I18n.tr("panels.umbriel.effectsTryOn.activeOtherRestoring", {
        "name": name, "slot": slotText
      });
    }
    return I18n.tr("panels.umbriel.effectsTryOn.activeOther", {
      "name": name, "slot": slotText, "seconds": seconds
    });
  }

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  function slotLabel(slotKey) {
    if (slotKey === "screen_cast") return I18n.tr("panels.umbriel.effectsLibrary.slotScreenCast");
    if (slotKey === "window") return I18n.tr("panels.umbriel.effectsLibrary.slotWindow");
    if (slotKey === "screen") return I18n.tr("panels.umbriel.effectsLibrary.slotScreen");
    if (slotKey === "cursor") return I18n.tr("panels.umbriel.effectsLibrary.slotCursor");
    return I18n.tr("panels.umbriel.effectsLibrary.slotBorder");
  }

  function parsePayload(text) {
    const raw = String(text || "").trim();
    if (raw === "") return null;
    try {
      const value = JSON.parse(raw);
      return value && typeof value === "object" ? value : null;
    } catch (error) {
      return null;
    }
  }

  function fallbackMessage(payload, stderrText) {
    if (payload && payload.error) return String(payload.error);
    const text = String(stderrText || "").trim();
    if (text !== "") return text;
    return I18n.tr("panels.umbriel.effectsLibrary.errorGeneric");
  }

  function refreshStatus() {
    if (!root.umbrielSession) {
      root.status = ({});
      root.statusError = "";
      return;
    }
    if (root.busy || statusProcess.running) return;
    statusProcess.superseded = false;
    statusProcess.running = true;
  }

  function handleStatusExit(code) {
    if (root.busy || !root.umbrielSession) return;
    if (statusProcess.superseded) {
      root.refreshStatus();
      return;
    }
    const payload = root.parsePayload(statusOutput.text);
    if (code !== 0 || !payload || payload.ok !== true || typeof payload.active !== "boolean") {
      root.statusError = I18n.tr("panels.umbriel.effectsTryOn.statusError", {
        "error": root.fallbackMessage(payload, statusErrorOutput.text)
      });
      return;
    }
    const wasActive = root.active;
    const previousSession = root.status.sessionId;
    root.status = payload;
    root.statusError = "";
    if (wasActive && !root.active) {
      root.noticeText = payload.restoredAt && !payload.restoreError
        ? I18n.tr("panels.umbriel.effectsTryOn.restoredNotice") : "";
      if (root.noticeText !== "") root.errorText = "";
    } else if (root.active && (payload.sessionId !== previousSession || payload.restoreError ||
        root.remainingSeconds < payload.timeoutSeconds)) {
      // After the first tick only the live countdown should describe the session.
      root.noticeText = "";
    }
  }

  function startTryOn() {
    if (!root.canStart) return;
    root.busy = true;
    root.activeAction = "start";
    root.errorText = "";
    root.statusError = "";
    root.noticeText = "";
    actionProcess.command = [
      "python3", root.script, "start",
      JSON.stringify({
        name: root.entry ? String(root.entry.name || "") : "",
        kind: root.kind,
        slot: root.slot,
        timeoutSeconds: root.timeoutSeconds
      })
    ];
    actionProcess.running = true;
  }

  function stopTryOn() {
    if (root.busy || !root.active) return;
    root.busy = true;
    root.activeAction = "stop";
    root.errorText = "";
    root.statusError = "";
    root.noticeText = "";
    actionProcess.command = ["python3", root.script, "stop", root.status.sessionId];
    actionProcess.running = true;
  }

  function handleActionExit(code) {
    const payload = root.parsePayload(actionOutput.text);
    const succeeded = code === 0 && payload && payload.ok === true;
    if (succeeded) {
      root.status = payload;
      root.errorText = "";
      if (root.activeAction === "stop" && payload.restoredAt && !payload.restoreError) {
        root.noticeText = I18n.tr("panels.umbriel.effectsTryOn.restoredNotice");
      } else if (root.activeAction === "start") {
        root.noticeText = I18n.tr("panels.umbriel.effectsTryOn.startedNotice", {
          "name": String(payload.presetName || (root.entry ? root.entry.name : "")),
          "slot": root.slotLabel(String(payload.slot || root.slot)),
          "seconds": String(payload.timeoutSeconds || root.timeoutSeconds)
        });
      }
    } else {
      root.errorText = I18n.tr("panels.umbriel.effectsTryOn.errorPrefix", {
        "error": root.fallbackMessage(payload, actionErrorOutput.text)
      });
    }
    root.busy = false;
    root.activeAction = "";
    if (!succeeded) root.refreshStatus();
  }

  onBusyChanged: {
    if (root.busy && statusProcess.running) statusProcess.superseded = true;
  }

  Process {
    id: statusProcess
    property bool superseded: false
    command: ["python3", root.script, "status"]
    stdout: StdioCollector { id: statusOutput }
    stderr: StdioCollector { id: statusErrorOutput }
    onExited: code => root.handleStatusExit(code)
  }

  Process {
    id: actionProcess
    command: []
    stdout: StdioCollector { id: actionOutput }
    stderr: StdioCollector { id: actionErrorOutput }
    onExited: code => root.handleActionExit(code)
  }

  Timer {
    interval: 500
    repeat: true
    running: root.effectivelyVisible && root.active && !root.busy
    onTriggered: root.refreshStatus()
  }

  Component.onCompleted: root.refreshStatus()
  onEffectivelyVisibleChanged: {
    if (root.effectivelyVisible)
      root.refreshStatus();
  }
  Component.onDestruction: {
    if (statusProcess.running) statusProcess.running = false;
    if (actionProcess.running) actionProcess.running = false;
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NIcon {
      icon: "flask"
      color: Luminous.accent
      pointSize: Style.fontSizeM
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.umbriel.effectsTryOn.title")
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightSemiBold
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.Heading
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    Rectangle {
      Layout.alignment: Qt.AlignTop
      implicitWidth: tryOnBadge.implicitWidth + Style.margin2S
      implicitHeight: tryOnBadge.implicitHeight + Style.margin2XXS
      radius: Style.radiusS
      color: Qt.alpha(Luminous.accent, 0.12)

      NText {
        id: tryOnBadge
        anchors.centerIn: parent
        text: I18n.tr("panels.umbriel.effectsTryOn.badge")
        color: Luminous.accent
        pointSize: Style.fontSizeXS
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.NoWrap
        Accessible.ignored: true
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.umbriel.effectsTryOn.description")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  Rectangle {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.active
    implicitHeight: activeContent.implicitHeight + Style.margin2M
    radius: Math.max(0, Luminous.radius - Style.borderS)
    color: HydraColor.blend(Luminous.surface, Luminous.accent, 0.08)
    border.width: Style.borderS
    border.color: Qt.alpha(Luminous.accent, 0.32)

    ColumnLayout {
      id: activeContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.marginM
      spacing: Style.marginS

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          icon: "player-play"
          color: Luminous.accent
          pointSize: Style.fontSizeS
          Layout.alignment: Qt.AlignTop
          Accessible.ignored: true
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.effectsTryOn.activeTitle")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.activeStatusText
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NButton {
          text: root.busy && root.activeAction === "stop"
            ? I18n.tr("panels.umbriel.effectsTryOn.stopButtonBusy")
            : I18n.tr("panels.umbriel.effectsTryOn.stopButton")
          icon: "restore"
          outlined: true
          enabled: !root.busy
          onClicked: root.stopTryOn()
        }

        NBusyIndicator {
          running: root.busy && root.activeAction === "stop"
          visible: running
          size: Math.round(Style.baseWidgetSize * 0.5 * Style.uiScaleRatio)
        }
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.unavailableReason !== ""
    spacing: Style.marginS

    NIcon {
      icon: "alert-circle"
      color: root.active ? HydraColor.mOnSurfaceVariant : HydraColor.mError
      pointSize: Style.fontSizeS
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.unavailableReason
      color: root.active ? HydraColor.mOnSurfaceVariant : HydraColor.mOnSurface
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.available && !root.active
    text: I18n.tr("panels.umbriel.effectsTryOn.idleHint", {
      "seconds": String(root.timeoutSeconds)
    })
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.available && !root.active
    spacing: Style.marginS

    NButton {
      text: root.busy && root.activeAction === "start"
        ? I18n.tr("panels.umbriel.effectsTryOn.startButtonBusy")
        : I18n.tr("panels.umbriel.effectsTryOn.startButton")
      icon: "player-play"
      enabled: root.canStart
      onClicked: root.startTryOn()
    }

    NBusyIndicator {
      running: root.busy && root.activeAction === "start"
      visible: running
      size: Math.round(Style.baseWidgetSize * 0.5 * Style.uiScaleRatio)
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.noticeText !== ""
    spacing: Style.marginS

    NIcon {
      icon: "check"
      color: Luminous.accent
      pointSize: Style.fontSizeS
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.noticeText
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.errorText !== "" || root.statusError !== "" || root.restoreErrorText !== ""
    spacing: Style.marginS

    NIcon {
      icon: "alert-circle"
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      Repeater {
        model: [root.errorText, root.statusError, root.restoreErrorText]
          .filter(message => message !== "")
        delegate: NText {
          required property var modelData
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: modelData
          color: HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: Accessible.AlertMessage
        }
      }
    }
  }
}
