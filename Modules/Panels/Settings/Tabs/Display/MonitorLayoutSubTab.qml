pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "MonitorLayout/MonitorGeometry.js" as MonitorGeometry
import "MonitorLayout"
import qs.Commons
import qs.Services.Hardware
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root

  spacing: Style.marginM
  Layout.fillWidth: true

  readonly property var outputs: MonitorService.draftOutputs
  readonly property var selectedOutput: MonitorService.getSelectedOutput()
  readonly property string selectedOutputId: MonitorService.selectedOutputId
  property int activeSubTab: 0

  property real scenePadding: 20 * Style.uiScaleRatio
  property var dragState: null
  property var dragPosition: null
  property bool dragMoved: false
  property var panState: null
  property real zoomFactor: 1.0
  property real panX: 0
  property real panY: 0
  property bool identifying: false
  property bool tomlExpanded: false
  readonly property bool isDragging: dragState !== null
  readonly property bool isPanning: panState !== null
  readonly property real minimumZoom: 0.5
  readonly property real maximumZoom: 4.0
  readonly property int zoomPercent: Math.round(root.zoomFactor * 100)
  readonly property bool hasManualView: Math.abs(root.zoomFactor - 1.0) > 0.001 || Math.abs(root.panX) > 0.5 || Math.abs(root.panY) > 0.5
  readonly property real sceneFitFraction: 0.72
  readonly property real minimumSceneScale: 0.02 * Style.uiScaleRatio
  // Cap a 1920-wide tile at 480 UI pixels, including fully overlapping layouts.
  readonly property real maximumSceneScale: 0.25 * Style.uiScaleRatio
  readonly property var sceneBounds: MonitorGeometry.computeSceneBounds(root.outputs)
  readonly property real viewportWidth: sceneStage ? sceneStage.width : 0
  readonly property real viewportHeight: root.isDragging ? root.dragState.viewportHeight : Math.max(280 * Style.uiScaleRatio, Math.min(560 * Style.uiScaleRatio, root.viewportWidth * sceneBounds.height / sceneBounds.width + scenePadding * 2))
  readonly property var viewport: MonitorGeometry.fitViewport(sceneBounds, viewportWidth, viewportHeight, scenePadding, minimumSceneScale, maximumSceneScale, sceneFitFraction)
  readonly property var activeSceneBounds: root.isDragging ? root.dragState.bounds : root.sceneBounds
  readonly property real activeSceneScale: root.isDragging ? root.dragState.scale : root.viewport.scale * root.zoomFactor
  readonly property real activeSceneOffsetX: root.isDragging ? root.dragState.offsetX : root.viewport.offsetX + root.panX
  readonly property real activeSceneOffsetY: root.isDragging ? root.dragState.offsetY : root.viewport.offsetY + root.panY
  readonly property var overlapPairs: MonitorGeometry.findOverlaps(root.outputs)
  readonly property string overlapText: {
    if (root.overlapPairs.length === 0)
      return "";
    const parts = [];
    for (let i = 0; i < root.overlapPairs.length; i++) {
      const pair = root.overlapPairs[i];
      parts.push(String(pair.aName || pair.a || "") + " ↔ " + String(pair.bName || pair.b || ""));
    }
    return I18n.tr("panels.display.monitor-layout-overlap-warning", {
                     "pairs": parts.join(", ")
                   });
  }
  readonly property string canvasAccessibleName: root.selectedOutput ? I18n.tr("panels.display.monitor-layout-canvas-accessible", {
                                                                                 "count": String(root.outputs.length),
                                                                                 "name": String(root.selectedOutput.name || root.selectedOutput.outputId || ""),
                                                                                 "x": String(Math.round(root.selectedOutput.x || 0)),
                                                                                 "y": String(Math.round(root.selectedOutput.y || 0))
                                                                               }) : I18n.tr("panels.display.monitor-layout-canvas-accessible-empty")
  readonly property bool transactionActive: MonitorService.transactionState !== "idle"
  readonly property bool hasPendingChanges: {
    if (!root.outputs || root.outputs.length === 0)
      return false;
    const original = MonitorService.originalOutputs;
    if (!original || original.length === 0)
      return false;
    return !MonitorGeometry.layoutsMatch(original, root.outputs);
  }
  readonly property bool stickyPending: !root.transactionActive && root.hasPendingChanges
  readonly property bool stickyVisible: root.transactionActive || (root.visible && root.hasPendingChanges)
  readonly property bool stickyConfirming: root.transactionActive && MonitorService.transactionState === "confirming"
  readonly property bool stickyRollbackFailed: root.transactionActive && MonitorService.transactionState === "rollback_failed"
  readonly property bool stickyBusy: root.transactionActive && !root.stickyConfirming && !root.stickyRollbackFailed
  readonly property string stickyMessage: {
    if (root.stickyPending)
      return I18n.tr("panels.display.monitor-layout-pending");
    if (root.stickyConfirming)
      return I18n.tr("panels.display.monitor-layout-keep-countdown", {
                       "seconds": MonitorService.confirmationRemainingSeconds
                     });
    if (root.stickyRollbackFailed)
      return I18n.tr("panels.display.monitor-layout-rollback-failed");
    if (MonitorService.transactionState === "preparing")
      return I18n.tr("panels.display.monitor-layout-state-preparing");
    if (MonitorService.transactionState === "applying")
      return I18n.tr("panels.display.monitor-layout-state-applying");
    if (MonitorService.transactionState === "verifying")
      return I18n.tr("panels.display.monitor-layout-state-verifying");
    return I18n.tr("panels.display.monitor-layout-state-reverting");
  }

  Timer {
    id: identifyTimer
    interval: 2600
    repeat: false
    onTriggered: root.identifying = false
  }

  Connections {
    target: MonitorService
    function onLayoutConfirmed() {
      root.frameScene();
    }
  }

  function clearDragState() {
    root.dragState = null;
    root.dragPosition = null;
    root.dragMoved = false;
  }

  function beginPan(mouseX, mouseY) {
    root.panState = {
      mouseX: mouseX,
      mouseY: mouseY,
      panX: root.panX,
      panY: root.panY
    };
  }

  function movePan(mouseX, mouseY) {
    if (!root.panState)
      return;
    root.setPan(root.panState.panX + (mouseX - root.panState.mouseX), root.panState.panY + (mouseY - root.panState.mouseY));
  }

  function finishPan() {
    root.panState = null;
  }

  function setPan(nextPanX, nextPanY) {
    var base = root.viewport;
    var scale = base.scale * root.zoomFactor;
    var clamped = MonitorGeometry.clampPan(base.offsetX + nextPanX, base.offsetY + nextPanY, root.sceneBounds.width * scale, root.sceneBounds.height * scale, root.viewportWidth, root.viewportHeight, root.scenePadding);
    root.panX = clamped.offsetX - base.offsetX;
    root.panY = clamped.offsetY - base.offsetY;
  }

  function setZoom(nextZoom, anchorX, anchorY) {
    var base = root.viewport;
    var ax = (anchorX === undefined || anchorX === null) ? root.viewportWidth / 2 : anchorX;
    var ay = (anchorY === undefined || anchorY === null) ? root.viewportHeight / 2 : anchorY;
    var result = MonitorGeometry.zoomViewport(base, root.zoomFactor, root.panX, root.panY, nextZoom, ax, ay, root.minimumZoom, root.maximumZoom);
    var nextScale = base.scale * result.zoomFactor;
    var clamped = MonitorGeometry.clampPan(base.offsetX + result.panX, base.offsetY + result.panY, root.sceneBounds.width * nextScale, root.sceneBounds.height * nextScale, root.viewportWidth, root.viewportHeight, root.scenePadding);
    root.zoomFactor = result.zoomFactor;
    root.panX = clamped.offsetX - base.offsetX;
    root.panY = clamped.offsetY - base.offsetY;
  }

  function zoomBy(multiplier, anchorX, anchorY) {
    root.setZoom(root.zoomFactor * multiplier, anchorX, anchorY);
  }

  function frameScene() {
    root.zoomFactor = 1.0;
    root.panX = 0;
    root.panY = 0;
  }

  function identifyScreens() {
    root.identifying = true;
    identifyTimer.restart();
  }

  function nudgeSelected(dx, dy) {
    if (!root.selectedOutput || MonitorService.isBusy)
      return;
    var nextX = Math.round((root.selectedOutput.x || 0) + dx);
    var nextY = Math.round((root.selectedOutput.y || 0) + dy);
    MonitorService.updateOutputPosition(root.selectedOutput.outputId, nextX, nextY);
  }

  function layoutToCanvasX(val) {
    return activeSceneOffsetX + ((val - activeSceneBounds.minX) * activeSceneScale);
  }
  function layoutToCanvasY(val) {
    return activeSceneOffsetY + ((val - activeSceneBounds.minY) * activeSceneScale);
  }
  function canvasToLayoutX(val) {
    return activeSceneBounds.minX + ((val - activeSceneOffsetX) / activeSceneScale);
  }
  function canvasToLayoutY(val) {
    return activeSceneBounds.minY + ((val - activeSceneOffsetY) / activeSceneScale);
  }

  function beginDrag(mouseX, mouseY) {
    var outputId = MonitorGeometry.outputAtPoint(root.outputs, canvasToLayoutX(mouseX), canvasToLayoutY(mouseY), root.selectedOutputId);
    if (!outputId) {
      root.beginPan(mouseX, mouseY);
      return;
    }
    MonitorService.selectOutput(outputId);
    var output = root.selectedOutput;
    if (!output)
      return;
    root.dragState = {
      outputId: outputId,
      x: output.x,
      y: output.y,
      mouseX: mouseX,
      mouseY: mouseY,
      bounds: root.sceneBounds,
      scale: root.activeSceneScale,
      offsetX: root.activeSceneOffsetX,
      offsetY: root.activeSceneOffsetY,
      viewportHeight: root.viewportHeight
    };
    root.dragPosition = {
      x: output.x,
      y: output.y
    };
    root.dragMoved = false;
  }

  function moveDrag(mouseX, mouseY) {
    if (!root.isDragging)
      return;
    if (!root.dragMoved && Math.max(Math.abs(mouseX - root.dragState.mouseX), Math.abs(mouseY - root.dragState.mouseY)) < canvasPointer.drag.threshold)
      return;
    root.dragMoved = true;
    root.dragPosition = MonitorGeometry.dragPosition(root.dragState, mouseX, mouseY);
  }

  function finishDrag() {
    if (!root.isDragging)
      return;
    var outputId = root.dragState.outputId;
    var position = root.dragPosition;
    var moved = root.dragMoved;
    // Replacing draftOutputs destroys delegates. Clear the canvas-owned gesture first.
    root.clearDragState();
    if (!moved)
      return;
    var currentOutputs = JSON.parse(JSON.stringify(root.outputs));
    var activeTile = currentOutputs.find(output => output.outputId === outputId);
    if (!activeTile)
      return;
    activeTile.x = position.x;
    activeTile.y = position.y;
    var otherOutputs = currentOutputs.filter(output => output.outputId !== outputId && output.active !== false && !output.disabled);
    if (otherOutputs.length > 0 && activeTile.active !== false && !activeTile.disabled) {
      var snapped = MonitorGeometry.snapToNearestEdge(activeTile, otherOutputs, 32);
      activeTile.x = snapped.x;
      activeTile.y = snapped.y;
      if (!MonitorGeometry.touchesAny(activeTile, otherOutputs)) {
        var attached = MonitorGeometry.attachFlush(activeTile, otherOutputs);
        activeTile.x = attached.x;
        activeTile.y = attached.y;
      }
      currentOutputs = MonitorGeometry.tidyGaps(currentOutputs, 24);
    }
    MonitorService.commitLayout(currentOutputs, MonitorService.primaryOutputId);
  }

  function resolutionModel(output) {
    if (!output || !output.availableModes)
      return [];
    var model = [];
    var modes = output.availableModes;
    for (var i = 0; i < modes.length; i++) {
      var m = modes[i];
      if (typeof m === "string") {
        model.push({
                     key: m,
                     name: m
                   });
      } else if (typeof m === "object") {
        model.push({
                     key: m.id,
                     name: m.label || (m.width + "x" + m.height + " @ " + Math.round(m.refresh) + " Hz")
                   });
      }
    }
    return model;
  }

  // Sub-tab Bar
  NSettingsGroupNav {
    id: subTabBar
    groups: [
      {
        key: "visual",
        title: I18n.tr("settings.content.monitor-visual"),
        icon: "device-desktop"
      },
      {
        key: "config",
        title: I18n.tr("settings.content.monitor-toml"),
        icon: "code"
      }
    ]
    selectedKey: root.activeSubTab === 1 ? "config" : "visual"
    expandedGroups: ({
                       visual: root.activeSubTab === 0,
                       config: root.activeSubTab === 1
                     })
    onGroupSelected: key => root.activeSubTab = key === "config" ? 1 : 0
  }

  // ==========================================
  // TAB 0: ARRANJO VISUAL (EM CAMADAS VERTICAIS)
  // ==========================================
  ColumnLayout {
    id: tab0Layout
    Layout.fillWidth: true
    visible: root.activeSubTab === 0
    spacing: Style.marginM

    // ----------------------------------------------------
    // 1. ARRANGEMENT CANVAS (FULL WIDTH AT TOP)
    // ----------------------------------------------------
    Rectangle {
      id: sceneStage
      Layout.fillWidth: true
      Layout.preferredHeight: root.viewportHeight
      clip: true
      focus: false
      activeFocusOnTab: true
      radius: Style.radiusM
      color: Qt.alpha(HydraColor.mSurface, 0.5)
      border.color: sceneStage.activeFocus ? HydraColor.mPrimary : HydraColor.mOutline
      border.width: sceneStage.activeFocus ? Style.borderM : Style.borderS

      Accessible.role: Accessible.Grouping
      Accessible.name: root.canvasAccessibleName
      Accessible.description: I18n.tr("panels.display.monitor-layout-canvas-hint")

      Keys.onPressed: event => {
        var step = (event.modifiers & Qt.ShiftModifier) !== 0 ? 10 : 1;
        if (event.key === Qt.Key_Left) {
          root.nudgeSelected(-step, 0);
          event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
          root.nudgeSelected(step, 0);
          event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
          root.nudgeSelected(0, -step);
          event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
          root.nudgeSelected(0, step);
          event.accepted = true;
        } else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
          root.zoomBy(1.25);
          event.accepted = true;
        } else if (event.key === Qt.Key_Minus) {
          root.zoomBy(0.8);
          event.accepted = true;
        } else if (event.key === Qt.Key_0) {
          root.frameScene();
          event.accepted = true;
        }
      }

      Rectangle {
        id: sceneToolbar
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Style.marginS
        z: 5
        implicitWidth: sceneToolbarRow.implicitWidth + Style.marginS * 2
        implicitHeight: sceneToolbarRow.implicitHeight + Style.marginXS * 2
        radius: Style.radiusM
        color: Qt.alpha(HydraColor.mSurfaceContainerHigh, 0.94)
        border.width: Style.borderS
        border.color: Qt.alpha(HydraColor.mOutline, 0.6)

        RowLayout {
          id: sceneToolbarRow
          anchors.fill: parent
          anchors.margins: Style.marginS
          spacing: Style.marginXS

          NIconButton {
            icon: "zoom-out"
            tooltipText: I18n.tr("panels.display.monitor-layout-zoom-out")
            enabled: root.zoomFactor > root.minimumZoom + 0.001
            onClicked: root.zoomBy(0.8)
          }

          NText {
            text: root.zoomPercent + "%"
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
            Layout.preferredWidth: Math.round(42 * Style.uiScaleRatio)
            Accessible.name: I18n.tr("panels.display.monitor-layout-zoom-accessible", {
                                       "percent": String(root.zoomPercent)
                                     })
          }

          NIconButton {
            icon: "zoom-in"
            tooltipText: I18n.tr("panels.display.monitor-layout-zoom-in")
            enabled: root.zoomFactor < root.maximumZoom - 0.001
            onClicked: root.zoomBy(1.25)
          }

          NIconButton {
            icon: "focus-2"
            tooltipText: I18n.tr("panels.display.monitor-layout-zoom-fit")
            enabled: root.hasManualView
            onClicked: root.frameScene()
          }
        }
      }

      MonitorIdentifyOverlay {
        active: root.identifying && root.activeSubTab === 0
        outputs: root.outputs
        selectedOutputId: root.selectedOutputId
      }

      Canvas {
        anchors.fill: parent
        opacity: 0.12
        onPaint: {
          var ctx = getContext("2d");
          ctx.strokeStyle = HydraColor.mOnSurface;
          ctx.lineWidth = 1;
          ctx.beginPath();
          for (var x = 0; x < width; x += 40) {
            ctx.moveTo(x, 0);
            ctx.lineTo(x, height);
          }
          for (var y = 0; y < height; y += 40) {
            ctx.moveTo(0, y);
            ctx.lineTo(width, y);
          }
          ctx.stroke();
        }
      }

      Repeater {
        model: root.outputs

        delegate: Rectangle {
          id: monitorTile
          required property var modelData
          required property int index
          readonly property var output: modelData
          readonly property bool isSelected: output.outputId === root.selectedOutputId
          readonly property bool isActiveOutput: output.active !== false && !output.disabled
          readonly property var logicalRect: MonitorGeometry.getRect(output)
          readonly property bool isDragged: root.isDragging && root.dragState.outputId === output.outputId
          readonly property int number: index + 1

          x: root.layoutToCanvasX(isDragged && root.dragPosition ? root.dragPosition.x : logicalRect.x)
          y: root.layoutToCanvasY(isDragged && root.dragPosition ? root.dragPosition.y : logicalRect.y)
          width: logicalRect.width * root.activeSceneScale
          height: logicalRect.height * root.activeSceneScale
          z: isSelected ? 1 : 0
          clip: true
          opacity: isActiveOutput ? 1.0 : 0.55
          Accessible.ignored: true

          color: isSelected ? Qt.alpha(HydraColor.mPrimary, 0.28) : Qt.alpha(HydraColor.mSurfaceVariant, 0.65)
          border.color: isSelected ? HydraColor.mPrimary : HydraColor.mOutline
          border.width: isSelected ? 2 : 1
          radius: Style.radiusM

          Behavior on x {
            enabled: !root.isDragging && !root.isPanning && !root.hasManualView && Luminous.motion
            NumberAnimation {
              duration: Luminous.fast
              easing.type: Easing.OutCubic
            }
          }
          Behavior on y {
            enabled: !root.isDragging && !root.isPanning && !root.hasManualView && Luminous.motion
            NumberAnimation {
              duration: Luminous.fast
              easing.type: Easing.OutCubic
            }
          }

          // Primary Monitor Badge
          Rectangle {
            visible: !!monitorTile.output.isPrimary && monitorTile.width > 62 * Style.uiScaleRatio
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: Style.marginXS
            height: Math.round(20 * Style.uiScaleRatio)
            width: primaryBadgeLayout.implicitWidth + Style.marginS * 2
            color: HydraColor.mPrimary
            radius: Style.iRadiusS

            RowLayout {
              id: primaryBadgeLayout
              anchors.centerIn: parent
              spacing: Style.marginXXS
              NIcon {
                icon: "star"
                color: HydraColor.mOnPrimary
                pointSize: Style.fontSizeXXS
              }
              NText {
                text: I18n.tr("panels.display.monitor-layout-primary-badge")
                pointSize: Style.fontSizeXXS
                color: HydraColor.mOnPrimary
                font.weight: Style.fontWeightBold
              }
            }
          }

          // Stable editor number shared with the temporary output overlay.
          Rectangle {
            visible: monitorTile.width >= 26 * Style.uiScaleRatio && monitorTile.height >= 26 * Style.uiScaleRatio
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Style.marginXS
            width: Math.round(20 * Style.uiScaleRatio)
            height: width
            radius: width / 2
            color: monitorTile.isSelected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
            border.width: Style.borderS
            border.color: HydraColor.mPrimary

            NText {
              anchors.centerIn: parent
              text: String(monitorTile.number)
              pointSize: Style.fontSizeXXS
              font.weight: Style.fontWeightBold
              color: monitorTile.isSelected ? HydraColor.mOnPrimary : HydraColor.mOnSurface
            }
          }

          NIcon {
            visible: monitorTile.isSelected && monitorTile.width >= 40 * Style.uiScaleRatio && monitorTile.height >= 40 * Style.uiScaleRatio
            icon: "check"
            color: HydraColor.mPrimary
            pointSize: Style.fontSizeS
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: Style.marginS
          }

          ColumnLayout {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - Style.marginS * 2)
            spacing: 2
            visible: monitorTile.width > 60 * Style.uiScaleRatio && monitorTile.height > 34 * Style.uiScaleRatio

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: monitorTile.output.name
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightBold
              color: monitorTile.isSelected ? HydraColor.mPrimary : HydraColor.mOnSurface
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: monitorTile.output.width + "×" + monitorTile.output.height + (monitorTile.output.refresh ? (" @" + Math.round(monitorTile.output.refresh) + " Hz") : "")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: !monitorTile.isActiveOutput
              text: I18n.tr("panels.display.monitor-layout-disabled-badge")
              pointSize: Style.fontSizeXXS
              color: HydraColor.mOnSurfaceVariant
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }
          }
        }
      }

      MouseArea {
        id: canvasPointer
        anchors.fill: parent
        z: 2
        enabled: !MonitorService.isBusy
        preventStealing: true
        onPressed: mouse => {
          sceneStage.forceActiveFocus();
          root.beginDrag(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
          if (!pressed)
            return;
          if (root.isPanning)
            root.movePan(mouse.x, mouse.y);
          else if (root.isDragging)
            root.moveDrag(mouse.x, mouse.y);
        }
        onReleased: mouse => {
          if (root.isPanning)
            root.finishPan();
          else
            root.finishDrag();
        }
        onCanceled: {
          root.clearDragState();
          root.panState = null;
        }
        onWheel: wheel => {
          if ((wheel.modifiers & Qt.ControlModifier) === 0 || wheel.angleDelta.y === 0) {
            wheel.accepted = false;
            return;
          }
          root.zoomBy(Math.pow(1.12, wheel.angleDelta.y / 120), wheel.x, wheel.y);
          wheel.accepted = true;
        }
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.display.monitor-layout-canvas-hint")
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.overlapPairs.length > 0
      spacing: Style.marginS
      Accessible.role: Accessible.AlertMessage
      Accessible.name: root.overlapText

      NIcon {
        icon: "alert-triangle"
        color: HydraColor.mError
        pointSize: Style.fontSizeM
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.overlapText
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    Item {
      Layout.preferredHeight: Style.marginS
    }

    // ----------------------------------------------------
    // 2. INSPECTOR & CONTROLS (FULL WIDTH STACKED BELOW)
    // ----------------------------------------------------
    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.selectedOutput ? I18n.tr("panels.display.monitor-layout-inspector-selected", {
                                              "name": root.selectedOutput.name,
                                              "model": root.selectedOutput.model || root.selectedOutput.make || I18n.tr("panels.display.monitor-layout-model-fallback")
                                            }) : I18n.tr("panels.display.monitor-layout-inspector-title")
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-identify")
        icon: "eye"
        tooltipText: I18n.tr("panels.display.monitor-layout-identify-description")
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeM
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        enabled: root.outputs.length > 0
        onClicked: root.identifyScreens()
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM
      visible: root.selectedOutput !== null

      NSettingsSection {
        title: I18n.tr("settings.content.availability")
        icon: "device-desktop"
        NToggle {
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-enable-label")
          description: I18n.tr("panels.display.monitor-layout-enable-description")
          enabled: !MonitorService.isBusy
          checked: root.selectedOutput ? (root.selectedOutput.active !== false && !root.selectedOutput.disabled) : true
          onToggled: checked => {
            if (root.selectedOutput) {
              MonitorService.updateOutput(root.selectedOutput.outputId, {
                                            "active": checked,
                                            "disabled": !checked
                                          });
            }
          }
        }

        // Explicit Main Monitor Control
        NButton {
          Layout.fillWidth: true
          text: (root.selectedOutput && root.selectedOutput.isPrimary) ? I18n.tr("panels.display.monitor-layout-primary-current") : I18n.tr("panels.display.monitor-layout-primary-set")
          icon: "star"
          backgroundColor: (root.selectedOutput && root.selectedOutput.isPrimary) ? Qt.alpha(HydraColor.mPrimary, 0.2) : HydraColor.mSurfaceVariant
          textColor: (root.selectedOutput && root.selectedOutput.isPrimary) ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
          enabled: !MonitorService.isBusy && root.selectedOutput && root.selectedOutput.active !== false && !root.selectedOutput.disabled && !root.selectedOutput.isPrimary
          onClicked: {
            if (root.selectedOutput) {
              MonitorService.setPrimaryOutput(root.selectedOutput.outputId);
            }
          }
        }

        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-mirror-label")
          description: I18n.tr("panels.display.monitor-layout-mirror-description")
          enabled: !MonitorService.isBusy
          currentKey: root.selectedOutput ? (root.selectedOutput.mirror || "") : ""
          model: {
            var list = [
                  {
                    key: "",
                    name: I18n.tr("panels.display.monitor-layout-mirror-none")
                  }
                ];
            for (var i = 0; i < root.outputs.length; i++) {
              var out = root.outputs[i];
              if (root.selectedOutput && out.outputId !== root.selectedOutput.outputId) {
                list.push({
                            key: out.outputId,
                            name: I18n.tr("panels.display.monitor-layout-mirror-target", {
                                            "name": out.name
                                          })
                          });
              }
            }
            return list;
          }
          onSelected: key => {
            if (root.selectedOutput) {
              MonitorService.updateOutput(root.selectedOutput.outputId, {
                                            "mirror": key
                                          });
            }
          }
        }
      }
      NSettingsSection {
        title: I18n.tr("settings.content.geometry")
        icon: "dimensions"
        NComboBox {
          id: resCombo
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-resolution-label")
          description: I18n.tr("panels.display.monitor-layout-resolution-description")
          enabled: !MonitorService.isBusy
          model: root.resolutionModel(root.selectedOutput)
          currentKey: root.selectedOutput ? (root.selectedOutput.modeId || (root.selectedOutput.width + "x" + root.selectedOutput.height + "@" + Math.round(root.selectedOutput.refresh))) : ""
          onSelected: key => {
            if (root.selectedOutput) {
              var modes = root.selectedOutput.availableModes || [];
              var matched = null;
              for (var i = 0; i < modes.length; i++) {
                if (modes[i].id === key || modes[i].key === key) {
                  matched = modes[i];
                  break;
                }
              }

              if (matched) {
                MonitorService.updateOutput(root.selectedOutput.outputId, {
                                              "width": matched.width,
                                              "height": matched.height,
                                              "refresh": matched.refresh,
                                              "modeId": matched.id
                                            });
              }
            }
          }
        }

        // Resolution-aware Discrete Scale Ladder ComboBox
        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-scale-label")
          description: I18n.tr("panels.display.monitor-layout-scale-description")
          enabled: !MonitorService.isBusy
          currentKey: String(root.selectedOutput ? (root.selectedOutput.scale || 1.0) : 1.0)
          model: {
            if (!root.selectedOutput)
              return [
                    {
                      key: "1",
                      name: "100% (1.0x)"
                    }
                  ];
            var ladder = MonitorGeometry.getScaleLadder(root.selectedOutput.width, root.selectedOutput.height, root.selectedOutput.transform);
            var list = [];
            for (var i = 0; i < ladder.length; i++) {
              var s = ladder[i];
              var pct = Math.round(s * 100);
              list.push({
                          key: String(s),
                          name: pct + "% (" + s + "x)"
                        });
            }
            return list;
          }
          onSelected: key => {
            if (root.selectedOutput) {
              var parsed = parseFloat(key) || 1.0;
              MonitorService.updateOutput(root.selectedOutput.outputId, {
                                            "scale": parsed
                                          });
            }
          }
        }

        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-rotation-label")
          description: I18n.tr("panels.display.monitor-layout-rotation-description")
          enabled: !MonitorService.isBusy
          currentKey: String(root.selectedOutput ? (root.selectedOutput.transform || 0) : 0)
          model: [
            {
              key: "0",
              name: I18n.tr("panels.display.monitor-layout-rotation-normal")
            },
            {
              key: "1",
              name: I18n.tr("panels.display.monitor-layout-rotation-90")
            },
            {
              key: "2",
              name: I18n.tr("panels.display.monitor-layout-rotation-180")
            },
            {
              key: "3",
              name: I18n.tr("panels.display.monitor-layout-rotation-270")
            },
            {
              key: "4",
              name: I18n.tr("panels.umbriel.output-studio.rotation-flipped")
            },
            {
              key: "5",
              name: I18n.tr("panels.umbriel.output-studio.rotation-flipped-90")
            },
            {
              key: "6",
              name: I18n.tr("panels.umbriel.output-studio.rotation-flipped-180")
            },
            {
              key: "7",
              name: I18n.tr("panels.umbriel.output-studio.rotation-flipped-270")
            }
          ]
          onSelected: key => {
            if (root.selectedOutput) {
              MonitorService.updateOutput(root.selectedOutput.outputId, {
                                            "transform": parseInt(key)
                                          });
            }
          }
        }
      }
      NSettingsSection {
        title: I18n.tr("settings.content.placement")
        icon: "arrows-move"

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.display.monitor-layout-x-label")
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginM

          NValueSlider {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            enabled: !MonitorService.isBusy
            from: -3840
            to: 7680
            stepSize: 1
            value: root.selectedOutput ? (root.selectedOutput.x || 0) : 0
            onMoved: val => {
              if (root.selectedOutput) {
                MonitorService.updateOutputPosition(root.selectedOutput.outputId, Math.round(val), root.selectedOutput.y);
              }
            }
          }

          NSpinBox {
            id: xSpinBox
            Layout.fillWidth: false
            Layout.preferredWidth: Math.round(132 * Style.uiScaleRatio)
            Layout.alignment: Qt.AlignVCenter
            from: -16384
            to: 16384
            stepSize: 1
            suffix: " px"
            enabled: !MonitorService.isBusy
            Accessible.name: I18n.tr("panels.display.monitor-layout-x-label")
            onValueChanged: {
              if (!root.selectedOutput || MonitorService.isBusy)
                return;
              if (value !== Math.round(root.selectedOutput.x || 0)) {
                MonitorService.updateOutputPosition(root.selectedOutput.outputId, value, root.selectedOutput.y);
              }
            }
            Binding {
              target: xSpinBox
              property: "value"
              value: root.selectedOutput ? Math.round(root.selectedOutput.x || 0) : 0
            }
          }
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.display.monitor-layout-y-label")
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginM

          NValueSlider {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            enabled: !MonitorService.isBusy
            from: -2160
            to: 4320
            stepSize: 1
            value: root.selectedOutput ? (root.selectedOutput.y || 0) : 0
            onMoved: val => {
              if (root.selectedOutput) {
                MonitorService.updateOutputPosition(root.selectedOutput.outputId, root.selectedOutput.x, Math.round(val));
              }
            }
          }

          NSpinBox {
            id: ySpinBox
            Layout.fillWidth: false
            Layout.preferredWidth: Math.round(132 * Style.uiScaleRatio)
            Layout.alignment: Qt.AlignVCenter
            from: -16384
            to: 16384
            stepSize: 1
            suffix: " px"
            enabled: !MonitorService.isBusy
            Accessible.name: I18n.tr("panels.display.monitor-layout-y-label")
            onValueChanged: {
              if (!root.selectedOutput || MonitorService.isBusy)
                return;
              if (value !== Math.round(root.selectedOutput.y || 0)) {
                MonitorService.updateOutputPosition(root.selectedOutput.outputId, root.selectedOutput.x, value);
              }
            }
            Binding {
              target: ySpinBox
              property: "value"
              value: root.selectedOutput ? Math.round(root.selectedOutput.y || 0) : 0
            }
          }
        }
      }
    }

    Item {
      Layout.preferredHeight: Style.marginS
    }

    // ----------------------------------------------------
    // 3. ACTION BAR (FULL WIDTH AT BOTTOM)
    // ----------------------------------------------------
    Flow {
      Layout.fillWidth: true
      spacing: Style.marginM

      NButton {
        text: I18n.tr("panels.display.monitor-layout-save-umbriel")
        icon: "device-floppy"
        backgroundColor: HydraColor.mPrimary
        textColor: HydraColor.mOnPrimary
        enabled: !MonitorService.isBusy && !root.hasPendingChanges
        onClicked: MonitorService.saveToUmbrielConfig()
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-copy-toml")
        icon: "copy"
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        onClicked: {
          const snippet = MonitorService.generateConfigSnippet(root.outputs);
          if (snippet) {
            Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | wl-copy", "hydra", snippet]);
            ToastService.showNotice(I18n.tr("panels.display.monitor-layout-copied-title"), I18n.tr("panels.display.monitor-layout-copied-snippet"), "copy");
          }
        }
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-restore-defaults")
        icon: "refresh"
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        enabled: !MonitorService.isBusy
        onClicked: MonitorService.resetDraftOutputs()
      }
    }
  }

  // ==========================================
  // TAB 1: CONFIGURAÇÃO DA UMBRIEL
  // ==========================================
  ColumnLayout {
    id: tab1Layout
    Layout.fillWidth: true
    visible: root.activeSubTab === 1
    spacing: Style.marginM
    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("panels.display.monitor-layout-config-title")
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      NButton {
        text: root.tomlExpanded ? I18n.tr("panels.display.monitor-layout-toml-collapse") : I18n.tr("panels.display.monitor-layout-toml-expand")
        icon: root.tomlExpanded ? "chevron-up" : "chevron-down"
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeM
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        onClicked: root.tomlExpanded = !root.tomlExpanded
      }
    }

    NText {
      text: I18n.tr("panels.display.monitor-layout-config-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      Layout.fillWidth: true
    }

    NText {
      text: I18n.tr("panels.display.monitor-layout-umbriel-file")
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightBold
      color: HydraColor.mOnSurfaceVariant
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: root.tomlExpanded ? Math.min(Math.round(560 * Style.uiScaleRatio), Math.max(Math.round(320 * Style.uiScaleRatio), configCodeText.implicitHeight + Style.marginM * 2)) : Math.round(110 * Style.uiScaleRatio)
      color: Qt.alpha(HydraColor.mSurface, 0.9)
      border.color: HydraColor.mOutline
      border.width: Style.borderS
      radius: Style.radiusM

      Flickable {
        anchors.fill: parent
        anchors.margins: Style.marginM
        contentWidth: configCodeText.implicitWidth
        contentHeight: configCodeText.implicitHeight
        clip: true

        NText {
          id: configCodeText
          text: MonitorService.generateConfigSnippet(root.outputs) || I18n.tr("panels.display.monitor-layout-no-monitors")
          font.family: "monospace"
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginM

      NButton {
        text: I18n.tr("panels.display.monitor-layout-save-outputs")
        icon: "device-floppy"
        backgroundColor: HydraColor.mPrimary
        textColor: HydraColor.mOnPrimary
        enabled: !MonitorService.isBusy && !root.hasPendingChanges
        onClicked: MonitorService.saveToUmbrielConfig()
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-copy-toml")
        icon: "copy"
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        onClicked: {
          const snippet = MonitorService.generateConfigSnippet(root.outputs);
          if (snippet) {
            Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | wl-copy", "hydra", snippet]);
            ToastService.showNotice(I18n.tr("panels.display.monitor-layout-copied-title"), I18n.tr("panels.display.monitor-layout-copied-toml"), "copy");
          }
        }
      }
    }
  }

  readonly property Component actions: Pane {
    padding: Style.marginM

    background: NMaterialSurface {
      color: HydraColor.mSurfaceContainerHigh
      radius: Style.radiusL
      border.width: Style.borderS
      border.color: root.stickyRollbackFailed ? HydraColor.mError : HydraColor.mOutline
    }

    contentItem: ColumnLayout {
      spacing: Style.marginM
      Accessible.role: Accessible.Grouping
      Accessible.name: root.stickyConfirming ? I18n.tr("panels.display.monitor-layout-keep-title") : root.stickyMessage

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginM

        NBusyIndicator {
          visible: root.stickyBusy
          running: root.stickyBusy
        }

        NIcon {
          visible: root.stickyRollbackFailed
          icon: "alert-triangle"
          color: HydraColor.mError
          pointSize: Style.fontSizeL
        }

        NIcon {
          visible: root.stickyConfirming
          icon: "alert-circle"
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeL
        }

        NIcon {
          visible: root.stickyPending
          icon: "info-circle"
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeL
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: 2

          NText {
            Layout.fillWidth: true
            visible: root.stickyConfirming
            text: I18n.tr("panels.display.monitor-layout-keep-title")
            font.weight: Style.fontWeightBold
            pointSize: Style.fontSizeM
            color: HydraColor.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            Accessible.role: Accessible.Heading
          }

          NText {
            Layout.fillWidth: true
            text: root.stickyMessage
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS
        visible: root.stickyConfirming || root.stickyRollbackFailed || root.stickyPending

        NButton {
          visible: root.stickyPending
          text: I18n.tr("panels.display.monitor-layout-discard")
          icon: "arrow-back"
          backgroundColor: HydraColor.mSurfaceVariant
          textColor: HydraColor.mOnSurfaceVariant
          enabled: !MonitorService.isBusy
          onClicked: MonitorService.resetDraftOutputs()
        }

        NButton {
          visible: root.stickyPending
          text: I18n.tr("panels.display.monitor-layout-apply")
          icon: "check"
          backgroundColor: HydraColor.mPrimary
          textColor: HydraColor.mOnPrimary
          enabled: !MonitorService.isBusy
          onClicked: MonitorService.applyLayout()
        }

        NButton {
          visible: root.stickyConfirming
          text: I18n.tr("panels.display.monitor-layout-revert-now")
          icon: "arrow-back"
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          onClicked: MonitorService.rollback()
        }

        NButton {
          visible: root.stickyConfirming
          text: I18n.tr("panels.display.monitor-layout-keep-button", {
                          "seconds": MonitorService.confirmationRemainingSeconds
                        })
          icon: "check"
          backgroundColor: HydraColor.mPrimary
          textColor: HydraColor.mOnPrimary
          onClicked: MonitorService.keepLayout()
        }

        NButton {
          visible: root.stickyRollbackFailed
          text: I18n.tr("panels.display.monitor-layout-retry-rollback")
          icon: "refresh"
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          onClicked: MonitorService.retryRollback()
        }
      }
    }
  }
}
