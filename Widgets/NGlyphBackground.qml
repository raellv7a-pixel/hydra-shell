import QtQuick
import Quickshell
import qs.Commons

pragma ComponentBehavior: Bound

Item {
  id: root

  property color glowColor: HydraColor.mPrimary
  property color shapeColor: HydraColor.mOnSurface

  readonly property real _glyphScale: Math.max(0.05, Style.uiScaleRatio)
  readonly property real _atlasScale: 2
  readonly property real _cellWidth: 9 * _glyphScale
  readonly property real _cellHeight: 13 * _glyphScale
  readonly property real _atlasCellWidth: _cellWidth * _atlasScale
  readonly property real _atlasCellHeight: _cellHeight * _atlasScale
  readonly property string _glyphText: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

  readonly property bool _motionAllowed: Luminous.motion && Style.animationNormal > 0
  readonly property var _flickable: {
    let node = root.parent;
    while (node) {
      if (node instanceof Flickable)
        return node;
      node = node.parent;
    }
    return null;
  }
  readonly property bool _inView: {
    const flick = root._flickable;
    if (!flick || !flick.contentItem)
      return true;
    const pos = root.mapToItem(flick.contentItem, 0, 0);
    return pos.x + root.width > flick.contentX && pos.x < flick.contentX + flick.width
        && pos.y + root.height > flick.contentY && pos.y < flick.contentY + flick.height;
  }
  readonly property bool _windowVisible: !!Window.window && Window.window.visible
  readonly property bool _running: root.visible && root._windowVisible && root._inView && root._motionAllowed

  property real _time: 0
  property real _pointerX: 0
  property real _pointerY: 0
  property real _pointerEnergy: 0
  property real _trailX: 0
  property real _trailY: 0
  property real _trailEnergy: 0
  property real _idleTime: 1
  property real _tapX: 0
  property real _tapY: 0
  property real _tapAge: -1
  property real _hoverX: -1
  property real _hoverY: -1

  Accessible.ignored: true

  function _noteMove(px, py) {
    if (!root._motionAllowed)
      return;
    root._pointerX = px;
    root._pointerY = py;
    if (root._idleTime >= 1) {
      root._trailX = px;
      root._trailY = py;
    }
    root._idleTime = 0;
    root._pointerEnergy = 1;
    root._trailEnergy = Math.max(root._trailEnergy, 0.82);
  }

  function _noteTap(px, py) {
    if (!root._motionAllowed)
      return;
    root._tapX = Math.max(0, Math.min(root.width, px));
    root._tapY = Math.max(0, Math.min(root.height, py));
    root._tapAge = 0;
  }

  function _step(delta) {
    const dt = Math.max(0, delta);
    if (dt <= 0)
      return;

    root._time += dt;
    root._idleTime = Math.min(1, root._idleTime + dt);

    if (root._idleTime >= 1) {
      root._pointerEnergy = 0;
      root._trailEnergy = 0;
    } else {
      const wake = 1 - root._idleTime;
      root._pointerEnergy = Math.max(root._pointerEnergy * Math.exp(-dt * 3.5), wake);
      root._trailEnergy = Math.max(root._trailEnergy * Math.exp(-dt * 2.6), wake * 0.82);
    }

    if (root._trailEnergy > 0) {
      const follow = 1 - Math.exp(-dt * 3.2);
      root._trailX += (root._pointerX - root._trailX) * follow;
      root._trailY += (root._pointerY - root._trailY) * follow;
    }

    if (root._tapAge >= 0) {
      root._tapAge += dt;
      if (root._tapAge > 4)
        root._tapAge = -1;
    }
  }

  on_MotionAllowedChanged: {
    if (!root._motionAllowed) {
      root._time = 0;
      root._pointerEnergy = 0;
      root._trailEnergy = 0;
      root._tapAge = -1;
      root._idleTime = 1;
      root._hoverX = -1;
      root._hoverY = -1;
    }
  }

  FrameAnimation {
    id: clock
    running: root._running
    onTriggered: root._step(frameTime)
  }

  Item {
    id: atlasSource
    width: 6 * root._atlasCellWidth
    height: 6 * root._atlasCellHeight

    Grid {
      columns: 6
      rows: 6
      Repeater {
        model: 36
        Text {
          required property int index
          width: root._atlasCellWidth
          height: root._atlasCellHeight
          text: root._glyphText.charAt(index)
          color: "white"
          font.family: "monospace"
          font.pixelSize: Math.max(1, Math.round(11 * root._glyphScale * root._atlasScale))
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }
      }
    }
  }

  ShaderEffectSource {
    id: atlasTex
    sourceItem: atlasSource
    hideSource: true
    live: false
    smooth: true
  }

  HoverHandler {
    id: hover
    enabled: root._motionAllowed
    blocking: false
    onPointChanged: {
      if (!hover.hovered || !hover.point)
        return;
      const px = hover.point.position.x;
      const py = hover.point.position.y;
      if (Math.abs(px - root._hoverX) < 0.001 && Math.abs(py - root._hoverY) < 0.001)
        return;
      root._hoverX = px;
      root._hoverY = py;
      root._noteMove(px, py);
    }
    onHoveredChanged: {
      if (hover.hovered && hover.point) {
        const px = hover.point.position.x;
        const py = hover.point.position.y;
        root._hoverX = px;
        root._hoverY = py;
        root._noteMove(px, py);
      } else {
        root._hoverX = -1;
        root._hoverY = -1;
      }
    }
  }

  TapHandler {
    id: tap
    enabled: root._motionAllowed
    acceptedButtons: Qt.LeftButton
    gesturePolicy: TapHandler.DragThreshold
    onTapped: function(eventPoint) {
      root._noteTap(eventPoint.position.x, eventPoint.position.y);
    }
  }

  ShaderEffect {
    id: effect
    anchors.fill: parent
    visible: width > 0 && height > 0
    blending: true

    property variant atlasTexture: atlasTex
    property color glowColor: root.glowColor
    property color shapeColor: root.shapeColor
    property vector2d itemSize: Qt.vector2d(width, height)
    property real cornerRadius: Style.radiusM
    property real uiScale: root._glyphScale
    property real time: root._time
    property vector2d pointer: Qt.vector2d(root._pointerX, root._pointerY)
    property real pointerEnergy: root._pointerEnergy
    property vector2d trail: Qt.vector2d(root._trailX, root._trailY)
    property real trailEnergy: root._trailEnergy
    property vector2d tapPoint: Qt.vector2d(root._tapX, root._tapY)
    property real tapAge: root._tapAge

    fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/glyph_background.frag.qsb")
  }
}
