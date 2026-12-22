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
  signal triggered
  signal secondaryTriggered

  Layout.fillWidth: true
  Layout.preferredHeight: Math.round(64 * panelRoot.panelUnit)
  color: active ? panelRoot.m3PrimaryContainer : panelRoot.componentColor(styleKey, "buttonBackground", hoverHandler.hovered ? panelRoot.m3SurfaceContainerHighest : panelRoot.m3SurfaceContainerHigh)
  radius: Style.iRadiusL
  border.color: activeFocus ? panelRoot.componentAccent(styleKey) : "transparent"
  border.width: activeFocus ? Style.borderM : 0
  transform: NMotionScale {
    surface: actionTile
    pressed: actionTap.pressed
    targetScale: pressed ? 0.975 : (hoverHandler.hovered || actionTile.activeFocus ? 1.012 : 1)
    duration: Style.animationFast
    instant: panelRoot.dashboardPerformanceMode
  }
  activeFocusOnTab: true
  Accessible.role: Accessible.Button
  Accessible.name: labelText
  Accessible.description: detailText

  Behavior on color {
    ColorAnimation {
      duration: panelRoot.dashboardPerformanceMode ? 0 : Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  Behavior on border.color {
    ColorAnimation {
      duration: panelRoot.dashboardPerformanceMode ? 0 : Style.animationNormal
      easing.type: Easing.OutCubic
    }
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
    anchors.margins: Style.marginM
    spacing: Style.marginXS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        icon: iconName
        color: active ? HydraColor.mOnPrimaryContainer : panelRoot.componentText(actionTile.styleKey, false)
        pointSize: Style.fontSizeXL
        scale: active && !Style.minimalMotion ? 1.08 : 1

        Behavior on scale {
          ScaleAnimator {
            duration: panelRoot.dashboardPerformanceMode ? 0 : Style.animationFast
            easing.type: Style.feedbackCurve
            easing.overshoot: Style.feedbackOvershoot()
          }
        }
      }

      NText {
        Layout.fillWidth: true
        text: labelText
        color: active ? panelRoot.componentColor(actionTile.styleKey, "text", HydraColor.mOnPrimaryContainer) : panelRoot.componentText(actionTile.styleKey, true)
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        elide: Text.ElideRight
      }
    }

    RowLayout {
      Layout.fillWidth: true
      opacity: 1
      enabled: true
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: detailText
        pointSize: Style.fontSizeXS
        color: active ? panelRoot.componentColor(actionTile.styleKey, "subtext", Qt.alpha(HydraColor.mOnPrimaryContainer, 0.78)) : panelRoot.componentText(actionTile.styleKey, false)
        elide: Text.ElideRight
      }

      NIconButton {
        id: secBtn
        visible: secondaryIcon !== ""
        icon: secondaryIcon
        baseSize: Math.round(24 * panelRoot.panelUnit)
        tooltipText: secondaryTooltip
        colorBg: "transparent"
        colorBgHover: panelRoot.componentColor(actionTile.styleKey, "buttonBackground", HydraColor.mSurfaceContainerHighest)
        colorFg: active ? HydraColor.mOnPrimaryContainer : panelRoot.componentText(actionTile.styleKey, false)
        colorFgHover: panelRoot.componentColor(actionTile.styleKey, "buttonText", HydraColor.mOnSurface)
        colorBorder: "transparent"
        colorBorderHover: "transparent"
        onClicked: actionTile.secondaryTriggered()
      }
    }
  }

  TapHandler {
    id: actionTap
    onTapped: eventPoint => {
                if (secBtn.visible) {
                  const pt = secBtn.mapFromItem(actionTile, eventPoint.position);
                  if (pt.x >= 0 && pt.x <= secBtn.width && pt.y >= 0 && pt.y <= secBtn.height)
                  return;
                }
                parent.triggered();
              }
  }

  Keys.onReturnPressed: actionTile.triggered()
  Keys.onSpacePressed: actionTile.triggered()
}
