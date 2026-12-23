// From Uiverse.io by gharsh11032000 - https://uiverse.io/gharsh11032000/cuddly-turkey-5
// MIT License, Copyright (c) gharsh11032000 (Harsh Gupta)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import qs.Commons
import qs.Services.UI

FocusScope {
  id: root

  // Public properties
  property string text: ""
  property string icon: ""
  property var tooltipText
  property color backgroundColor: HydraColor.mPrimary
  property color textColor: root.backgroundColor.a === 0 ? HydraColor.mOnSurface : HydraColor.mOnPrimary
  property color hoverColor: root.outlined ? "transparent" : root.backgroundColor
  property color textHoverColor: root.outlined ? root.backgroundColor : root.textColor
  property real fontSize: Style.fontSizeM
  property int fontWeight: Style.fontWeightSemiBold
  property real iconSize: Style.fontSizeL
  property bool outlined: false
  property bool luminous: Luminous.inSettings(root)
  property int horizontalAlignment: Qt.AlignHCenter
  property real buttonRadius: Style.iRadiusS
  readonly property bool _compact: root.fontSize < Style.fontSizeM || root.iconSize < Style.fontSizeL
  readonly property bool _luminousSized: root.luminous && !root._compact
  readonly property bool _standardColors: {
    const baseBg = HydraColor.mPrimary;
    const baseFg = baseBg.a === 0 ? HydraColor.mOnSurface : HydraColor.mOnPrimary;
    const baseHover = root.outlined ? "transparent" : baseBg;
    const baseTextHover = root.outlined ? baseBg : baseFg;
    return Qt.colorEqual(root.backgroundColor, baseBg) && Qt.colorEqual(root.textColor, baseFg) && Qt.colorEqual(root.hoverColor, baseHover) && Qt.colorEqual(root.textHoverColor, baseTextHover);
  }
  readonly property bool _luminousSurface: root.luminous && root._standardColors
  readonly property bool luminousActive: root._luminousSurface && root.enabled && (root.hovered || bg.visualFocus)
  property real _glowPresence: root.luminousActive ? 1 : 0
  property real _glowSweep: root.luminousActive ? 1 : 0

  Behavior on _glowPresence {
    enabled: Luminous.motion
    NumberAnimation {
      duration: Luminous.fast
      easing.type: Easing.OutCubic
    }
  }
  Behavior on _glowSweep {
    enabled: Luminous.motion
    NumberAnimation {
      duration: Luminous.travel
      easing.type: Easing.BezierSpline; easing.bezierCurve: [0.175, 0.885, 0.32, 1.275, 1, 1]
    }
  }

  // Signals
  signal clicked
  signal rightClicked
  signal middleClicked
  signal entered
  signal exited

  // Internal properties
  property bool hovered: false
  property bool keyboardPressed: false
  readonly property bool pressed: mouseArea.pressed || keyboardPressed
  activeFocusOnTab: false
  Accessible.role: Accessible.Button
  Accessible.name: root.text || root.icon
  Accessible.onPressAction: if (root.enabled)
                              root.clicked()
  function activateFromKeyboard(event) {
    if (!event.isAutoRepeat && root.enabled) {
      root.keyboardPressed = true;
      root.clicked();
    }
  }
  Keys.onReturnPressed: event => root.activateFromKeyboard(event)
  Keys.onEnterPressed: event => root.activateFromKeyboard(event)
  Keys.onSpacePressed: event => root.activateFromKeyboard(event)
  Keys.onReleased: event => {
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
      root.keyboardPressed = false;
    else
      event.accepted = false;
  }
  onActiveFocusChanged: if (!activeFocus)
                          root.keyboardPressed = false
  readonly property color contentColor: {
    if (!root.enabled) {
      return HydraColor.mOnSurfaceVariant;
    }
    if (root._luminousSurface) {
      return HydraColor.mOnSurface;
    }
    if (root.hovered) {
      return root.textHoverColor;
    }
    if (root.outlined) {
      return root.backgroundColor;
    }
    return root.textColor;
  }

  // Dimensions - include margin so border renders cleanly at fractional scales
  implicitWidth: root._luminousSized ? bg.implicitWidth : bg.implicitWidth + 2 * Style.borderS
  implicitHeight: root._luminousSized ? Luminous.height : bg.implicitHeight + 2 * Style.borderS

  opacity: enabled ? 1.0 : 0.6

  Loader {
    id: luminousShadow
    anchors.fill: parent
    anchors.margins: Math.round(4 * Style.uiScaleRatio)
    active: root._luminousSurface && root._glowPresence > 0
    opacity: root._glowPresence
    sourceComponent: RectangularShadow {
      width: luminousShadow.width
      height: luminousShadow.height
      radius: Luminous.radius
      blur: Math.round(10 * Style.uiScaleRatio)
      spread: 0
      offset: Qt.vector2d(0, Math.round(2 * Style.uiScaleRatio))
      color: {
        const base = HydraColor.blend(Luminous.accent, Luminous.echo, 0.5);
        return Qt.alpha(base, (root.hovered || root.pressed) ? 0.28 : 0.22);
      }
      Behavior on color {
        enabled: Luminous.motion
        ColorAnimation {
          duration: Luminous.fast
          easing.type: Easing.OutCubic
        }
      }
    }
  }

  Loader {
    id: luminousGradient
    anchors.fill: parent
    z: 1
    active: root._luminousSurface && root._glowPresence > 0
    sourceComponent: Item {
      id: aura
      anchors.fill: luminousGradient
      readonly property real angle: (45 + 180 * sweep) * Math.PI / 180
      readonly property real reach: Math.sqrt(width * width + height * height) / 2
      readonly property real ring: Style.borderM
      property real sweep: root._glowSweep
      opacity: root._glowPresence
      Shape {
        anchors.fill: aura
        opacity: root.pressed ? 0.7 : 1
        antialiasing: true
        ShapePath {
          fillRule: ShapePath.OddEvenFill
          strokeWidth: -1
          fillGradient: LinearGradient {
            x1: aura.width / 2 - Math.cos(aura.angle) * aura.reach; y1: aura.height / 2 - Math.sin(aura.angle) * aura.reach
            x2: aura.width / 2 + Math.cos(aura.angle) * aura.reach; y2: aura.height / 2 + Math.sin(aura.angle) * aura.reach
            GradientStop { position: 0; color: Luminous.accent }
            GradientStop { position: 1; color: Luminous.echo }
          }
          PathRectangle {
            x: 0; y: 0
            width: aura.width; height: aura.height
            radius: Math.min(Luminous.radius, Math.min(aura.width, aura.height) / 2)
          }
          PathRectangle {
            x: aura.ring; y: aura.ring
            width: Math.max(0, aura.width - aura.ring * 2); height: Math.max(0, aura.height - aura.ring * 2)
            radius: Math.max(0, Math.min(Luminous.radius - aura.ring, Math.min(aura.width - aura.ring * 2, aura.height - aura.ring * 2) / 2))
          }
        }
      }
    }
  }

  NStateLayer {
    id: bg
    anchors.fill: parent
    anchors.margins: root._luminousSized ? 0 : Style.borderS

    implicitWidth: contentRow.implicitWidth + (root.fontSize * 2)
    implicitHeight: contentRow.implicitHeight + (root.fontSize)

    radius: root.luminous ? Luminous.radius : root.buttonRadius
    baseColor: {
      if (root._luminousSurface)
        return root.hovered ? Luminous.hover : Luminous.surface;
      if (!root.enabled)
        return root.outlined ? "transparent" : HydraColor.mSurfaceContainerHighest;
      if (root.hovered)
        return root.hoverColor;
      return root.outlined ? "transparent" : root.backgroundColor;
    }
    stateColor: root._luminousSurface ? Luminous.accent : root.contentColor
    focusColor: root._luminousSurface ? Luminous.accent : root.contentColor
    hovering: root._luminousSurface ? false : (root.enabled && root.hovered)
    pressed: root.pressed
    focus: true
    focusPolicy: Qt.StrongFocus
    focusVisible: root._luminousSurface ? false : bg.visualFocus

    border.width: root._luminousSurface ? Style.borderS : (root.outlined ? Style.borderS : 0)
    border.color: {
      if (root._luminousSurface)
        return Luminous.outline;
      if (!root.enabled)
        return HydraColor.mOutline;
      return root.outlined ? root.backgroundColor : "transparent";
    }

    // Content
    RowLayout {
      id: contentRow
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: root.horizontalAlignment === Qt.AlignLeft ? parent.left : undefined
      anchors.horizontalCenter: root.horizontalAlignment === Qt.AlignHCenter ? parent.horizontalCenter : undefined
      anchors.leftMargin: root.horizontalAlignment === Qt.AlignLeft ? Style.marginL : 0
      spacing: Style.marginXS

      // Icon (optional)
      NIcon {
        Layout.alignment: Qt.AlignVCenter
        visible: root.icon !== ""
        icon: root.icon
        pointSize: root.iconSize
        color: root.contentColor

        Behavior on color {
          enabled: !HydraColor.isTransitioning
          ColorAnimation {
            duration: root.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration
            easing.type: Easing.OutCubic
          }
        }
      }

      // Text
      NText {
        Layout.alignment: Qt.AlignVCenter
        visible: root.text !== ""
        text: root.text
        pointSize: root.fontSize
        font.weight: root.fontWeight
        color: root.contentColor

        Behavior on color {
          enabled: !HydraColor.isTransitioning
          ColorAnimation {
            duration: root.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration
            easing.type: Easing.OutCubic
          }
        }
      }
    }

    // Mouse interaction
    MouseArea {
      id: mouseArea
      anchors.fill: parent
      enabled: root.enabled
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

      onEntered: {
        root.hovered = root.enabled ? true : false;
        root.entered();
        if (root.hovered && root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.show(root, root.tooltipText);
        }
      }
      onExited: {
        root.hovered = false;
        root.exited();
        if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.hide();
        }
      }
      onPressed: mouse => {
        bg.forceActiveFocus(Qt.MouseFocusReason);
        if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.hide();
        }
        if (mouse.button === Qt.LeftButton) {
          root.clicked();
        } else if (mouse.button == Qt.RightButton) {
          root.rightClicked();
        } else if (mouse.button == Qt.MiddleButton) {
          root.middleClicked();
        }
      }

      onCanceled: {
        root.hovered = false;
        if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
          TooltipService.hide();
        }
      }
    }
  }

}
