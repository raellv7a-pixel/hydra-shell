pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Power
import qs.Widgets
import "UmbrielMotion.js" as Motion

ColumnLayout {
  id: root

  property var draft: ({})
  property string eventKey: ""
  property string title: ""
  property bool showHeading: true
  property bool autoPlay: false

  readonly property bool isEvent: root.eventKey !== ""
  readonly property var global: Motion.globalSettings(root.draft)
  readonly property var summary: root.isEvent ? Motion.eventSummary(root.draft, root.eventKey) : ({
    enabled: root.global.enabled,
    active: root.global.enabled,
    duration: root.global.duration,
    durationMode: "global",
    curve: root.global.curve,
    curveOwn: false,
    curveInherited: false,
    isSpring: false,
    effect: "",
    style: "popin",
    styleNone: false,
    scale: 0.5,
    dim: 0.2,
    blur: false,
    hasTimingOverride: false
  })
  readonly property string curveText: root.summary.curve
  readonly property int draftDuration: root.summary.duration
  readonly property bool draftEnabled: root.isEvent
    ? root.summary.enabled === true && root.global.enabled === true
    : root.global.enabled === true
  readonly property bool styleNone: root.isEvent && root.summary.styleNone === true
  readonly property bool systemReduced: Settings.data.general.animationDisabled || PowerProfileService.hydraPerformanceMode
  readonly property bool canAnimate: root.draftEnabled && !root.systemReduced && !root.styleNone
  readonly property var sampler: root.isEvent ? root.summary.sampler : Motion.sampler(root.curveText, root.draft)
  readonly property var workspaceSampler: root.overviewVisual && root.summary.workspaceCurve !== root.curveText
    ? Motion.sampler(root.summary.workspaceCurve, root.draft) : root.sampler
  readonly property int curveDuration: Math.max(1, root.sampler.isSpring ? root.sampler.naturalDuration : root.draftDuration)
  readonly property int workspaceDuration: Math.max(1, root.workspaceSampler.isSpring ? root.workspaceSampler.naturalDuration : root.draftDuration)
  readonly property int previewDuration: Math.max(root.curveDuration, root.workspaceDuration)
  readonly property real eased: Motion.evaluate(root.sampler, root.clock * root.previewDuration / root.curveDuration)
  readonly property real sweep: Math.max(0, Math.min(1, root.eased))
  readonly property real travel: Math.max(-0.4, Math.min(1.3, root.eased))
  readonly property string styleValue: String(root.summary.style || "popin")
  readonly property real scaleValue: Number(root.summary.scale !== undefined ? root.summary.scale : 0.5)
  readonly property real dimValue: Number(root.summary.dim !== undefined ? root.summary.dim : 0)
  readonly property bool hasEffect: String(root.summary.effect || "") !== ""
  readonly property string effectText: String(root.summary.effect || "")
  readonly property bool hasBlur: root.isEvent && root.summary.blur === true
  readonly property bool dimIsZero: root.isEvent && root.eventKey === "dim_unfocused" && root.dimValue <= 0.0001
  readonly property bool workspaceVisual: root.eventKey === "workspaces"
  readonly property bool overviewVisual: root.eventKey === "overview"
  readonly property bool layerVisual: root.eventKey === "layers"
  readonly property string configSignature: [root.eventKey, root.draftDuration, root.curveText, root.styleValue,
    String(root.scaleValue), String(root.dimValue), root.effectText, String(root.hasBlur), String(root.draftEnabled),
    String(root.summary.workspaceCurve || "")].join("|")

  readonly property string previewTitle: root.isEvent
    ? I18n.tr("panels.umbriel.motion.preview.eventTitle", {
        "event": root.title !== "" ? root.title : root.eventKey
      })
    : I18n.tr("panels.umbriel.motion.preview.title")

  readonly property string summaryText: {
    if (!root.isEvent) {
      return I18n.tr("panels.umbriel.motion.preview.summary", {
        "duration": String(root.draftDuration),
        "curve": root.curveText
      });
    }
    const config = root.summary;
    const state = config.enabled
      ? I18n.tr("panels.umbriel.motion.events.on")
      : I18n.tr("panels.umbriel.motion.events.off");
    let durationKey = "panels.umbriel.motion.events.durationInherited";
    if (config.durationMode === "own")
      durationKey = "panels.umbriel.motion.events.durationOwn";
    else if (config.durationMode === "default")
      durationKey = "panels.umbriel.motion.events.durationDefault";
    const duration = I18n.tr(durationKey, { "value": String(config.duration) });
    const curve = I18n.tr(config.curveInherited
      ? "panels.umbriel.motion.events.curveInherited"
      : "panels.umbriel.motion.events.curveOwn", { "curve": config.curve });
    let text = I18n.tr("panels.umbriel.motion.events.summary", {
      "state": state, "duration": duration, "curve": curve
    });
    if (config.workspaceCurve && config.workspaceCurve !== config.curve)
      text += " · " + I18n.tr("panels.umbriel.motion.events.workspaceCurveSummary", { "curve": config.workspaceCurve });
    if (root.hasEffect)
      text += " · " + I18n.tr("panels.umbriel.motion.events.effectSummary", { "effect": root.effectText });
    if (root.sampler.isSpring)
      text += " · " + I18n.tr("panels.umbriel.motion.events.springIgnores");
    return text;
  }

  readonly property string springNoteText: I18n.tr("panels.umbriel.motion.preview.springNote", {
    "duration": String(root.curveDuration)
  })
  readonly property string shaderNoteText: I18n.tr("panels.umbriel.motion.preview.shaderNote", {
    "effect": root.effectText
  })
  readonly property string inactiveText: {
    if (root.systemReduced) return I18n.tr("panels.umbriel.motion.preview.reducedNote");
    if (root.styleNone) return I18n.tr("panels.umbriel.motion.preview.styleNoneNote");
    if (root.global.enabled !== true) return I18n.tr("panels.umbriel.motion.preview.disabledNote");
    if (root.isEvent && root.summary.enabled !== true) return I18n.tr("panels.umbriel.motion.preview.eventDisabledNote");
    return "";
  }

  property real clock: 1

  Layout.fillWidth: true
  spacing: Style.marginS
  Accessible.role: Accessible.Grouping
  Accessible.name: root.previewTitle

  function clampRange(value, min, max) {
    return Math.max(min, Math.min(max, value));
  }

  function windowGeometry(stageW, stageH, eased) {
    const config = root.summary;
    const key = root.eventKey;
    const s = Style.uiScaleRatio;
    const baseW = Math.max(Math.round(64 * s), stageW * 0.44);
    const baseH = Math.max(Math.round(42 * s), stageH * 0.52);
    const c = root.clampRange(eased, 0, 1);
    const e = root.clampRange(eased, -0.2, 1.25);
    const startScale = root.clampRange(Number(config.scale || 0.5), 0.1, 1);
    const style = String(config.style || "popin");
    let x = (stageW - baseW) / 2;
    let y = (stageH - baseH) / 2;
    let w = baseW;
    let h = baseH;
    let scale = 1;
    let opacity = 1;

    if (key === "") {
      opacity = c;
      scale = startScale + (1 - startScale) * Math.max(0, Math.min(1.1, eased));
      y += (1 - c) * stageH * 0.18;
    } else if (key === "windows_in") {
      if (style === "none") {
        opacity = 1;
      } else if (style === "fade") {
        opacity = c;
      } else if (style === "slide") {
        opacity = c;
        x -= (1 - c) * stageW * 0.48;
      } else {
        opacity = c;
        scale = startScale + (1 - startScale) * e;
        if (style === "popin")
          y += (1 - c) * stageH * 0.1;
      }
    } else if (key === "windows_out") {
      if (style === "none") {
        opacity = 1;
      } else if (style === "fade") {
        opacity = 1 - c;
      } else if (style === "slide") {
        opacity = 1 - c;
        x -= c * stageW * 0.48;
      } else {
        opacity = 1 - c;
        scale = 1 - (1 - startScale) * Math.max(0, Math.min(1.15, eased));
        if (style === "popin")
          y += c * stageH * 0.1;
      }
    } else if (key === "windows_minimize") {
      scale = 1 - (1 - startScale) * Math.max(0, Math.min(1.15, eased));
      y += c * stageH * 0.36;
      opacity = 1 - root.clampRange((eased - 0.42) / 0.58, 0, 1);
    } else if (key === "windows_move") {
      x -= (1 - c) * stageW * 0.36;
      y += (1 - c) * stageH * 0.14;
    } else if (key === "windows_resize") {
      w = baseW * (0.62 + 0.38 * c);
      h = baseH * (0.68 + 0.32 * c);
      x = (stageW - w) / 2;
      y = (stageH - h) / 2;
    } else if (key === "windows_opacity") {
      opacity = 0.32 + 0.68 * c;
    } else if (key === "scratchpad") {
      opacity = c;
      y += (1 - c) * stageH * 0.42;
    } else if (key === "layers") {
      opacity = c;
    }

    return {
      x: Math.round(x),
      y: Math.round(y),
      width: Math.round(Math.max(1, w)),
      height: Math.round(Math.max(1, h)),
      scale: Math.max(0.05, scale),
      opacity: root.clampRange(opacity, 0, 1)
    };
  }

  function reset() {
    run.stop();
    root.clock = root.eventKey === "windows_out" || root.eventKey === "windows_minimize" ? 0 : 1;
    if (root.autoPlay && root.visible && root.canAnimate)
      Qt.callLater(root.replay);
  }

  function replay() {
    if (!root.canAnimate || !root.visible)
      return;
    run.stop();
    root.clock = 0;
    run.start();
  }

  onConfigSignatureChanged: root.reset()
  onCanAnimateChanged: root.reset()
  onVisibleChanged: root.reset()
  Component.onCompleted: root.reset()

  NumberAnimation {
    id: run
    target: root
    property: "clock"
    from: 0
    to: 1
    duration: root.previewDuration
    easing.type: Easing.Linear
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.width >= Math.round(560 * Style.uiScaleRatio) ? 2 : 1
    columnSpacing: Style.marginL
    rowSpacing: Style.marginM

    Item {
      id: stage
      readonly property real s: Style.uiScaleRatio
      readonly property real baseW: Math.max(Math.round(64 * s), width * 0.44)
      readonly property real baseH: Math.max(Math.round(42 * s), height * 0.52)
      readonly property var geom: root.windowGeometry(width, height, root.eased)

      Layout.fillWidth: true
      Layout.preferredWidth: Math.round(340 * s)
      Layout.minimumWidth: Math.round(160 * s)
      Layout.preferredHeight: Math.round(156 * s)
      Layout.fillHeight: root.width >= Math.round(560 * s)
      clip: true
      Accessible.ignored: true

      Rectangle {
        anchors.fill: parent
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
      }

      Item {
        id: windowStage
        anchors.fill: parent
        visible: !root.workspaceVisual && !root.overviewVisual && !root.layerVisual

        Rectangle {
          x: Math.round(stage.width * 0.07)
          y: Math.round(stage.height * 0.12)
          width: Math.round(stage.width * 0.28)
          height: Math.round(stage.height * 0.26)
          radius: Style.radiusXS
          color: HydraColor.mSurfaceContainerHigh
          opacity: 0.75
        }

        Rectangle {
          x: Math.round(stage.width * 0.65)
          y: Math.round(stage.height * 0.58)
          width: Math.round(stage.width * 0.27)
          height: Math.round(stage.height * 0.3)
          radius: Style.radiusXS
          color: HydraColor.mSurfaceContainerHigh
          opacity: 0.75
        }

        Rectangle {
          id: ghostWindow
          x: Math.round((stage.width - stage.baseW) / 2)
          y: Math.round((stage.height - stage.baseH) / 2)
          width: Math.round(stage.baseW)
          height: Math.round(stage.baseH)
          radius: Style.radiusS
          color: "transparent"
          border.color: Qt.alpha(HydraColor.mOutline, 0.35)
          border.width: Style.borderS
        }

        Rectangle {
          anchors.fill: parent
          visible: root.eventKey === "scratchpad"
          radius: Style.radiusM
          color: HydraColor.mShadow
          opacity: root.eventKey === "scratchpad"
            ? root.clampRange(root.dimValue, 0, 1) * 0.45 * root.sweep
            : 0
        }

        Rectangle {
          id: sampleWindow
          x: stage.geom.x
          y: stage.geom.y
          width: stage.geom.width
          height: stage.geom.height
          radius: Style.radiusS
          color: HydraColor.mPrimaryContainer
          border.color: root.eventKey === "border" ? HydraColor.mOutline : HydraColor.mPrimary
          border.width: Style.borderS
          opacity: stage.geom.opacity
          scale: stage.geom.scale
          transformOrigin: Item.Center

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: Style.marginS
            spacing: Style.marginXXS

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginXXS

              Repeater {
                model: 3
                delegate: Rectangle {
                  required property int index
                  Layout.preferredWidth: Math.max(3, Math.round(5 * stage.s))
                  Layout.preferredHeight: Layout.preferredWidth
                  radius: width / 2
                  color: index === 2 ? HydraColor.mPrimary : HydraColor.mOnPrimaryContainer
                }
              }

              Item { Layout.fillWidth: true }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: Math.max(2, Math.round(3 * stage.s))
              Layout.maximumWidth: Math.round(90 * stage.s)
              radius: height / 2
              color: HydraColor.mOnPrimaryContainer
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.minimumHeight: Math.round(12 * stage.s)
              radius: Style.radiusXS
              color: HydraColor.mSurfaceContainerHigh
            }
          }

          Rectangle {
            anchors.fill: parent
            radius: sampleWindow.radius
            visible: root.eventKey === "dialogs"
            color: HydraColor.mShadow
            opacity: root.eventKey === "dialogs"
              ? root.clampRange(root.dimValue, 0, 1) * root.sweep
              : 0
          }

          Rectangle {
            anchors.fill: parent
            radius: sampleWindow.radius
            visible: root.eventKey === "dim_unfocused"
            color: HydraColor.mShadow
            opacity: root.eventKey === "dim_unfocused"
              ? root.clampRange(root.dimValue, 0, 1) * root.sweep
              : 0
          }

          Rectangle {
            anchors.fill: parent
            radius: sampleWindow.radius
            visible: root.eventKey === "border"
            color: "transparent"
            border.color: HydraColor.mPrimary
            border.width: Math.max(Style.borderM, Math.round(2 * stage.s))
            opacity: root.eventKey === "border" ? root.sweep : 0
          }

          Rectangle {
            anchors.centerIn: parent
            width: parent.width + Math.round(8 * stage.s)
            height: parent.height + Math.round(8 * stage.s)
            radius: parent.radius + Math.round(4 * stage.s)
            visible: root.eventKey === "border"
            color: "transparent"
            border.color: HydraColor.mPrimary
            border.width: Style.borderM
            opacity: root.eventKey === "border" ? 0.22 * root.sweep : 0
          }
        }

        Rectangle {
          id: dialogCard
          visible: root.eventKey === "dialogs"
          width: Math.round(stage.baseW * 0.58)
          height: Math.round(stage.baseH * 0.42)
          x: Math.round((stage.width - width) / 2)
          y: Math.round((stage.height - height) / 2 + (1 - root.sweep) * stage.height * 0.12)
          radius: Style.radiusXS
          color: HydraColor.mSurfaceContainerHighest
          border.color: HydraColor.mPrimary
          border.width: Style.borderS
          opacity: root.eventKey === "dialogs" ? root.sweep : 0
          scale: 0.86 + 0.14 * root.sweep
          transformOrigin: Item.Center

          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.marginS
            anchors.rightMargin: Style.marginS
            y: Math.round(parent.height * 0.34)
            height: Math.max(2, Math.round(3 * stage.s))
            radius: height / 2
            color: HydraColor.mOnSurface
            opacity: 0.75
          }

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.marginS
            y: Math.round(parent.height * 0.58)
            width: Math.round(parent.width * 0.52)
            height: Math.max(2, Math.round(3 * stage.s))
            radius: height / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.8
          }
        }
      }

      Item {
        id: workspacesStage
        anchors.fill: parent
        visible: root.workspaceVisual
        readonly property real s: stage.s
        readonly property real cardW: Math.min(Math.round(150 * s), width * 0.42)
        readonly property real cardH: Math.max(Math.round(44 * s), height * 0.62)
        readonly property real gap: Math.round(10 * s)
        readonly property real baseX: Math.round((width - cardW) / 2)
        readonly property real baseY: Math.round((height - cardH) / 2)
        readonly property bool reveal: root.styleValue === "reveal"

        Rectangle {
          visible: workspacesStage.reveal
          x: workspacesStage.baseX
          y: workspacesStage.baseY
          width: Math.round(workspacesStage.cardW)
          height: Math.round(workspacesStage.cardH)
          radius: Style.radiusS
          color: HydraColor.mSurfaceContainerHigh
          opacity: 0.88

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.marginM
            y: Math.round(parent.height * 0.3)
            width: Math.round(parent.width * 0.45)
            height: Math.max(2, Math.round(3 * workspacesStage.s))
            radius: height / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.7
          }
        }

        Item {
          id: revealClip
          visible: workspacesStage.reveal
          x: workspacesStage.baseX
          y: workspacesStage.baseY
          width: Math.round(workspacesStage.cardW * root.sweep)
          height: Math.round(workspacesStage.cardH)
          clip: true

          Rectangle {
            x: 0
            y: 0
            width: Math.round(workspacesStage.cardW)
            height: Math.round(workspacesStage.cardH)
            radius: Style.radiusS
            color: HydraColor.mPrimaryContainer
            border.color: HydraColor.mPrimary
            border.width: Style.borderS

            Rectangle {
              anchors.left: parent.left
              anchors.leftMargin: Style.marginM
              y: Math.round(parent.height * 0.28)
              width: Math.round(parent.width * 0.5)
              height: Math.max(2, Math.round(3 * workspacesStage.s))
              radius: height / 2
              color: HydraColor.mOnPrimaryContainer
              opacity: 0.9
            }

            Rectangle {
              anchors.left: parent.left
              anchors.leftMargin: Style.marginM
              y: Math.round(parent.height * 0.52)
              width: Math.round(parent.width * 0.68)
              height: Math.max(2, Math.round(3 * workspacesStage.s))
              radius: height / 2
              color: HydraColor.mOnPrimaryContainer
              opacity: 0.55
            }
          }
        }

        Rectangle {
          visible: workspacesStage.reveal
          x: workspacesStage.baseX + revealClip.width - Math.round(1.5 * workspacesStage.s)
          y: workspacesStage.baseY
          width: Math.max(1, Math.round(3 * workspacesStage.s))
          height: Math.round(workspacesStage.cardH)
          radius: width / 2
          color: HydraColor.mPrimary
          opacity: root.sweep > 0 && root.sweep < 1 ? 0.9 : 0
        }

        Rectangle {
          visible: !workspacesStage.reveal
          x: Math.round(workspacesStage.baseX - root.travel * (workspacesStage.cardW + workspacesStage.gap))
          y: workspacesStage.baseY
          width: Math.round(workspacesStage.cardW)
          height: Math.round(workspacesStage.cardH)
          radius: Style.radiusS
          color: HydraColor.mSurfaceContainerHigh

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.marginM
            y: Math.round(parent.height * 0.3)
            width: Math.round(parent.width * 0.45)
            height: Math.max(2, Math.round(3 * workspacesStage.s))
            radius: height / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.7
          }
        }

        Rectangle {
          visible: !workspacesStage.reveal
          x: Math.round(workspacesStage.baseX + (1 - root.travel) * (workspacesStage.cardW + workspacesStage.gap))
          y: workspacesStage.baseY
          width: Math.round(workspacesStage.cardW)
          height: Math.round(workspacesStage.cardH)
          radius: Style.radiusS
          color: HydraColor.mPrimaryContainer
          border.color: HydraColor.mPrimary
          border.width: Style.borderS

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.marginM
            y: Math.round(parent.height * 0.28)
            width: Math.round(parent.width * 0.5)
            height: Math.max(2, Math.round(3 * workspacesStage.s))
            radius: height / 2
            color: HydraColor.mOnPrimaryContainer
            opacity: 0.9
          }

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.marginM
            y: Math.round(parent.height * 0.52)
            width: Math.round(parent.width * 0.68)
            height: Math.max(2, Math.round(3 * workspacesStage.s))
            radius: height / 2
            color: HydraColor.mOnPrimaryContainer
            opacity: 0.55
          }
        }
      }

      Item {
        id: overviewStage
        anchors.fill: parent
        visible: root.overviewVisual
        readonly property real s: stage.s
        readonly property real cardW: Math.max(Math.round(28 * s), Math.min(Math.round(92 * s), width * 0.22))
        readonly property real cardH: Math.max(Math.round(16 * s), Math.min(Math.round(52 * s), height * 0.24))
        readonly property real gap: Math.round(6 * s)
        readonly property real workspaceTravel: root.overviewVisual
          ? Motion.evaluate(root.workspaceSampler, root.clock * root.previewDuration / root.workspaceDuration) : 0
        readonly property real spread: 0.72 + 0.28 * Math.max(0, Math.min(1.15, workspaceTravel))

        Repeater {
          model: 6
          delegate: Rectangle {
            required property int index
            readonly property int col: index % 3
            readonly property int row: Math.floor(index / 3)
            readonly property real cardW: overviewStage.cardW
            readonly property real cardH: overviewStage.cardH
            readonly property real baseCenterX: overviewStage.width / 2 + (col - 1) * (cardW + overviewStage.gap)
            readonly property real baseCenterY: overviewStage.height / 2 + (row - 0.5) * (cardH + overviewStage.gap)

            width: Math.round(cardW)
            height: Math.round(cardH)
            x: Math.round(overviewStage.width / 2 + (baseCenterX - overviewStage.width / 2) * overviewStage.spread - width / 2)
            y: Math.round(overviewStage.height / 2 + (baseCenterY - overviewStage.height / 2) * overviewStage.spread - height / 2)
            radius: Style.radiusXS
            color: index === 0 ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
            border.color: index === 0 ? HydraColor.mPrimary : "transparent"
            border.width: index === 0 ? Style.borderS : 0
            opacity: root.sweep
            scale: 0.82 + 0.18 * Math.max(0, Math.min(1.1, root.travel))
            transformOrigin: Item.Center

            Rectangle {
              x: Math.round(5 * overviewStage.s)
              y: Math.round(5 * overviewStage.s)
              width: Math.max(8 * overviewStage.s, parent.width * 0.45)
              height: Math.max(2, Math.round(2 * overviewStage.s))
              radius: height / 2
              color: index === 0 ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
              opacity: 0.7
            }
          }
        }
      }

      Item {
        id: layerStage
        anchors.fill: parent
        visible: root.layerVisual
        readonly property real s: stage.s
        readonly property real margin: Math.round(8 * s)

        Rectangle {
          id: layerTop
          x: Math.round((layerStage.width - width) / 2)
          y: Math.round(-height + root.sweep * (height + layerStage.margin))
          width: Math.round(layerStage.width * 0.58)
          height: Math.round(layerStage.height * 0.16)
          radius: Style.radiusXS
          color: HydraColor.mSurfaceContainerHigh
          opacity: root.sweep

          Rectangle {
            x: Math.round(6 * layerStage.s)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(6 * layerStage.s, parent.width * 0.28)
            height: Math.max(2, Math.round(2 * layerStage.s))
            radius: height / 2
            color: HydraColor.mOnSurfaceVariant
            opacity: 0.75
          }

          Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: Math.round(6 * layerStage.s)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(4, Math.round(4 * layerStage.s))
            height: width
            radius: width / 2
            color: HydraColor.mPrimary
          }
        }

        Rectangle {
          id: layerSide
          x: Math.round(layerStage.width - width - layerStage.margin + (1 - root.sweep) * width)
          y: Math.round((layerStage.height - height) / 2)
          width: Math.round(layerStage.width * 0.24)
          height: Math.round(layerStage.height * 0.58)
          radius: Style.radiusXS
          color: HydraColor.mPrimaryContainer
          border.color: HydraColor.mPrimary
          border.width: Style.borderS
          opacity: root.sweep

          Rectangle {
            x: Math.round(5 * layerStage.s)
            y: Math.round(7 * layerStage.s)
            width: Math.max(8 * layerStage.s, parent.width * 0.55)
            height: Math.max(2, Math.round(3 * layerStage.s))
            radius: height / 2
            color: HydraColor.mOnPrimaryContainer
            opacity: 0.85
          }

          Rectangle {
            x: Math.round(5 * layerStage.s)
            y: Math.round(16 * layerStage.s)
            width: Math.max(6 * layerStage.s, parent.width * 0.7)
            height: Math.max(2, Math.round(2 * layerStage.s))
            radius: height / 2
            color: HydraColor.mOnPrimaryContainer
            opacity: 0.55
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        enabled: root.canAnimate
        cursorShape: Qt.PointingHandCursor
        onClicked: root.replay()
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS

      NLabel {
        Layout.fillWidth: true
        visible: root.showHeading
        label: root.previewTitle
        description: I18n.tr("panels.umbriel.motion.preview.caption")
      }

      NText {
        Layout.fillWidth: true
        text: root.summaryText
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.sampler.isSpring
        text: root.springNoteText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.hasEffect
        text: root.shaderNoteText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.hasBlur
        text: I18n.tr("panels.umbriel.motion.preview.blurNote")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.dimIsZero
        text: I18n.tr("panels.umbriel.motion.preview.dimZeroNote")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.inactiveText !== ""
        text: root.inactiveText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: I18n.tr("panels.umbriel.motion.preview.replay")
          icon: "player-play"
          outlined: true
          enabled: root.canAnimate
          onClicked: root.replay()
        }

        NSlider {
          id: scrubber
          Layout.fillWidth: true
          Layout.alignment: Qt.AlignVCenter
          from: 0
          to: 1
          stepSize: 0.01
          snapAlways: true
          value: root.clock
          enabled: root.canAnimate
          onMoved: {
            run.stop();
            root.clock = scrubber.value;
          }
        }

        NText {
          Layout.alignment: Qt.AlignVCenter
          text: Math.round(root.clock * 100) + "%"
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeXS
          family: Settings.data.ui.fontFixed
          elide: Text.ElideNone
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.canAnimate
        text: I18n.tr("panels.umbriel.motion.preview.scrubHint")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
}
