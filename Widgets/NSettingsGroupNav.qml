pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Fixed, wrapping internal tabs with exclusive selection. `expandedGroups`
// remains accepted for existing consumers; `selectedKey` is authoritative
// when supplied.
Item {
  id: root
  property var groups: []
  property var expandedGroups: ({})
  property string selectedKey: ""
  property bool luminous: Luminous.inSettings(root)
  signal groupSelected(string key)

  readonly property string effectiveSelectedKey: {
    if (root.selectedKey !== "" && root.groups.some(group => group.key === root.selectedKey))
      return root.selectedKey;
    for (let i = 0; i < root.groups.length; ++i) {
      if (root.expandedGroups && root.expandedGroups[root.groups[i].key])
        return root.groups[i].key;
    }
    return root.groups.length > 0 ? root.groups[0].key : "";
  }
  readonly property int selectedIndex: {
    const index = root.groups.findIndex(group => group.key === root.effectiveSelectedKey);
    return index >= 0 ? index : 0;
  }
  readonly property Item selectedTab: tabs.count > root.selectedIndex && root.selectedIndex >= 0 ? tabs.itemAt(root.selectedIndex) : null
  readonly property bool motionAllowed: Style.motionEnabled && !Style.minimalMotion && !HydraColor.isTransitioning
  readonly property int motionDuration: Math.round(240 * Style.motionTimeScale)

  Layout.fillWidth: true
  implicitHeight: flow.height

  function focusGroup(index) {
    const tab = tabs.itemAt(index);
    if (tab)
      tab.forceActiveFocus(Qt.TabFocusReason);
  }

  // Single luminous underline, kept outside the Flow so wrapping never lays it out.
  Item {
    id: selectionLine
    visible: root.selectedTab !== null
    x: root.selectedTab ? root.selectedTab.x : 0
    y: root.selectedTab ? root.selectedTab.y : 0
    width: root.selectedTab ? root.selectedTab.width : 0
    height: root.selectedTab ? root.selectedTab.height : 0

    Behavior on x {
      enabled: root.luminous ? Luminous.motion : root.motionAllowed
      NumberAnimation {
        duration: root.luminous ? Luminous.travel : root.motionDuration
        easing.type: Easing.OutCubic
      }
    }
    Behavior on width {
      enabled: root.luminous ? Luminous.motion : root.motionAllowed
      NumberAnimation {
        duration: root.luminous ? Luminous.travel : root.motionDuration
        easing.type: Easing.OutCubic
      }
    }

    Rectangle {
      anchors.fill: parent
      visible: !root.luminous
      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 0.62; color: Qt.alpha(HydraColor.mPrimary, 0.05) }
        GradientStop { position: 1.0; color: Qt.alpha(HydraColor.mPrimary, 0.14) }
      }
    }
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      visible: !root.luminous
      height: Math.max(2, Math.round(2.5 * Style.uiScaleRatio))
      radius: height / 2
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Qt.alpha(HydraColor.mPrimary, 0.35) }
        GradientStop { position: 0.5; color: HydraColor.mPrimary }
        GradientStop { position: 1.0; color: HydraColor.mTertiary }
      }
    }
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      visible: root.luminous
      height: Math.round(18 * Style.uiScaleRatio)
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 0.5; color: Qt.alpha(Luminous.accent, 0.20) }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      visible: root.luminous
      height: Math.max(2, Math.round(2 * Style.uiScaleRatio))
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Luminous.accent }
        GradientStop { position: 1.0; color: Luminous.echo }
      }
    }
  }

  Rectangle {
    id: luminousRail
    visible: root.luminous
    width: flow.width
    height: Math.max(1, Math.round(1 * Style.uiScaleRatio))
    y: flow.height - height
    color: Luminous.outline
    opacity: 0.55
  }

  Flow {
    id: flow
    width: parent.width
    spacing: Style.marginS

    Repeater {
      id: tabs
      model: root.groups
      delegate: NStateLayer {
        id: tab
        required property var modelData
        required property int index
        readonly property bool selected: modelData.key === root.effectiveSelectedKey
        width: Math.min(flow.width, tabContent.implicitWidth + Style.margin2L)
        height: root.luminous ? Math.max(Luminous.height, tabContent.implicitHeight + Style.margin2S) : Math.max(Math.round(36 * Style.uiScaleRatio), tabContent.implicitHeight + Style.margin2S)
        radius: root.luminous ? Luminous.radius : Style.iRadiusXS
        baseColor: "transparent"
        stateColor: selected ? (root.luminous ? Luminous.accent : HydraColor.mPrimary) : HydraColor.mOnSurfaceVariant
        hovering: tabHover.containsMouse
        pressed: tabHover.pressed
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.PageTab
        Accessible.name: modelData.title
        Accessible.selected: selected
        Accessible.onPressAction: root.groupSelected(modelData.key)
        Keys.onReturnPressed: root.groupSelected(modelData.key)
        Keys.onEnterPressed: root.groupSelected(modelData.key)
        Keys.onSpacePressed: root.groupSelected(modelData.key)
        Keys.onLeftPressed: root.focusGroup(Math.max(0, index - 1))
        Keys.onRightPressed: root.focusGroup(Math.min(tabs.count - 1, index + 1))
        Keys.onUpPressed: root.focusGroup(Math.max(0, index - 1))
        Keys.onDownPressed: root.focusGroup(Math.min(tabs.count - 1, index + 1))
        Keys.onPressed: event => {
          if (event.key === Qt.Key_Home) {
            root.focusGroup(0);
            event.accepted = true;
          } else if (event.key === Qt.Key_End) {
            root.focusGroup(tabs.count - 1);
            event.accepted = true;
          }
        }

        RowLayout {
          id: tabContent
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.leftMargin: Style.marginL
          anchors.rightMargin: Style.marginL
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.marginS

          NSettingsIcon {
            icon: tab.modelData.icon ?? ""
            size: Math.round(20 * Style.uiScaleRatio)
            pointSize: Style.fontSizeM
            color: tab.selected ? (root.luminous ? Luminous.accent : HydraColor.mPrimary) : HydraColor.mOnSurfaceVariant
            Layout.alignment: Qt.AlignVCenter
          }

          NText {
            Layout.fillWidth: true
            text: tab.modelData.title
            pointSize: Style.fontSizeM
            font.weight: tab.selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
            color: tab.selected ? (root.luminous ? Luminous.accent : HydraColor.mPrimary) : HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            Accessible.ignored: true
          }
        }

        MouseArea {
          id: tabHover
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            tab.forceActiveFocus(Qt.MouseFocusReason);
            root.groupSelected(tab.modelData.key);
          }
        }
      }
    }
  }
}
