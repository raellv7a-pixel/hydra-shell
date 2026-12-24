pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Widgets

Item {
  id: root

  property string legend: ""
  property bool selected: false
  property bool occupied: false
  property bool conflict: false
  property bool pressedKey: false
  property string detail: ""
  property bool interactive: true
  readonly property bool hovered: mouseArea.containsMouse
  signal tapped()

  readonly property real _scale: Math.max(0.05, Style.uiScaleRatio)
  readonly property int _radius: Math.round(8 * _scale)
  readonly property int _relief: Math.max(2, Math.round(3 * _scale))
  readonly property bool _pressed: mouseArea.pressed || root.pressedKey || root._keyHeld
  property bool _keyHeld: false

  readonly property color _faceColor: {
    let c = HydraColor.mSurfaceContainerHigh;
    if (root.conflict)
      c = HydraColor.blend(c, HydraColor.mError, 0.15);
    else if (root.selected || root._pressed || root.pressedKey)
      c = HydraColor.blend(c, HydraColor.mPrimary, root._pressed ? 0.27 : 0.20);
    else if (root.hovered)
      c = HydraColor.blend(c, HydraColor.mPrimary, 0.10);
    else if (root.occupied)
      c = HydraColor.blend(c, HydraColor.mTertiary, 0.08);
    if (root._pressed)
      c = HydraColor.blend(c, HydraColor.mOnSurface, 0.10);
    return c;
  }

  readonly property color _borderColor: {
    if (root.conflict)
      return HydraColor.mError;
    if (root.selected || root._pressed || root.pressedKey || root.activeFocus)
      return Luminous.accent;
    if (root.hovered)
      return HydraColor.blend(Luminous.outline, Luminous.accent, 0.55);
    if (root.occupied)
      return HydraColor.blend(Luminous.outline, HydraColor.mTertiary, 0.45);
    return Luminous.outline;
  }

  implicitWidth: Math.max(Math.round(36 * _scale), Math.round(34 * _scale) + Math.max(0, root.legend.length - 1) * Math.round(7 * _scale))
  implicitHeight: Math.round(38 * _scale)

  activeFocusOnTab: root.interactive
  focus: false
  scale: root._pressed ? 0.96 : (root.hovered && root.interactive ? 1.015 : 1.0)
  transformOrigin: Item.Center

  Behavior on scale {
    enabled: Luminous.motion
    NumberAnimation {
      duration: Luminous.fast
      easing.type: Easing.OutCubic
    }
  }

  transform: Translate {
    y: root._pressed ? Math.round(1.5 * root._scale)
                     : (root.hovered && root.interactive ? -Math.round(root._scale) : 0)

    Behavior on y {
      enabled: Luminous.motion
      NumberAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
  }

  Accessible.ignored: !root.interactive
  Accessible.role: Accessible.Button
  Accessible.name: root.legend !== "" ? root.legend : StudioText.t("Key", "Tecla")
  Accessible.description: {
    const parts = [];
    if (root.selected)
      parts.push(StudioText.t("selected", "selecionada"));
    if (root.occupied)
      parts.push(StudioText.t("occupied", "ocupada"));
    if (root.conflict)
      parts.push(StudioText.t("conflict", "conflito"));
    if (root.detail !== "")
      parts.push(root.detail);
    return parts.join(", ");
  }
  Accessible.onPressAction: root._activate()

  function _activate() {
    if (!root.interactive)
      return;
    root.tapped();
  }

  Keys.onSpacePressed: event => {
    if (event.isAutoRepeat)
      return;
    root._keyHeld = true;
    root._activate();
    event.accepted = true;
  }
  Keys.onReturnPressed: event => {
    if (!event.isAutoRepeat)
      root._activate();
    event.accepted = true;
  }
  Keys.onEnterPressed: event => {
    if (!event.isAutoRepeat)
      root._activate();
    event.accepted = true;
  }
  Keys.onReleased: event => {
    if (root._keyHeld) {
      root._keyHeld = false;
      event.accepted = true;
    }
  }
  onActiveFocusChanged: {
    if (!root.activeFocus)
      root._keyHeld = false;
  }

  Rectangle {
    id: well
    anchors.fill: parent
    anchors.topMargin: root._relief
    radius: root._radius
    color: HydraColor.blend(HydraColor.mSurfaceContainer, HydraColor.mOnSurface, 0.22)
    border.width: Style.borderS
    border.color: HydraColor.blend(HydraColor.mSurfaceContainer, HydraColor.mOnSurface, 0.15)
    opacity: root._pressed ? 0.84 : 1.0
  }

  Rectangle {
    id: face
    anchors.fill: parent
    anchors.bottomMargin: root._relief
    radius: root._radius
    color: root._faceColor
    border.width: root.conflict ? Math.max(Style.borderM, 2)
                : (root.selected || root._pressed || root.pressedKey || root.activeFocus
                   ? Math.max(Style.borderM, 1) : Style.borderS)
    border.color: root._borderColor

    gradient: Gradient {
      GradientStop { position: 0.0; color: HydraColor.blend(root._faceColor, HydraColor.mSurface, 0.18) }
      GradientStop { position: 0.52; color: root._faceColor }
      GradientStop { position: 1.0; color: HydraColor.blend(root._faceColor, HydraColor.mOnSurface, 0.10) }
    }

    Rectangle {
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.topMargin: Math.max(1, Math.round(2 * root._scale))
      anchors.leftMargin: Math.round(5 * root._scale)
      anchors.rightMargin: Math.round(5 * root._scale)
      height: Math.max(1, Math.round(root._scale))
      radius: height / 2
      color: HydraColor.mOnSurface
      opacity: 0.15
      Accessible.ignored: true
    }

    NText {
      anchors.fill: parent
      anchors.leftMargin: Math.round(4 * root._scale)
      anchors.rightMargin: Math.round(4 * root._scale)
      text: root.legend
      color: HydraColor.mOnSurface
      pointSize: (root.legend.length > 3 || root.height < Math.round(30 * root._scale))
                 ? Style.fontSizeXS
                 : (root.legend.length > 1 ? Style.fontSizeS : Style.fontSizeM)
      font.weight: Style.fontWeightSemiBold
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      maximumLineCount: 1
      Accessible.ignored: true
    }

    Rectangle {
      visible: root.selected || root._pressed || root.pressedKey
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: Math.round(8 * root._scale)
      anchors.rightMargin: Math.round(8 * root._scale)
      anchors.bottomMargin: Math.max(2, Math.round(3 * root._scale))
      height: Math.max(2, Math.round(2 * root._scale))
      radius: height / 2
      color: Luminous.accent
      Accessible.ignored: true
    }

    Rectangle {
      visible: root.occupied && !root.conflict
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.rightMargin: Math.round(5 * root._scale)
      anchors.bottomMargin: Math.round(5 * root._scale)
      width: Math.max(4, Math.round(5 * root._scale))
      height: width
      radius: width / 2
      color: HydraColor.mTertiary
      Accessible.ignored: true
    }

    Rectangle {
      visible: root.conflict
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Math.round(3 * root._scale)
      anchors.rightMargin: Math.round(3 * root._scale)
      width: Math.max(11, Math.round(13 * root._scale))
      height: width
      radius: width / 2
      color: HydraColor.mError
      Accessible.ignored: true

      NText {
        anchors.centerIn: parent
        text: "!"
        color: HydraColor.mOnError
        pointSize: Style.fontSizeXS
        font.weight: Style.fontWeightSemiBold
        Accessible.ignored: true
      }
    }
  }

  Rectangle {
    visible: root.activeFocus
    anchors.fill: parent
    anchors.margins: -Math.round(2 * root._scale)
    radius: root._radius + Math.round(2 * root._scale)
    color: "transparent"
    border.width: Math.max(2, Style.borderM)
    border.color: Luminous.accent
    opacity: 0.9
    z: 4
    Accessible.ignored: true
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    enabled: root.interactive
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: {
      root.forceActiveFocus(Qt.MouseFocusReason);
      root._activate();
    }
  }
}
