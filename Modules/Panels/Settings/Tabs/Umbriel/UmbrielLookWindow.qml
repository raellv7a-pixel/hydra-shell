pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Widgets

// Illustrative Hydra window for the look preview. It never renders a real
// compositor surface and keeps painting cheap: a translucent tonal fill
// stands in for background blur, and soft shadows use layered planes.
Item {
  id: root

  property real borderWidth: 2
  property real outerBorderWidth: 0
  property real cornerRadius: 10
  property color borderColor: "#7aa3ffff"
  property color outerColor: "#1a1a1fff"
  property bool shadowEnabled: true
  property real shadowOffsetX: 2
  property real shadowOffsetY: 2
  property real shadowSoftness: 10
  property color shadowColor: "#0000007f"
  property bool blurEnabled: true
  property real blurRadius: 5
  property color surfaceColor: "#141419ff"
  property color textPrimary: "#e8e8eaff"
  property color textMuted: "#8a8a92ff"
  property color accentColor: "#7aa3ffff"
  property real windowOpacity: 1
  property bool titleBarVisible: false
  property real titleBarHeight: 28
  property color titleBarColor: "#292933ff"
  property color titleBarTextColor: "#e8e8eaff"
  property string title: ""

  Accessible.ignored: true

  readonly property real minSide: Math.min(root.width, root.height)
  readonly property real radius: Math.max(0, Math.min(root.cornerRadius, root.width / 2, root.height / 2))
  readonly property real innerWidth: {
    if (root.borderWidth <= 0) return 0;
    return Math.min(root.borderWidth, Math.max(4, root.minSide * 0.2));
  }
  readonly property real outerWidth: {
    if (root.outerBorderWidth <= 0) return 0;
    return Math.min(root.outerBorderWidth, Math.max(4, root.minSide * 0.2));
  }
  readonly property real frostAmount: root.blurEnabled
    ? Math.max(0.56, 0.82 - 0.16 * Math.min(1, Math.max(0, root.blurRadius) / 25))
    : 1
  readonly property color bodyTop: root.blurEnabled ? root.shade(root.surfaceColor, 1, root.frostAmount) : root.surfaceColor
  readonly property color bodyBottom: root.blurEnabled
    ? root.shade(root.surfaceColor, 0.92, root.frostAmount * 0.94)
    : root.shade(root.surfaceColor, 0.92, 1)
  readonly property real safeTitleHeight: {
    if (!root.titleBarVisible || root.height <= 0) return 0;
    const preferred = Math.min(root.titleBarHeight, root.height * 0.3);
    return Math.max(Math.min(14, root.height), preferred);
  }
  readonly property real shadowDx: {
    const limit = Math.max(4, root.minSide * 0.08);
    return Math.max(-limit, Math.min(limit, root.shadowOffsetX));
  }
  readonly property real shadowDy: {
    const limit = Math.max(4, root.minSide * 0.08);
    return Math.max(-limit, Math.min(limit, root.shadowOffsetY));
  }
  readonly property real shadowSpread: root.shadowEnabled
    ? Math.min(root.minSide * 0.12, Math.max(0, root.shadowSoftness) * 0.75)
    : 0
  readonly property real shadowLayerAlpha: Math.max(0, Math.min(1, root.shadowColor.a * 0.13))
  readonly property real accentHeight: Math.max(3, Math.round(5 * Style.uiScaleRatio))
  readonly property real lineHeight: Math.max(2, Math.round(4 * Style.uiScaleRatio))
  readonly property real lineGap: Math.max(4, Math.round(6 * Style.uiScaleRatio))

  function shade(color, factor, alphaScale) {
    const alpha = Math.max(0, Math.min(1, color.a * alphaScale));
    return Qt.rgba(color.r * factor, color.g * factor, color.b * factor, alpha);
  }

  opacity: root.windowOpacity

  Behavior on opacity {
    enabled: Style.animationFast > 0
    NumberAnimation {
      duration: Style.animationFast
      easing.type: Easing.OutCubic
    }
  }

  Behavior on borderColor {
    enabled: Style.animationFast > 0
    ColorAnimation {
      duration: Style.animationFast
      easing.type: Easing.OutCubic
    }
  }

  Repeater {
    model: root.shadowEnabled ? 8 : 0

    delegate: Rectangle {
      required property int index

      readonly property real t: (index + 1) / 8

      x: root.shadowDx - root.shadowSpread * t
      y: root.shadowDy - root.shadowSpread * t
      width: root.width + root.shadowSpread * t * 2
      height: root.height + root.shadowSpread * t * 2
      radius: root.radius + root.shadowSpread * t
      color: Qt.rgba(root.shadowColor.r, root.shadowColor.g, root.shadowColor.b, root.shadowLayerAlpha)
    }
  }

  Rectangle {
    id: outerRing

    visible: root.outerWidth > 0
    x: -root.outerWidth
    y: -root.outerWidth
    width: root.width + root.outerWidth * 2
    height: root.height + root.outerWidth * 2
    radius: root.radius + root.outerWidth
    color: "transparent"
    border.width: root.outerWidth
    border.color: root.outerColor
  }

  Rectangle {
    id: windowBody

    anchors.fill: parent
    radius: root.radius
    gradient: Gradient {
      GradientStop { position: 0; color: root.bodyTop }
      GradientStop { position: 1; color: root.bodyBottom }
    }
    border.width: root.innerWidth
    border.color: root.borderColor

    Rectangle {
      id: titleBar

      visible: root.titleBarVisible && root.safeTitleHeight > 0
      x: root.innerWidth
      y: root.innerWidth
      width: Math.max(0, windowBody.width - root.innerWidth * 2)
      height: root.safeTitleHeight
      topLeftRadius: Math.max(0, root.radius - root.innerWidth)
      topRightRadius: Math.max(0, root.radius - root.innerWidth)
      bottomLeftRadius: 0
      bottomRightRadius: 0
      color: root.titleBarColor

      NText {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Math.round(10 * Style.uiScaleRatio)
        anchors.rightMargin: Math.round(10 * Style.uiScaleRatio)
        text: root.title
        pointSize: Style.fontSizeXS
        font.weight: Style.fontWeightMedium
        color: root.titleBarTextColor
        elide: Text.ElideRight
        Accessible.ignored: true
      }
    }

    Item {
      id: content

      x: root.innerWidth + Math.round(14 * Style.uiScaleRatio)
      y: root.innerWidth + root.safeTitleHeight + Math.round(12 * Style.uiScaleRatio)
      width: Math.max(0, windowBody.width - x * 2)
      height: Math.max(0, windowBody.height - y - root.innerWidth - Math.round(12 * Style.uiScaleRatio))
      Accessible.ignored: true

      Column {
        anchors.fill: parent
        spacing: root.lineGap

        Rectangle {
          width: Math.min(parent.width, Math.max(root.accentHeight * 5, Math.round(46 * Style.uiScaleRatio)))
          height: root.accentHeight
          radius: height / 2
          color: root.accentColor
        }

        Rectangle {
          visible: content.height >= root.accentHeight + root.lineGap + root.lineHeight
          width: Math.round(parent.width * 0.78)
          height: root.lineHeight
          radius: height / 2
          color: Qt.alpha(root.textPrimary, 0.78)
        }

        Rectangle {
          visible: content.height >= root.accentHeight + root.lineGap * 2 + root.lineHeight * 2
          width: Math.round(parent.width * 0.58)
          height: root.lineHeight
          radius: height / 2
          color: Qt.alpha(root.textMuted, 0.75)
        }

        Rectangle {
          visible: content.height >= root.accentHeight + root.lineGap * 3 + root.lineHeight * 3
          width: Math.round(parent.width * 0.68)
          height: root.lineHeight
          radius: height / 2
          color: Qt.alpha(root.textMuted, 0.55)
        }
      }
    }
  }
}
