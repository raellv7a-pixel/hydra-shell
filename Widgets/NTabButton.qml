import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

NStateLayer {
  id: root

  // Public properties
  property string text: ""
  property string icon: ""
  property var tooltipText
  property bool checked: false
  property int tabIndex: 0
  property real pointSize: Style.fontSizeM
  property bool isFirst: false
  property bool isLast: false
  property bool luminous: Luminous.inSettings(root)

  // Internal state
  property bool isHovered: false
  readonly property color _foregroundColor: {
    if (root.luminous)
      return root.checked ? Luminous.accent : HydraColor.mOnSurfaceVariant;
    return root.checked ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface;
  }

  signal clicked

  function activate() {
    root.clicked();
    if (root.parent && root.parent.parent && root.parent.parent.currentIndex !== undefined) {
      root.parent.parent.currentIndex = root.tabIndex;
    }
  }

  // Sizing
  Layout.fillHeight: true
  implicitWidth: contentLayout.implicitWidth + Style.margin2M

  radius: root.luminous ? Luminous.radius : height / 2
  focusPolicy: Qt.StrongFocus
  Accessible.role: Accessible.PageTab
  Accessible.name: root.text
  Accessible.selected: root.checked

  baseColor: root.checked && !root.luminous ? HydraColor.mSecondaryContainer : "transparent"
  stateColor: root._foregroundColor
  hovering: root.isHovered
  pressed: tabMouse.pressed

  // Content
  RowLayout {
    id: contentLayout
    anchors.centerIn: parent
    width: Math.min(implicitWidth, parent.width - Style.margin2S)
    spacing: (root.icon !== "" && root.text !== "") ? Style.marginXS : 0

    NIcon {
      visible: root.icon !== ""
      Layout.alignment: Qt.AlignVCenter
      icon: root.icon
      pointSize: root.pointSize * 1.2
      color: root._foregroundColor

      Behavior on color {
        enabled: root.luminous ? Luminous.motion : !HydraColor.isTransitioning
        ColorAnimation {
          duration: root.luminous ? Luminous.fast : Style.animationFast
          easing.type: Easing.OutCubic
        }
      }
    }

    NText {
      id: tabText
      visible: root.text !== ""
      Layout.alignment: Qt.AlignVCenter
      text: root.text
      pointSize: root.pointSize
      font.weight: Style.fontWeightSemiBold
      color: root._foregroundColor
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter

      Behavior on color {
        enabled: root.luminous ? Luminous.motion : !HydraColor.isTransitioning
        ColorAnimation {
          duration: root.luminous ? Luminous.fast : Style.animationFast
          easing.type: Easing.OutCubic
        }
      }
    }
  }

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: Math.max(2, Math.round(2 * Style.uiScaleRatio))
    radius: height / 2
    visible: root.luminous
    opacity: root.checked ? 1 : 0
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.0; color: Luminous.accent }
      GradientStop { position: 1.0; color: Luminous.echo }
    }

    Behavior on opacity {
      enabled: Luminous.motion
      NumberAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
    Accessible.ignored: true
  }

  // Tooltip
  Timer {
    id: tooltipTimer
    interval: 500
    onTriggered: {
      if (root.isHovered && root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
        TooltipService.show(root, root.tooltipText);
      }
    }
  }

  MouseArea {
    id: tabMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: {
      root.isHovered = true;
      if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
        tooltipTimer.start();
      }
    }
    onExited: {
      root.isHovered = false;
      tooltipTimer.stop();
      if (root.tooltipText && (!Array.isArray(root.tooltipText) || root.tooltipText.length > 0)) {
        TooltipService.hide();
      }
    }
    onClicked: {
      root.forceActiveFocus(Qt.MouseFocusReason);
      root.activate();
    }
  }

  Keys.onReturnPressed: root.activate()
  Keys.onSpacePressed: root.activate()
}
