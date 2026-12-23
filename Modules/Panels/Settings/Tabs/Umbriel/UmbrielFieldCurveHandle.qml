pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons

Item {
  id: root

  property int handleIndex: 0
  property real centerX: 0
  property real centerY: 0
  property color handleColor: HydraColor.mPrimary
  property bool editable: false
  property bool dragging: false
  property Item plotItem: null
  property string accessibleName: ""
  property string accessibleDescription: ""

  signal dragStarted(int index, real plotX, real plotY)
  signal dragMoved(int index, real plotX, real plotY)
  signal dragFinished(int index)
  signal nudged(int index, real dx, real dy, bool fine)

  readonly property real s: Style.uiScaleRatio
  readonly property real touchSize: Math.max(26, Math.round(28 * root.s))
  readonly property real dotSize: Math.max(8, Math.round(10 * root.s))
  readonly property real ringSize: root.dotSize + Math.max(6, Math.round(8 * root.s))
  readonly property bool engaged: root.dragging || root.activeFocus
  readonly property bool hovered: pointer.containsMouse

  x: Math.round(root.centerX - width / 2)
  y: Math.round(root.centerY - height / 2)
  width: root.touchSize
  height: root.touchSize
  z: root.engaged ? 4 : 3

  activeFocusOnTab: root.editable
  Accessible.role: Accessible.Slider
  Accessible.name: root.accessibleName
  Accessible.description: root.accessibleDescription
  Accessible.ignored: !root.editable

  Keys.onPressed: event => {
    if (!root.editable) {
      event.accepted = false;
      return;
    }
    let dx = 0;
    let dy = 0;
    if (event.key === Qt.Key_Left) dx = -1;
    else if (event.key === Qt.Key_Right) dx = 1;
    else if (event.key === Qt.Key_Up) dy = 1;
    else if (event.key === Qt.Key_Down) dy = -1;
    else {
      event.accepted = false;
      return;
    }
    event.accepted = true;
    root.nudged(root.handleIndex, dx, dy, (event.modifiers & Qt.ShiftModifier) !== 0);
  }

  Rectangle {
    anchors.centerIn: parent
    width: root.ringSize
    height: width
    radius: width / 2
    color: "transparent"
    border.width: Math.max(2, Math.round(2 * root.s))
    border.color: HydraColor.mPrimary
    visible: root.editable && root.activeFocus
  }

  Rectangle {
    anchors.centerIn: parent
    width: Math.max(18, Math.round(22 * root.s))
    height: width
    radius: width / 2
    color: Qt.alpha(root.handleColor, 0.12)
    opacity: root.editable && (root.hovered || root.dragging) ? 1 : 0
    Behavior on opacity {
      enabled: Luminous.motion
      NumberAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
  }

  Rectangle {
    id: dot
    anchors.centerIn: parent
    width: root.dotSize
    height: width
    radius: width / 2
    color: root.engaged ? root.handleColor : HydraColor.mSurface
    border.width: Math.max(2, Math.round(2 * root.s))
    border.color: root.engaged ? HydraColor.mSurface : root.handleColor
    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
    Behavior on border.color {
      enabled: Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    enabled: root.editable
    acceptedButtons: Qt.LeftButton
    hoverEnabled: true
    preventStealing: true
    cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

    onPressed: mouse => {
      if (mouse.button !== Qt.LeftButton || !root.editable)
        return;
      root.forceActiveFocus(Qt.MouseFocusReason);
      const point = root.plotItem
        ? root.mapToItem(root.plotItem, mouse.x, mouse.y)
        : Qt.point(mouse.x, mouse.y);
      mouse.accepted = true;
      root.dragStarted(root.handleIndex, point.x, point.y);
    }
    onPositionChanged: mouse => {
      if (!root.dragging)
        return;
      const point = root.plotItem
        ? root.mapToItem(root.plotItem, mouse.x, mouse.y)
        : Qt.point(mouse.x, mouse.y);
      root.dragMoved(root.handleIndex, point.x, point.y);
    }
    onReleased: mouse => {
      if (mouse.button !== Qt.LeftButton)
        return;
      root.dragFinished(root.handleIndex);
    }
    onCanceled: root.dragFinished(root.handleIndex)
  }
}
