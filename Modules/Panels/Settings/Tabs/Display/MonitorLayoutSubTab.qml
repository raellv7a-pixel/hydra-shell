pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "MonitorLayout/MonitorGeometry.js" as MonitorGeometry
import qs.Commons
import qs.Services.Hardware
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root

  spacing: Style.marginM
  Layout.fillWidth: true
  implicitHeight: (root.activeSubTab === 0 ? tab0Layout.implicitHeight : tab1Layout.implicitHeight) + subTabBar.implicitHeight + Style.marginL * 3

  readonly property var outputs: MonitorService.draftOutputs
  readonly property var selectedOutput: MonitorService.getSelectedOutput()
  readonly property string selectedOutputId: MonitorService.selectedOutputId
  property int activeSubTab: 0

  property real scenePadding: 20 * Style.uiScaleRatio
  property var dragState: null
  property var dragPosition: null
  property bool dragMoved: false
  readonly property bool isDragging: dragState !== null
  readonly property real sceneFitFraction: 0.72
  readonly property real minimumSceneScale: 0.02 * Style.uiScaleRatio
  // Cap a 1920-wide tile at 480 UI pixels, including fully overlapping layouts.
  readonly property real maximumSceneScale: 0.25 * Style.uiScaleRatio
  readonly property var sceneBounds: MonitorGeometry.computeSceneBounds(root.outputs)
  readonly property real viewportWidth: sceneScrollWrapper.availableWidth
  readonly property real viewportHeight: root.isDragging ? root.dragState.viewportHeight : Math.max(280 * Style.uiScaleRatio, Math.min(560 * Style.uiScaleRatio, root.viewportWidth * sceneBounds.height / sceneBounds.width + scenePadding * 2))
  readonly property var viewport: MonitorGeometry.fitViewport(sceneBounds, viewportWidth, viewportHeight, scenePadding, minimumSceneScale, maximumSceneScale, sceneFitFraction)
  readonly property var activeSceneBounds: root.isDragging ? root.dragState.bounds : root.sceneBounds
  readonly property real activeSceneScale: root.isDragging ? root.dragState.scale : root.viewport.scale
  readonly property real activeSceneOffsetX: root.isDragging ? root.dragState.offsetX : root.viewport.offsetX
  readonly property real activeSceneOffsetY: root.isDragging ? root.dragState.offsetY : root.viewport.offsetY
  readonly property var requiredSceneSize: root.isDragging ? root.dragState.canvasSize : root.computeRequiredSceneSize()

  function clearDragState() {
    root.dragState = null;
    root.dragPosition = null;
    root.dragMoved = false;
  }

  function computeRequiredSceneSize() {
    var maxX = root.viewportWidth;
    var maxY = root.viewportHeight;
    for (var i = 0; i < outputs.length; i++) {
      var rect = MonitorGeometry.getRect(outputs[i]);
      maxX = Math.max(maxX, layoutToCanvasX(rect.x + rect.width) + scenePadding);
      maxY = Math.max(maxY, layoutToCanvasY(rect.y + rect.height) + scenePadding);
    }
    return {
      width: maxX,
      height: maxY
    };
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
    if (!outputId)
      return;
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
      scale: root.viewport.scale,
      offsetX: root.viewport.offsetX,
      offsetY: root.viewport.offsetY,
      canvasSize: root.requiredSceneSize,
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

    // Transaction Countdown / Confirmation Card
    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: confirmationLayout.implicitHeight + Style.margin2M
      visible: MonitorService.transactionState === "confirming"
      color: Qt.alpha(HydraColor.mPrimary, 0.15)
      border.color: HydraColor.mPrimary
      border.width: 1
      radius: Style.radiusM

      GridLayout {
        id: confirmationLayout
        columns: width < 620 * Style.uiScaleRatio ? 1 : 4
        columnSpacing: Style.marginM
        rowSpacing: Style.marginM
        anchors.fill: parent
        anchors.margins: Style.marginM

        NIcon {
          icon: "alert-circle"
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeL
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: 2
          NText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: I18n.tr("panels.display.monitor-layout-keep-title")
            font.weight: Style.fontWeightBold
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
          }
          NText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: I18n.tr("panels.display.monitor-layout-keep-countdown", {
                           "seconds": MonitorService.confirmationRemainingSeconds
                         })
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
          }
        }

        NButton {
          text: I18n.tr("panels.display.monitor-layout-keep-button", {
                          "seconds": MonitorService.confirmationRemainingSeconds
                        })
          icon: "check"
          backgroundColor: HydraColor.mPrimary
          textColor: HydraColor.mOnPrimary
          onClicked: MonitorService.keepLayout()
        }

        NButton {
          text: I18n.tr("panels.display.monitor-layout-revert-now")
          icon: "arrow-back"
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          onClicked: MonitorService.rollback()
        }
      }
    }

    // Rollback Failed Card
    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: rollbackLayout.implicitHeight + Style.margin2M
      visible: MonitorService.transactionState === "rollback_failed"
      color: Qt.alpha(HydraColor.mError, 0.15)
      border.color: HydraColor.mError
      border.width: 1
      radius: Style.radiusM

      GridLayout {
        id: rollbackLayout
        columns: width < 620 * Style.uiScaleRatio ? 1 : 3
        columnSpacing: Style.marginM
        rowSpacing: Style.marginM
        anchors.fill: parent
        anchors.margins: Style.marginM

        NIcon {
          icon: "alert-triangle"
          color: HydraColor.mError
          pointSize: Style.fontSizeL
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.display.monitor-layout-rollback-failed")
          color: HydraColor.mOnErrorContainer || HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
        }

        NButton {
          text: I18n.tr("panels.display.monitor-layout-retry-rollback")
          icon: "refresh"
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          onClicked: MonitorService.retryRollback()
        }
      }
    }

    // Applying / Verifying / Reverting Status Banner
    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 44
      visible: MonitorService.transactionState === "preparing" || MonitorService.transactionState === "applying" || MonitorService.transactionState === "verifying" || MonitorService.transactionState === "reverting" || MonitorService.transactionState === "rollback_verifying"
      color: Qt.alpha(HydraColor.mSurfaceVariant, 0.85)
      border.color: HydraColor.mOutline
      border.width: 1
      radius: Style.radiusM

      RowLayout {
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginM

        NBusyIndicator {
          running: true
        }

        NText {
          Layout.fillWidth: true
          text: MonitorService.transactionState === "preparing" ? I18n.tr("panels.display.monitor-layout-state-preparing") : MonitorService.transactionState === "applying" ? I18n.tr("panels.display.monitor-layout-state-applying") : MonitorService.transactionState === "verifying" ? I18n.tr("panels.display.monitor-layout-state-verifying") :
                                                                                                                                                                                                                                                                                      I18n.tr("panels.display.monitor-layout-state-reverting")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
        }
      }
    }

    // ----------------------------------------------------
    // 1. ARRANGEMENT CANVAS (FULL WIDTH AT TOP)
    // ----------------------------------------------------
    NScrollView {
      id: sceneScrollWrapper
      Layout.fillWidth: true
      Layout.preferredHeight: root.viewportHeight
      clip: true

      Rectangle {
        id: sceneCanvas
        width: Math.max(root.viewportWidth, root.requiredSceneSize.width)
        height: Math.max(root.viewportHeight, root.requiredSceneSize.height)
        color: Qt.alpha(HydraColor.mSurface, 0.5)
        border.color: HydraColor.mOutline
        border.width: Style.borderS
        radius: Style.radiusM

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
            readonly property var output: modelData
            readonly property bool isSelected: output.outputId === root.selectedOutputId
            readonly property var logicalRect: MonitorGeometry.getRect(output)
            readonly property bool isDragged: root.isDragging && root.dragState.outputId === output.outputId

            x: root.layoutToCanvasX(isDragged && root.dragPosition ? root.dragPosition.x : logicalRect.x)
            y: root.layoutToCanvasY(isDragged && root.dragPosition ? root.dragPosition.y : logicalRect.y)
            width: logicalRect.width * root.activeSceneScale
            height: logicalRect.height * root.activeSceneScale
            z: isSelected ? 1 : 0

            color: isSelected ? Qt.alpha(HydraColor.mPrimary, 0.28) : Qt.alpha(HydraColor.mSurfaceVariant, 0.65)
            border.color: isSelected ? HydraColor.mPrimary : HydraColor.mOutline
            border.width: isSelected ? 2 : 1
            radius: Style.radiusM

            Behavior on x {
              enabled: !root.isDragging
              NumberAnimation {
                duration: 120
              }
            }
            Behavior on y {
              enabled: !root.isDragging
              NumberAnimation {
                duration: 120
              }
            }

            // Primary Monitor Badge
            Rectangle {
              visible: !!monitorTile.output.isPrimary
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.margins: 6
              height: 20
              width: primaryBadgeLayout.implicitWidth + 10
              color: HydraColor.mPrimary
              radius: 4

              RowLayout {
                id: primaryBadgeLayout
                anchors.centerIn: parent
                spacing: 3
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

            ColumnLayout {
              anchors.centerIn: parent
              spacing: 2

              NText {
                text: monitorTile.output.name
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightBold
                color: monitorTile.isSelected ? HydraColor.mPrimary : HydraColor.mOnSurface
                Layout.alignment: Qt.AlignHCenter
              }

              NText {
                text: monitorTile.output.width + "x" + monitorTile.output.height + (monitorTile.output.refresh ? ("@" + Math.round(monitorTile.output.refresh) + "Hz") : "")
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
                Layout.alignment: Qt.AlignHCenter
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
          onPressed: mouse => root.beginDrag(mouse.x, mouse.y)
          onPositionChanged: mouse => {
            if (pressed)
              root.moveDrag(mouse.x, mouse.y);
          }
          onReleased: root.finishDrag()
          onCanceled: root.clearDragState()
        }
      }
    }

    Item {
      Layout.preferredHeight: Style.marginS
    }

    // ----------------------------------------------------
    // 2. INSPECTOR & CONTROLS (FULL WIDTH STACKED BELOW)
    // ----------------------------------------------------
    NText {
      text: root.selectedOutput ? I18n.tr("panels.display.monitor-layout-inspector-selected", {
                                            "name": root.selectedOutput.name,
                                            "model": root.selectedOutput.model || root.selectedOutput.make || I18n.tr("panels.display.monitor-layout-model-fallback")
                                          }) : I18n.tr("panels.display.monitor-layout-inspector-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightBold
      color: HydraColor.mOnSurface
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
        NValueSlider {
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-x-label")
          enabled: !MonitorService.isBusy
          from: -3840
          to: 7680
          stepSize: 10
          value: root.selectedOutput ? (root.selectedOutput.x || 0) : 0
          onMoved: val => {
            if (root.selectedOutput) {
              MonitorService.updateOutputPosition(root.selectedOutput.outputId, Math.round(val), root.selectedOutput.y);
            }
          }
        }

        NValueSlider {
          Layout.fillWidth: true
          label: I18n.tr("panels.display.monitor-layout-y-label")
          enabled: !MonitorService.isBusy
          from: -2160
          to: 4320
          stepSize: 10
          value: root.selectedOutput ? (root.selectedOutput.y || 0) : 0
          onMoved: val => {
            if (root.selectedOutput) {
              MonitorService.updateOutputPosition(root.selectedOutput.outputId, root.selectedOutput.x, Math.round(val));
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
        text: I18n.tr("panels.display.monitor-layout-apply")
        icon: "check"
        backgroundColor: HydraColor.mPrimary
        textColor: HydraColor.mOnPrimary
        enabled: !MonitorService.isBusy
        onClicked: MonitorService.applyLayout()
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-save-umbriel")
        icon: "device-floppy"
        backgroundColor: HydraColor.mPrimary
        textColor: HydraColor.mOnPrimary
        enabled: !MonitorService.isBusy && MonitorService.transactionState === "idle"
        onClicked: MonitorService.saveToUmbrielConfig()
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-copy-toml")
        icon: "copy"
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        onClicked: {
          var snippet = MonitorService.generateConfigSnippet();
          if (snippet) {
            Quickshell.execDetached(["bash", "-c", "printf '%s' " + JSON.stringify(snippet) + " | wl-copy"]);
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
    NText {
      text: I18n.tr("panels.display.monitor-layout-config-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightBold
      color: HydraColor.mOnSurface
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
      Layout.preferredHeight: 110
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
          text: MonitorService.generateConfigSnippet() || I18n.tr("panels.display.monitor-layout-no-monitors")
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
        enabled: !MonitorService.isBusy && MonitorService.transactionState === "idle"
        onClicked: MonitorService.saveToUmbrielConfig()
      }

      NButton {
        text: I18n.tr("panels.display.monitor-layout-copy-toml")
        icon: "copy"
        backgroundColor: HydraColor.mSurfaceVariant
        textColor: HydraColor.mOnSurfaceVariant
        onClicked: {
          var snippet = MonitorService.generateConfigSnippet();
          if (snippet) {
            Quickshell.execDetached(["bash", "-c", "printf '%s' " + JSON.stringify(snippet) + " | wl-copy"]);
            ToastService.showNotice(I18n.tr("panels.display.monitor-layout-copied-title"), I18n.tr("panels.display.monitor-layout-copied-toml"), "copy");
          }
        }
      }
    }
  }
}
