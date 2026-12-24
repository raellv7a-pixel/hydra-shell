import QtQuick
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Small paged-content indicator (dots row) used by the disk pager, dashboard
// carousels and the compact calendar/screen-usage/timer swipe pages.
Row {
  id: pageDots

  required property var panelRoot

  property int count: 0
  property int currentIndex: 0
  property var labels: []
  signal selected(int index)

  readonly property bool motionActive: {
    const allowed = panelRoot && panelRoot.motionAllowed !== undefined
      ? panelRoot.motionAllowed
      : (Style.motionEnabled && !Style.minimalMotion && !HydraColor.isTransitioning);
    return !!allowed && panelRoot && !panelRoot.dashboardPerformanceMode;
  }

  function selectDot(index) {
    if (index >= 0 && index < count && index !== currentIndex)
      selected(index);
  }

  function focusDot(index) {
    if (count <= 0)
      return;
    const safe = ((index % count) + count) % count;
    const item = dotRepeater.itemAt(safe);
    if (item)
      item.forceActiveFocus(Qt.TabFocusReason);
  }

  spacing: Math.round(5 * panelRoot.panelUnit)
  visible: count > 1

  Repeater {
    id: dotRepeater
    model: pageDots.count

    NStateLayer {
      id: dot

      required property int index
      readonly property bool selected: dot.index === pageDots.currentIndex
      readonly property string labelText: {
        if (pageDots.labels && dot.index < pageDots.labels.length) {
          const value = pageDots.labels[dot.index];
          if (value !== undefined && value !== null && String(value) !== "")
            return String(value);
        }
        return I18n.tr("panels.dashboard.pageIndicator", {
                         "index": String(dot.index + 1)
                       });
      }

      width: Math.round((selected ? 16 : 6) * pageDots.panelRoot.panelUnit)
      height: Math.round(6 * pageDots.panelRoot.panelUnit)
      radius: height / 2
      baseColor: selected ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOnSurfaceVariant, 0.36)
      stateColor: selected ? HydraColor.mOnPrimary : HydraColor.mPrimary
      focusColor: HydraColor.mPrimary
      hovering: dotHover.hovered
      pressed: dotPress.pressed
      focusPolicy: Qt.StrongFocus
      activeFocusOnTab: pageDots.visible
      Accessible.role: Accessible.RadioButton
      Accessible.name: labelText
      Accessible.checked: selected
      Accessible.onPressAction: pageDots.selectDot(dot.index)

      Behavior on width {
        enabled: pageDots.motionActive
        NumberAnimation {
          duration: Style.animationFast
          easing.type: Easing.OutCubic
        }
      }

      onActiveFocusChanged: {
        if (activeFocus)
          TooltipService.show(dot, dot.labelText, "top");
        else
          TooltipService.hide(dot);
      }

      Keys.onReturnPressed: event => {
        if (!event.isAutoRepeat)
          pageDots.selectDot(dot.index);
      }
      Keys.onEnterPressed: event => {
        if (!event.isAutoRepeat)
          pageDots.selectDot(dot.index);
      }
      Keys.onSpacePressed: event => {
        if (!event.isAutoRepeat)
          pageDots.selectDot(dot.index);
      }
      Keys.onLeftPressed: pageDots.focusDot(dot.index - 1)
      Keys.onRightPressed: pageDots.focusDot(dot.index + 1)
      Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) {
          pageDots.focusDot(0);
          event.accepted = true;
        } else if (event.key === Qt.Key_End) {
          pageDots.focusDot(pageDots.count - 1);
          event.accepted = true;
        }
      }

      HoverHandler {
        id: dotHover
      }

      MouseArea {
        id: dotPress
        anchors.fill: parent
        anchors.leftMargin: -Math.round(2 * pageDots.panelRoot.panelUnit)
        anchors.rightMargin: -Math.round(2 * pageDots.panelRoot.panelUnit)
        anchors.topMargin: -Math.round(4 * pageDots.panelRoot.panelUnit)
        anchors.bottomMargin: -Math.round(4 * pageDots.panelRoot.panelUnit)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          dot.forceActiveFocus(Qt.MouseFocusReason);
          pageDots.selectDot(dot.index);
        }
        onEntered: TooltipService.show(dot, dot.labelText, "top")
        onExited: TooltipService.hide(dot)
      }
    }
  }
}
