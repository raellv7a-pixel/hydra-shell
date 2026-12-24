import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Item {
  id: tabs
  required property var entries
  required property int currentIndex
  required property bool motionActive
  signal activated(int index)

  Layout.fillWidth: true
  readonly property var selectedTab: tabRepeater.count > currentIndex && currentIndex >= 0 ? tabRepeater.itemAt(currentIndex) : null

  function focusTab(index) {
    const safe = Math.max(0, Math.min(tabs.entries.length - 1, index));
    const item = tabRepeater.itemAt(safe);
    if (item)
      item.forceActiveFocus(Qt.TabFocusReason);
  }

  Rectangle {
    id: tabUnderline
    readonly property var target: tabs.selectedTab
    x: target ? target.labelTextX : 0
    y: tabs.height - height - Math.max(1, Math.round(1 * Style.uiScaleRatio))
    width: target ? target.labelTextWidth : 0
    height: Math.max(2, Math.round(2 * Style.uiScaleRatio))
    radius: height / 2
    visible: target !== null
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop {
        position: 0.0
        color: Luminous.accent
      }
      GradientStop {
        position: 1.0
        color: HydraColor.blend(HydraColor.mTertiary, Luminous.accent, 0.62)
      }
    }
    Accessible.ignored: true

    Behavior on x {
      enabled: tabs.motionActive
      NumberAnimation {
        duration: Style.animationNormal
        easing.type: Easing.OutCubic
      }
    }
    Behavior on width {
      enabled: tabs.motionActive
      NumberAnimation {
        duration: Style.animationNormal
        easing.type: Easing.OutCubic
      }
    }
  }

  RowLayout {
    id: tabRow
    anchors.fill: parent
    spacing: Style.marginXS

    Repeater {
      id: tabRepeater
      model: tabs.entries

      NStateLayer {
        id: tab
        required property var modelData
        required property int index
        readonly property bool selected: index === tabs.currentIndex
        readonly property real labelTextWidth: Math.min(tabLabel.implicitWidth, tabLabel.width)
        readonly property real labelTextX: tab.x + tabContent.x + tabLabel.x + (tabLabel.width - labelTextWidth) / 2

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: height / 2
        baseColor: "transparent"
        stateColor: HydraColor.mOnSurfaceVariant
        hovering: tabMouse.containsMouse
        pressed: tabMouse.pressed
        focusPolicy: Qt.StrongFocus
        focusColor: HydraColor.mPrimary
        Accessible.role: Accessible.PageTab
        Accessible.name: tab.modelData.label
        Accessible.selected: selected
        Accessible.onPressAction: tabs.activated(tab.index)

        Keys.onReturnPressed: event => {
          if (!event.isAutoRepeat)
            tabs.activated(tab.index);
        }
        Keys.onEnterPressed: event => {
          if (!event.isAutoRepeat)
            tabs.activated(tab.index);
        }
        Keys.onSpacePressed: event => {
          if (!event.isAutoRepeat)
            tabs.activated(tab.index);
        }
        Keys.onLeftPressed: tabs.focusTab(tab.index - 1)
        Keys.onRightPressed: tabs.focusTab(tab.index + 1)
        Keys.onPressed: event => {
          if (event.key === Qt.Key_Home) {
            tabs.focusTab(0);
            event.accepted = true;
          } else if (event.key === Qt.Key_End) {
            tabs.focusTab(tabs.entries.length - 1);
            event.accepted = true;
          }
        }

        RowLayout {
          id: tabContent
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width - Style.margin2S)
          spacing: Style.marginXS

          NIcon {
            Layout.alignment: Qt.AlignVCenter
            icon: tab.modelData.icon
            pointSize: Style.fontSizeXS * 1.2
            color: tab.stateColor
          }

          NText {
            id: tabLabel
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            text: tab.modelData.label
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightSemiBold
            color: tab.stateColor
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideNone
            Accessible.ignored: true
          }
        }

        MouseArea {
          id: tabMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            tab.forceActiveFocus(Qt.MouseFocusReason);
            tabs.activated(tab.index);
          }
        }
      }
    }
  }
}
