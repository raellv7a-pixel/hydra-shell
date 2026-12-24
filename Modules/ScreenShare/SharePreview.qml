import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Widgets

Item {
  id: root
  required property string sourceKind
  required property var sourceRow

  implicitWidth: Math.round(160 * Style.uiScaleRatio)
  implicitHeight: Math.round(90 * Style.uiScaleRatio)

  readonly property bool isMonitor: sourceKind === "monitor"
  readonly property string monitorName: isMonitor && sourceRow ? String(sourceRow.name || "") : ""
  readonly property string windowIdentifier: !isMonitor && sourceRow ? String(sourceRow.identifier || "") : ""
  readonly property var monitorScreen: {
    if (!isMonitor || !monitorName)
      return null;
    const screens = Quickshell.screens || [];
    return screens.find(screen => screen.name === monitorName) || null;
  }
  readonly property string previewScript: Quickshell.shellDir + "/Scripts/python/share_preview.py"

  // Window thumbnails are captured at most once, only while this item is visible.
  property string windowDataUri: ""
  property bool windowUnavailable: false
  property bool captureGate: true

  readonly property bool windowCaptureActive: root.visible && !root.isMonitor &&
    root.windowIdentifier !== "" && root.windowDataUri === "" &&
    !root.windowUnavailable && root.captureGate
  readonly property bool imageReady: root.windowDataUri !== "" && thumbnail.status === Image.Ready
  readonly property bool monitorReady: root.isMonitor && screenView.hasContent
  readonly property bool showFallback: root.isMonitor ? !root.monitorReady : !root.imageReady

  function resetWindowPreview() {
    root.windowDataUri = "";
    root.windowUnavailable = false;
    if (reloadGate) {
      root.captureGate = false;
      reloadGate.restart();
    }
  }

  function handleCapture(exitCode, output) {
    let parsed = null;
    if (exitCode === 0) {
      try {
        parsed = JSON.parse(String(output || "").trim());
      } catch (error) {
        parsed = null;
      }
    }
    if (parsed && parsed.ok === true && typeof parsed.dataUri === "string" && parsed.dataUri.startsWith("data:image/")) {
      root.windowDataUri = parsed.dataUri;
      return;
    }
    root.windowUnavailable = true;
  }

  onWindowIdentifierChanged: resetWindowPreview()
  onIsMonitorChanged: resetWindowPreview()

  Timer {
    id: reloadGate
    interval: 0
    repeat: false
    onTriggered: root.captureGate = true
  }

  Timer {
    id: captureTimeout
    interval: 6000
    repeat: false
    running: root.windowCaptureActive
    onTriggered: {
      if (root.windowCaptureActive)
        root.windowUnavailable = true;
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: Style.radiusS
    color: HydraColor.mSurfaceContainerLow
  }

  Item {
    id: frame
    anchors.fill: parent
    anchors.margins: Style.marginXS
    clip: true

    ScreencopyView {
      id: screenView
      anchors.centerIn: parent
      live: false
      paintCursor: false
      captureSource: root.isMonitor && root.visible ? root.monitorScreen : null
      constraintSize: Qt.size(frame.width, frame.height)
      width: implicitWidth
      height: implicitHeight
      visible: root.isMonitor && root.visible && hasContent
    }

    Image {
      id: thumbnail
      anchors.fill: parent
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      cache: false
      smooth: true
      mipmap: true
      source: root.isMonitor ? "" : root.windowDataUri
      visible: root.imageReady
    }

    NIcon {
      anchors.centerIn: parent
      visible: root.showFallback
      icon: root.isMonitor ? "device-desktop" : "app-window"
      pointSize: Math.max(Style.fontSizeXL, Math.min(frame.width, frame.height) * 0.28)
      color: HydraColor.mOnSurfaceVariant
    }
  }

  Loader {
    id: captureLoader
    active: root.windowCaptureActive
    sourceComponent: Component {
      Process {
        id: captureProcess
        running: true
        command: ["python3", "-I", root.previewScript, root.windowIdentifier]
        stdout: StdioCollector {
          id: captureStdout
          waitForEnd: true
        }
        stderr: StdioCollector {
          id: captureStderr
          waitForEnd: true
        }
        onExited: function (exitCode) {
          root.handleCapture(exitCode, captureStdout.text);
        }
      }
    }
  }
}
