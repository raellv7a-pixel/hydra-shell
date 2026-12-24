import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

DashboardCard {
  id: actionTile

  styleKey: "quickActions"

  property string labelText: ""
  property string detailText: ""
  property string iconName: ""
  property string secondaryIcon: ""
  property string secondaryTooltip: ""
  property var hoverTooltip: null
  property string hoverTooltipDirection: "right"
  property bool active: false
  property bool checkable: false
  signal triggered
  signal secondaryTriggered

  readonly property bool focused: activeFocus && enabled
  readonly property color surfaceColor: active ? panelRoot.m3PrimaryContainer : panelRoot.componentColor(styleKey, "buttonBackground", Luminous.surface)
  readonly property color accentColor: panelRoot.componentAccent(styleKey)
  readonly property color inkColor: active ? panelRoot.componentColor(styleKey, "text", HydraColor.mOnPrimaryContainer) : panelRoot.componentText(styleKey, true)
  readonly property color mutedInkColor: active ? panelRoot.componentColor(styleKey, "subtext", Qt.alpha(HydraColor.mOnPrimaryContainer, 0.78)) : panelRoot.componentText(styleKey, false)

  Layout.fillWidth: true
  Layout.preferredHeight: Math.round(64 * panelRoot.panelUnit)
  color: "transparent"
  border.color: "transparent"
  border.width: 0
  radius: Style.iRadiusL
  opacity: enabled ? 1 : 0.55
  transform: NMotionScale {
    surface: actionTile
    pressed: actionTap.pressed && actionTile.enabled
    targetScale: actionTap.pressed && actionTile.enabled ? 0.975 : ((hoverHandler.hovered && actionTile.enabled) || actionTile.focused ? 1.012 : 1)
    duration: Style.animationFast
    instant: !actionTile.motionActive
  }
  activeFocusOnTab: enabled
  Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
  Accessible.name: labelText
  Accessible.description: detailText
  Accessible.checked: checkable && active
  Accessible.onPressAction: if (actionTile.enabled)
                              actionTile.triggered()

  NStateLayer {
    anchors.fill: parent
    radius: actionTile.radius
    Accessible.ignored: true
    baseColor: actionTile.surfaceColor
    stateColor: actionTile.active ? actionTile.inkColor : actionTile.accentColor
    hovering: actionTile.enabled && hoverHandler.hovered
    pressed: actionTile.enabled && actionTap.pressed
    focusVisible: actionTile.focused
    focusColor: actionTile.accentColor
  }

  Rectangle {
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(2, Math.round(3 * panelRoot.panelUnit))
    height: Math.round(parent.height * 0.5)
    radius: width / 2
    color: actionTile.accentColor
    visible: actionTile.active
    Accessible.ignored: true
  }

  HoverHandler {
    id: hoverHandler
    onHoveredChanged: {
      const tooltipContent = actionTile.hoverTooltip !== null && actionTile.hoverTooltip !== "" && actionTile.hoverTooltip.length !== 0 ? actionTile.hoverTooltip : [actionTile.labelText, actionTile.detailText].filter(text => text !== "").join("\n");
      if (hovered && tooltipContent !== "")
        TooltipService.show(actionTile, tooltipContent, actionTile.hoverTooltipDirection);
      else
        TooltipService.hide(actionTile);
    }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.leftMargin: Style.marginS
    anchors.rightMargin: Style.marginS
    anchors.topMargin: Style.marginXXS
    anchors.bottomMargin: Style.marginXXS
    spacing: Style.marginXXXS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        Layout.alignment: Qt.AlignVCenter
        icon: actionTile.iconName
        color: actionTile.active ? HydraColor.mOnPrimaryContainer : panelRoot.componentText(actionTile.styleKey, false)
        pointSize: Style.fontSizeXL
        scale: actionTile.active && !Style.minimalMotion ? 1.08 : 1

        Behavior on scale {
          enabled: actionTile.motionActive
          ScaleAnimator {
            duration: Style.animationFast
            easing.type: Style.feedbackCurve
            easing.overshoot: Style.feedbackOvershoot()
          }
        }
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: actionTile.labelText
        color: actionTile.inkColor
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        horizontalAlignment: Text.AlignLeft
        Accessible.ignored: true
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginXS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: actionTile.detailText
        pointSize: Style.fontSizeXS
        color: actionTile.mutedInkColor
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignLeft
        Accessible.ignored: true
      }

      NIconButton {
        id: secBtn
        visible: actionTile.secondaryIcon !== ""
        icon: actionTile.secondaryIcon
        baseSize: Math.round(22 * actionTile.panelRoot.panelUnit)
        tooltipText: actionTile.secondaryTooltip
        colorBg: "transparent"
        colorBgHover: actionTile.active ? Qt.alpha(HydraColor.mOnPrimaryContainer, 0.14) : Luminous.hover
        colorFg: actionTile.active ? HydraColor.mOnPrimaryContainer : actionTile.mutedInkColor
        colorFgHover: actionTile.active ? HydraColor.mOnPrimaryContainer : actionTile.inkColor
        colorBorder: "transparent"
        colorBorderHover: "transparent"
        onClicked: actionTile.secondaryTriggered()
      }
    }
  }

  TapHandler {
    id: actionTap
    enabled: actionTile.enabled
    onTapped: eventPoint => {
                if (secBtn.visible) {
                  const pt = secBtn.mapToItem(actionTile, eventPoint.position);
                  if (pt.x >= 0 && pt.x <= secBtn.width && pt.y >= 0 && pt.y <= secBtn.height)
                    return;
                }
                actionTile.triggered();
              }
  }

  Keys.onReturnPressed: event => {
    if (!event.isAutoRepeat && actionTile.enabled)
      actionTile.triggered();
  }
  Keys.onEnterPressed: event => {
    if (!event.isAutoRepeat && actionTile.enabled)
      actionTile.triggered();
  }
  Keys.onSpacePressed: event => {
    if (!event.isAutoRepeat && actionTile.enabled)
      actionTile.triggered();
  }
}
