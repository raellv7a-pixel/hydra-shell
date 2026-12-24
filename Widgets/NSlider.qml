import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import qs.Commons
import qs.Services.UI

Slider {
  id: root

  readonly property bool sliderActive: activeFocus || pressed
  property color fillColor: HydraColor.mPrimary
  property var cutoutColor: HydraColor.mSurface
  property bool snapAlways: true
  property real heightRatio: 0.7
  property var tooltipText
  property string tooltipDirection: "auto"
  property bool hovering: false
  property bool luminous: Luminous.inSettings(root)
  property var referenceValue
  readonly property bool effortStyle: root.luminous && root.horizontal

  readonly property color effectiveFillColor: enabled ? (root.luminous ? Luminous.accent : fillColor) : (root.luminous ? Luminous.outline : HydraColor.mOutline)

  readonly property real knobDiameter: Math.round((Style.baseWidgetSize * heightRatio * Style.uiScaleRatio) / 2) * 2
  readonly property real handleWidth: Math.max(3, Math.round(4 * Style.uiScaleRatio))
  readonly property real handleTouchWidth: Math.max(knobDiameter, Math.round(28 * Style.uiScaleRatio))
  readonly property real trackHeight: Math.max(6, Math.round(8 * Style.uiScaleRatio))
  readonly property real trackRadius: Math.min(Style.iRadiusL, trackHeight / 2)
  readonly property real cutoutExtra: Math.round((Style.baseWidgetSize * 0.1 * Style.uiScaleRatio) / 2) * 2
  readonly property real effortThumbSize: Math.round(15 * Style.uiScaleRatio)
  readonly property real effortTrackHeight: Math.max(3, Math.round(5 * Style.uiScaleRatio))

  padding: cutoutExtra / 2

  snapMode: snapAlways ? Slider.SnapAlways : Slider.SnapOnRelease
  implicitHeight: Math.max(trackHeight, knobDiameter)

  background: Item {
    id: bgContainer
    x: root.leftPadding
    y: root.topPadding + Style.pixelAlignCenter(root.availableHeight, root.trackHeight)
    implicitWidth: Style.sliderWidth
    implicitHeight: root.trackHeight
    width: root.availableWidth
    height: root.trackHeight

    readonly property real fillWidth: root.visualPosition * width

    // Background track
    Shape {
      anchors.fill: parent
      visible: bgContainer.width > 0 && bgContainer.height > 0 && !root.effortStyle
      preferredRendererType: Shape.CurveRenderer
      asynchronous: true

      ShapePath {
        id: bgPath
        strokeColor: "transparent"
        strokeWidth: 0
        fillColor: root.luminous ? HydraColor.blend(Luminous.surface, Luminous.outline, 0.4) : HydraColor.mSurfaceContainerHighest

        readonly property real w: bgContainer.width
        readonly property real h: bgContainer.height
        readonly property real r: root.trackRadius

        startX: r
        startY: 0

        PathLine {
          x: bgPath.w - bgPath.r
          y: 0
        }
        PathArc {
          x: bgPath.w
          y: bgPath.r
          radiusX: bgPath.r
          radiusY: bgPath.r
        }
        PathLine {
          x: bgPath.w
          y: bgPath.h - bgPath.r
        }
        PathArc {
          x: bgPath.w - bgPath.r
          y: bgPath.h
          radiusX: bgPath.r
          radiusY: bgPath.r
        }
        PathLine {
          x: bgPath.r
          y: bgPath.h
        }
        PathArc {
          x: 0
          y: bgPath.h - bgPath.r
          radiusX: bgPath.r
          radiusY: bgPath.r
        }
        PathLine {
          x: 0
          y: bgPath.r
        }
        PathArc {
          x: bgPath.r
          y: 0
          radiusX: bgPath.r
          radiusY: bgPath.r
        }
      }
    }

    LinearGradient {
      id: fillGradient
      x1: 0
      y1: 0
      x2: root.availableWidth
      y2: 0
      GradientStop {
        position: 0.0
        color: effectiveFillColor
      }
      GradientStop {
        position: 1.0
        color: effectiveFillColor
      }
    }

    // Active/filled track
    Shape {
      width: bgContainer.fillWidth
      height: bgContainer.height
      visible: bgContainer.fillWidth > 0 && bgContainer.height > 0 && !root.effortStyle
      preferredRendererType: Shape.CurveRenderer
      asynchronous: true
      clip: true

      ShapePath {
        id: fillPath
        strokeColor: "transparent"
        fillGradient: fillGradient

        readonly property real fullWidth: root.availableWidth
        readonly property real h: root.trackHeight
        readonly property real r: root.trackRadius

        startX: r
        startY: 0

        PathLine {
          x: fillPath.fullWidth - fillPath.r
          y: 0
        }
        PathArc {
          x: fillPath.fullWidth
          y: fillPath.r
          radiusX: fillPath.r
          radiusY: fillPath.r
        }
        PathLine {
          x: fillPath.fullWidth
          y: fillPath.h - fillPath.r
        }
        PathArc {
          x: fillPath.fullWidth - fillPath.r
          y: fillPath.h
          radiusX: fillPath.r
          radiusY: fillPath.r
        }
        PathLine {
          x: fillPath.r
          y: fillPath.h
        }
        PathArc {
          x: 0
          y: fillPath.h - fillPath.r
          radiusX: fillPath.r
          radiusY: fillPath.r
        }
        PathLine {
          x: 0
          y: fillPath.r
        }
        PathArc {
          x: fillPath.r
          y: 0
          radiusX: fillPath.r
          radiusY: fillPath.r
        }
      }
    }

    // Material 3 gap around the handle
    Rectangle {
      id: knobCutout
      visible: !root.effortStyle
      implicitWidth: root.handleWidth + root.cutoutExtra
      implicitHeight: root.knobDiameter + root.cutoutExtra
      radius: Math.min(Style.iRadiusL, width / 2)
      color: root.cutoutColor !== undefined ? root.cutoutColor : HydraColor.mSurface
      x: root.visualPosition * (root.availableWidth - root.handleTouchWidth) + (root.handleTouchWidth - width) / 2
      anchors.verticalCenter: parent.verticalCenter
    }

    // Effort slider concept inspired by Bruno Delorence
    // https://brunodelorence.com/components/effort-slider
    // Original Hydra implementation; no upstream code copied.
    Loader {
      id: effortTrackLoader
      anchors.fill: parent
      active: root.effortStyle
      visible: active
      sourceComponent: Item {
        id: effortTrack
        width: effortTrackLoader.width
        height: effortTrackLoader.height

        readonly property real trackX: root.handleTouchWidth / 2
        readonly property real trackWidth: Math.max(0, width - root.handleTouchWidth)
        readonly property real trackHeight: root.effortTrackHeight
        readonly property real trackY: Style.pixelAlignCenter(height, trackHeight)
        readonly property real fillWidth: (root.mirrored ? 1 - root.visualPosition : root.visualPosition) * trackWidth
        readonly property color startColor: root.enabled ? Luminous.accent : Luminous.outline
        readonly property color endColor: root.enabled ? Luminous.echo : Luminous.outline

        readonly property real totalSteps: {
          if (!(root.stepSize > 0))
            return 0;
          const span = Math.abs(root.to - root.from);
          if (!(span > 0))
            return 0;
          const steps = span / root.stepSize;
          return isFinite(steps) ? steps : 0;
        }
        readonly property real minTickSpacing: Math.max(6, Math.round(6 * Style.uiScaleRatio))
        readonly property int widthMarks: trackWidth > 0 ? Math.max(2, Math.floor(trackWidth / minTickSpacing) + 1) : 0
        readonly property int targetMarks: Math.min(41, widthMarks)
        readonly property int tickIntervals: {
          if (trackWidth <= 0 || root.from === root.to)
            return 0;
          const limit = Math.min(40, Math.max(1, targetMarks - 1));
          if (Number.isInteger(totalSteps) && totalSteps > 0) {
            if (totalSteps <= limit)
              return totalSteps;
            for (let divisor = limit; divisor >= Math.ceil(limit / 2); --divisor) {
              if (totalSteps % divisor === 0)
                return divisor;
            }
          }
          if (limit >= 5)
            return Math.floor(limit / 5) * 5;
          return limit;
        }
        readonly property int tickCount: tickIntervals > 0 ? tickIntervals + 1 : 0
        readonly property real tickWidth: Math.max(1, Math.round(1.5 * Style.uiScaleRatio))
        readonly property real tickHeight: Math.max(1, Math.round(7 * Style.uiScaleRatio))
        readonly property real tickMajorHeight: Math.max(1, Math.round(11 * Style.uiScaleRatio))

        readonly property bool hasReference: {
          if (typeof root.referenceValue !== "number" || !isFinite(root.referenceValue) || root.to === root.from)
            return false;
          const lo = Math.min(root.from, root.to);
          const hi = Math.max(root.from, root.to);
          return root.referenceValue >= lo && root.referenceValue <= hi;
        }
        readonly property real referenceFraction: hasReference ? (root.referenceValue - root.from) / (root.to - root.from) : 0

        Rectangle {
          x: effortTrack.trackX
          y: effortTrack.trackY
          width: effortTrack.trackWidth
          height: effortTrack.trackHeight
          radius: Math.min(Luminous.radius, height / 2)
          color: root.enabled ? HydraColor.blend(Luminous.surface, Luminous.outline, 0.45) : Qt.alpha(Luminous.outline, 0.35)
        }

        Item {
          id: effortFillClip
          visible: width > 0
          x: root.mirrored ? effortTrack.trackX + effortTrack.trackWidth - width : effortTrack.trackX
          y: effortTrack.trackY
          width: effortTrack.fillWidth
          height: effortTrack.trackHeight
          clip: true

          Rectangle {
            x: effortTrack.trackX - effortFillClip.x
            y: 0
            width: effortTrack.trackWidth
            height: effortTrack.trackHeight
            radius: Math.min(Luminous.radius, height / 2)
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.0; color: root.mirrored ? effortTrack.endColor : effortTrack.startColor }
              GradientStop { position: 1.0; color: root.mirrored ? effortTrack.startColor : effortTrack.endColor }
            }
          }
        }

        Repeater {
          model: effortTrack.tickCount
          delegate: Rectangle {
            required property int index
            readonly property bool major: index % 5 === 0
            readonly property real fraction: index / effortTrack.tickIntervals
            readonly property real visualFraction: root.mirrored ? 1 - fraction : fraction
            readonly property bool filled: fraction <= root.position + 1e-6
            x: effortTrack.trackX + visualFraction * effortTrack.trackWidth - width / 2
            y: Math.round((effortTrack.height - height) / 2)
            width: effortTrack.tickWidth
            height: major ? effortTrack.tickMajorHeight : effortTrack.tickHeight
            radius: width / 2
            color: {
              if (!root.enabled)
                return Qt.alpha(Luminous.outline, 0.55);
              if (filled)
                return Qt.alpha(Luminous.surface, 0.7);
              return HydraColor.blend(Luminous.outline, HydraColor.mOnSurface, 0.24);
            }
          }
        }

        Rectangle {
          visible: effortTrack.hasReference && effortTrack.trackWidth > 0
          x: effortTrack.trackX + (root.mirrored ? 1 - effortTrack.referenceFraction : effortTrack.referenceFraction) * effortTrack.trackWidth - width / 2
          y: Math.round((effortTrack.height - height) / 2)
          width: Math.max(2, Math.round(2 * Style.uiScaleRatio))
          height: Math.max(1, Math.round(16 * Style.uiScaleRatio))
          radius: width / 2
          color: root.enabled ? Luminous.accent : Luminous.outline
          opacity: root.enabled ? 0.95 : 0.55
        }
      }
    }
  }

  handle: Item {
    implicitWidth: handleTouchWidth
    implicitHeight: knobDiameter
    x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
    anchors.verticalCenter: parent.verticalCenter

    Rectangle {
      visible: root.luminous && !root.effortStyle
      anchors.centerIn: parent
      width: root.handleWidth + root.cutoutExtra
      height: root.knobDiameter + root.cutoutExtra
      radius: Math.min(Style.iRadiusL, width / 2)
      color: Qt.alpha(Luminous.echo, 0.3)
      opacity: root.enabled && (root.sliderActive || root.hovering) ? 1 : 0

      Behavior on opacity {
        enabled: root.luminous && Luminous.motion
        NumberAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }
    }

    Rectangle {
      id: effortHalo
      visible: root.effortStyle
      anchors.centerIn: parent
      width: root.effortThumbSize + Math.round(8 * Style.uiScaleRatio)
      height: width
      radius: width / 2
      color: Qt.alpha(root.enabled ? Luminous.echo : Luminous.outline, 0.35)
      scale: root.enabled ? (root.pressed ? 1.28 : (root.sliderActive || root.hovering ? 1.14 : 0.92)) : 0.9
      opacity: root.enabled ? (root.pressed ? 0.85 : (root.sliderActive || root.hovering ? 0.7 : 0.25)) : 0.3

      Behavior on scale {
        enabled: root.luminous && Luminous.motion
        NumberAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }
      Behavior on opacity {
        enabled: root.luminous && Luminous.motion
        NumberAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }
    }

    Rectangle {
      id: knob
      implicitWidth: root.effortStyle ? root.effortThumbSize : (root.pressed ? Math.max(2, root.handleWidth / 2) : root.handleWidth)
      implicitHeight: root.effortStyle ? root.effortThumbSize : knobDiameter
      radius: width / 2
      color: effectiveFillColor
      border.color: root.effortStyle ? Qt.alpha(Luminous.surface, 0.55) : (root.luminous ? Luminous.surface : "transparent")
      border.width: root.luminous ? Math.max(1, Math.round(1 * Style.uiScaleRatio)) : 0
      anchors.centerIn: parent

      Rectangle {
        visible: root.effortStyle
        anchors.centerIn: parent
        width: Math.max(2, Math.round(root.effortThumbSize * 0.38))
        height: width
        radius: width / 2
        color: root.enabled ? Luminous.surface : Qt.alpha(Luminous.surface, 0.65)
      }

      Behavior on color {
        enabled: root.luminous ? Luminous.motion : true
        ColorAnimation {
          duration: root.luminous ? Luminous.fast : Style.animationFast
        }
      }
    }

    MouseArea {
      enabled: true
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      hoverEnabled: true
      acceptedButtons: Qt.NoButton // Don't accept any mouse buttons - only hover
      propagateComposedEvents: true

      onEntered: {
        root.hovering = true;
        if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.show(knob, root.tooltipText, root.tooltipDirection);
        }
      }

      onExited: {
        root.hovering = false;
        if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.hide();
        }
      }
    }

    // Hide tooltip when slider is pressed (anywhere on the slider)
    Connections {
      target: root
      function onPressedChanged() {
        if (root.pressed && root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.hide();
        }
      }
    }
  }
}
