import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Square capture-tool button used by RecordingCard's GIF/MP4/screenshot grid.
DashboardCard {
  id: toolkitButton

  styleKey: panelRoot.inheritedStyleKey(parent)

  property string labelText: ""
  property string iconName: ""
  property bool active: false
  property bool destructive: false
  property bool emphasized: false
  signal triggered

  readonly property bool focused: activeFocus && enabled
  readonly property color surfaceColor: {
    if (destructive)
      return Qt.alpha(HydraColor.mError, 0.14);
    if (active)
      return panelRoot.m3PrimaryContainer;
    if (emphasized)
      return HydraColor.mPrimary;
    return panelRoot.componentColor(toolkitButton.styleKey, "buttonBackground", Luminous.surface);
  }
  readonly property color inkColor: {
    if (destructive)
      return HydraColor.mError;
    if (active)
      return panelRoot.componentColor(toolkitButton.styleKey, "text", HydraColor.mOnPrimaryContainer);
    if (emphasized)
      return HydraColor.mOnPrimary;
    return panelRoot.componentText(toolkitButton.styleKey, true);
  }
  readonly property color iconColor: {
    if (destructive || emphasized || active)
      return toolkitButton.inkColor;
    return panelRoot.componentAccent(toolkitButton.styleKey);
  }

  Layout.fillWidth: true
  Layout.preferredHeight: Math.round(36 * panelRoot.panelUnit)
  color: "transparent"
  border.color: "transparent"
  border.width: 0
  radius: height / 2
  opacity: enabled || active ? 1 : 0.55
  transform: NMotionScale {
    surface: toolkitButton
    pressed: buttonMouse.pressed && toolkitButton.enabled
    targetScale: buttonMouse.pressed && toolkitButton.enabled ? 0.96 : (buttonMouse.containsMouse || toolkitButton.focused ? 1.02 : 1)
    duration: Style.animationFast
    instant: !toolkitButton.motionActive
  }
  activeFocusOnTab: enabled
  Accessible.role: Accessible.Button
  Accessible.name: labelText
  Accessible.onPressAction: if (toolkitButton.enabled)
                              toolkitButton.triggered()

  NStateLayer {
    anchors.fill: parent
    radius: toolkitButton.radius
    Accessible.ignored: true
    baseColor: toolkitButton.surfaceColor
    stateColor: toolkitButton.destructive || toolkitButton.emphasized || toolkitButton.active ? toolkitButton.inkColor : toolkitButton.iconColor
    hovering: toolkitButton.enabled && buttonMouse.containsMouse
    pressed: toolkitButton.enabled && buttonMouse.pressed
    focusVisible: toolkitButton.focused
    focusColor: toolkitButton.iconColor
  }

  RowLayout {
    id: contentRow
    anchors.fill: parent
    anchors.leftMargin: Style.marginXS
    anchors.rightMargin: Style.marginXS
    anchors.topMargin: Style.marginXXS
    anchors.bottomMargin: Style.marginXXS
    spacing: Style.marginS

    NIcon {
      Layout.alignment: Qt.AlignVCenter
      icon: toolkitButton.iconName
      pointSize: Style.fontSizeM
      color: toolkitButton.iconColor
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: toolkitButton.labelText
      color: toolkitButton.inkColor
      pointSize: Style.fontSizeXS
      font.weight: Style.fontWeightSemiBold
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      horizontalAlignment: Text.AlignLeft
      Accessible.ignored: true
    }
  }

  MouseArea {
    id: buttonMouse
    anchors.fill: parent
    hoverEnabled: true
    enabled: toolkitButton.enabled
    cursorShape: Qt.PointingHandCursor
    onClicked: toolkitButton.triggered()
  }

  Keys.onReturnPressed: event => {
    if (!event.isAutoRepeat && toolkitButton.enabled)
      toolkitButton.triggered();
  }
  Keys.onEnterPressed: event => {
    if (!event.isAutoRepeat && toolkitButton.enabled)
      toolkitButton.triggered();
  }
  Keys.onSpacePressed: event => {
    if (!event.isAutoRepeat && toolkitButton.enabled)
      toolkitButton.triggered();
  }
}
