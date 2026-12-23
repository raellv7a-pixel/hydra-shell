pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons

// Compact illustrative thumbnail for one effect entry. Animation pauses when
// hidden, on reduced motion, or for presets that explicitly opt out.
Rectangle {
  id: root

  property var entry: null
  property real paletteBrightness: 1
  required property bool inViewport

  readonly property var preset: root.entry && root.entry.preset &&
    typeof root.entry.preset === "object" && !Array.isArray(root.entry.preset)
    ? root.entry.preset : ({})
  readonly property string kind: root.entry
    ? String(root.entry.kind || root.preset.kind || "") : ""
  readonly property bool usesPalette: root.preset.palette === true
  readonly property bool hasLight: !!(root.preset.light && typeof root.preset.light === "object" &&
    !Array.isArray(root.preset.light))
  readonly property bool animated: root.kind === "border"
    ? root.preset.animated !== false : true
  readonly property real speed: {
    const value = Number(root.preset.speed ?? 1);
    return Number.isFinite(value) ? Math.max(0.1, Math.min(10, value)) : 1;
  }
  readonly property real s: Style.uiScaleRatio
  readonly property bool effectivelyVisible: root.inViewport && root.visible && (!Window.window || Window.window.visible)
  readonly property bool motionAllowed: Luminous.motion && root.effectivelyVisible && root.animated
  readonly property color accent: root.adjust(root.kindAccent(root.kind))
  readonly property color secondary: root.adjust(HydraColor.mSecondary)
  readonly property color tertiary: root.adjust(HydraColor.mTertiary)
  readonly property real mockW: Math.max(0, Math.min(root.width * 0.34, root.height * 1.45))
  readonly property real mockH: Math.max(0, root.height * 0.66)
  readonly property real mockR: Math.max(2, Math.min(Math.round(6 * root.s), Math.round(root.height * 0.14)))
  readonly property real paddingExtra: Math.max(Math.round(2 * root.s),
    Math.min(root.height * 0.15, Math.round((3 + Number(root.preset.padding ?? 0) * 0.02) * root.s)))
  property real phase: 0

  function kindAccent(kind) {
    if (kind === "border") return HydraColor.mPrimary;
    if (kind === "window") return HydraColor.mSecondary;
    if (kind === "backdrop") return HydraColor.mTertiary;
    if (kind === "screen") return HydraColor.mSecondary;
    if (kind === "cursor") return HydraColor.mTertiary;
    return HydraColor.mPrimary;
  }

  function adjust(base) {
    if (!root.usesPalette) return base;
    const factor = Math.max(0.5, Math.min(1.5, Number(root.paletteBrightness) || 1));
    if (Math.abs(factor - 1) < 0.001) return base;
    return factor > 1 ? Qt.lighter(base, factor) : Qt.darker(base, 1 / factor);
  }

  function pulse(offset) {
    const shifted = root.phase + (offset || 0);
    return 0.5 + 0.5 * Math.sin(shifted * Math.PI * 2);
  }

  implicitHeight: Math.round(56 * root.s)
  radius: Math.max(0, Luminous.radius - Style.borderS * 2)
  color: HydraColor.mSurfaceContainerLowest
  clip: true
  Accessible.ignored: true

  gradient: Gradient {
    GradientStop {
      position: 0
      color: HydraColor.blend(HydraColor.mSurfaceContainerLow, root.accent, 0.15)
    }
    GradientStop {
      position: 1
      color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mTertiary, 0.06)
    }
  }

  NumberAnimation {
    id: phaseAnimation
    target: root
    property: "phase"
    from: 0
    to: 1
    duration: Math.max(650, Math.round(1800 / root.speed))
    loops: Animation.Infinite
    running: root.motionAllowed
  }

  // Backdrop halo.
  Rectangle {
    visible: root.kind === "backdrop"
    anchors.centerIn: parent
    width: root.mockW * 1.28
    height: Math.min(root.height * 0.9, root.mockH * 1.28)
    radius: root.mockR + Math.round(4 * root.s)
    color: Qt.alpha(root.accent, 0.14 + 0.14 * root.pulse(0))
  }

  // Border glow ring.
  Rectangle {
    visible: root.kind === "border"
    anchors.centerIn: parent
    width: root.mockW + root.paddingExtra * 2
    height: root.mockH + root.paddingExtra * 2
    radius: root.mockR + root.paddingExtra
    color: "transparent"
    border.width: Math.max(1, Math.round((root.hasLight ? 2.2 : 1.8) * root.s))
    border.color: Qt.alpha(root.accent,
      root.hasLight
        ? 0.34 + 0.34 * root.pulse(0) * Math.min(1, Number(root.preset.light.intensity ?? 1))
        : 0.3 + 0.34 * root.pulse(0))
  }

  // Screen frame.
  Rectangle {
    visible: root.kind === "screen"
    anchors.fill: parent
    anchors.margins: Math.round(4 * root.s)
    radius: Math.max(0, root.radius - Style.borderS)
    color: "transparent"
    border.width: Math.max(2, Math.round(5 * root.s))
    border.color: Qt.alpha(HydraColor.mSurfaceContainerLowest, 0.72)
  }

  Rectangle {
    id: mockWindow
    visible: root.kind === "border" || root.kind === "window" ||
      root.kind === "backdrop" || root.kind === "screen"
    anchors.centerIn: parent
    width: root.mockW
    height: root.mockH
    radius: root.mockR
    color: root.kind === "backdrop"
      ? Qt.alpha(HydraColor.mSurfaceContainerHigh, 0.62 + 0.18 * root.pulse(0))
      : HydraColor.mSurfaceContainerHigh
    border.width: root.kind === "border" || root.kind === "screen"
      ? Math.max(1, Math.round(2 * root.s)) : Style.borderS
    border.color: root.kind === "border"
      ? root.accent : (root.kind === "screen" ? Qt.alpha(root.secondary, 0.55) : HydraColor.mOutline)

    Column {
      visible: root.kind === "window"
      anchors.centerIn: parent
      spacing: Math.max(2, Math.round(3 * root.s))

      Repeater {
        model: 3
        delegate: Rectangle {
          required property int index
          width: Math.max(0, mockWindow.width * 0.68)
          height: Math.max(1, Math.round(1.5 * root.s))
          radius: height / 2
          color: root.secondary
          opacity: 0.24 + 0.5 * root.pulse(index * 0.17)
        }
      }
    }

    Column {
      visible: root.kind === "backdrop"
      anchors.centerIn: parent
      spacing: Math.max(2, Math.round(3 * root.s))

      Repeater {
        model: 2
        delegate: Rectangle {
          required property int index
          width: Math.max(0, mockWindow.width * (0.62 - index * 0.14))
          height: Math.max(1, Math.round(1.5 * root.s))
          radius: height / 2
          color: root.tertiary
          opacity: 0.24 + 0.16 * root.pulse(index * 0.25)
        }
      }
    }
  }

  Item {
    id: cursorPreview
    visible: root.kind === "cursor"
    anchors.fill: parent

    Rectangle {
      anchors.centerIn: parent
      width: Math.min(parent.height * 0.82, Math.max(parent.height * 0.52,
        Math.min(parent.width * 0.28,
          Math.round((Number(root.preset.radius ?? 0) * 0.09 + 26) * root.s))))
      height: width
      radius: width / 2
      color: Qt.alpha(root.tertiary, 0.12 + 0.10 * root.pulse(0))
      border.width: Math.max(1, Math.round(1.5 * root.s))
      border.color: Qt.alpha(root.tertiary, 0.34 + 0.24 * root.pulse(0))
    }

    Repeater {
      model: 3
      delegate: Rectangle {
        required property int index
        readonly property real offset: (index + 1) * root.s * 3
        width: Math.max(2, Math.round((5 - index) * root.s))
        height: width
        radius: width / 2
        x: cursorPreview.width * 0.5 - root.mockW * 0.28 - width / 2 - offset
        y: cursorPreview.height * 0.5 + root.mockH * 0.16 - height / 2 + offset * 0.55
        color: root.tertiary
        opacity: (0.34 + 0.34 * root.pulse(index * 0.2)) * (1 - index * 0.22)
      }
    }

    Rectangle {
      anchors.centerIn: parent
      width: Math.max(4, Math.round(6 * root.s))
      height: width
      radius: width / 2
      color: HydraColor.mOnSurface
      border.width: Style.borderS
      border.color: root.accent
    }
  }

  Item {
    visible: root.kind === "animation"
    anchors.fill: parent

    Rectangle {
      x: parent.width * 0.16
      y: parent.height * 0.24
      width: Math.max(0, parent.width * 0.26)
      height: parent.height * 0.52
      radius: root.mockR
      color: HydraColor.mSurfaceContainerHigh
      border.width: Style.borderS
      border.color: HydraColor.mOutline
    }

    Rectangle {
      x: parent.width * 0.58
      y: parent.height * 0.24
      width: Math.max(0, parent.width * 0.26)
      height: parent.height * 0.52
      radius: root.mockR
      color: HydraColor.mSurfaceContainerHigh
      border.width: Style.borderS
      border.color: HydraColor.mOutline
    }

    Rectangle {
      x: parent.width * 0.16
      y: parent.height * 0.24
      width: Math.max(0, parent.width * 0.68 * root.phase)
      height: parent.height * 0.52
      radius: root.mockR
      color: Qt.alpha(root.accent, 0.72)
    }
  }

  Row {
    visible: root.usesPalette
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: Math.round(5 * root.s)
    spacing: Math.max(2, Math.round(3 * root.s))

    Repeater {
      model: 3
      delegate: Rectangle {
        required property int index
        width: Math.max(3, Math.round(4 * root.s))
        height: width
        radius: width / 2
        color: index === 0 ? root.adjust(HydraColor.mPrimary)
          : (index === 1 ? root.secondary : root.tertiary)
        opacity: 0.86
      }
    }
  }
}
