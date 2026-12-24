import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Small pill button used by several cards to jump into a detail view
// ("Details" chevron on Performance/System Controls/Notifications/Calendar).
Item {
  id: submoduleButton

  required property var panelRoot

  property string styleKey: panelRoot.inheritedStyleKey(parent)
  property string labelText: panelRoot.tr("openDetails")
  property string iconName: "chevron-right"
  property string targetView: ""
  property var tooltipText: panelRoot.tr("details")

  readonly property bool focused: activeFocus && enabled
  readonly property bool motionActive: {
    const allowed = panelRoot && panelRoot.motionAllowed !== undefined
      ? panelRoot.motionAllowed
      : (Style.motionEnabled && !Style.minimalMotion && !HydraColor.isTransitioning);
    return !!allowed && panelRoot && !panelRoot.dashboardPerformanceMode;
  }
  readonly property color surfaceColor: panelRoot.componentColor(styleKey, "buttonBackground", Luminous.surface)
  readonly property color inkColor: panelRoot.componentColor(styleKey, "buttonText", HydraColor.mOnSurface)
  readonly property color accentColor: panelRoot.componentAccent(styleKey)

  function activate() {
    if (enabled)
      panelRoot.activeDetailView = targetView;
  }

  Layout.preferredWidth: Math.max(Math.round(78 * panelRoot.panelUnit), contentRow.implicitWidth + Style.margin2M)
  Layout.preferredHeight: Math.round(30 * panelRoot.panelUnit)
  implicitWidth: Layout.preferredWidth
  implicitHeight: Layout.preferredHeight
  width: implicitWidth
  height: implicitHeight
  opacity: enabled ? 1 : 0.55
  transform: NMotionScale {
    surface: submoduleButton
    pressed: buttonMouse.pressed && submoduleButton.enabled
    targetScale: buttonMouse.pressed && submoduleButton.enabled ? 0.96 : (buttonMouse.containsMouse || submoduleButton.focused ? 1.025 : 1)
    duration: Style.animationFast
    instant: !submoduleButton.motionActive
  }
  activeFocusOnTab: enabled
  Accessible.role: Accessible.Button
  Accessible.name: labelText
  Accessible.onPressAction: submoduleButton.activate()

  NStateLayer {
    anchors.fill: parent
    radius: height / 2
    Accessible.ignored: true
    baseColor: submoduleButton.surfaceColor
    stateColor: submoduleButton.accentColor
    hovering: submoduleButton.enabled && buttonMouse.containsMouse
    pressed: submoduleButton.enabled && buttonMouse.pressed
    focusVisible: submoduleButton.focused
    focusColor: submoduleButton.accentColor
  }

  RowLayout {
    id: contentRow
    anchors.centerIn: parent
    spacing: Style.marginXXS

    NText {
      text: submoduleButton.labelText
      pointSize: Style.fontSizeXS
      font.weight: Style.fontWeightSemiBold
      color: submoduleButton.inkColor
      elide: Text.ElideNone
      Accessible.ignored: true
    }

    NIcon {
      icon: submoduleButton.iconName
      pointSize: Style.fontSizeS
      color: submoduleButton.inkColor
    }
  }

  MouseArea {
    id: buttonMouse
    anchors.fill: parent
    hoverEnabled: true
    enabled: submoduleButton.enabled
    cursorShape: Qt.PointingHandCursor
    onClicked: submoduleButton.activate()
    onEntered: {
      if (submoduleButton.tooltipText !== undefined && submoduleButton.tooltipText !== null && submoduleButton.tooltipText !== "")
        TooltipService.show(submoduleButton, submoduleButton.tooltipText, "top");
    }
    onExited: TooltipService.hide(submoduleButton)
  }

  Keys.onReturnPressed: event => {
    if (!event.isAutoRepeat)
      submoduleButton.activate();
  }
  Keys.onEnterPressed: event => {
    if (!event.isAutoRepeat)
      submoduleButton.activate();
  }
  Keys.onSpacePressed: event => {
    if (!event.isAutoRepeat)
      submoduleButton.activate();
  }
}
