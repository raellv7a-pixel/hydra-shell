pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Fixed, wrapping internal tabs with exclusive selection. `expandedGroups`
// remains accepted for existing consumers; `selectedKey` is authoritative
// when supplied.
Flow {
  id: root
  property var groups: []
  property var expandedGroups: ({})
  property string selectedKey: ""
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

  Layout.fillWidth: true
  spacing: Style.marginS

  function focusGroup(index) {
    const tab = tabs.itemAt(index);
    if (tab)
      tab.forceActiveFocus(Qt.TabFocusReason);
  }

  Repeater {
    id: tabs
    model: root.groups
    delegate: NStateLayer {
      id: tab
      required property var modelData
      required property int index
      readonly property bool selected: modelData.key === root.effectiveSelectedKey
      width: Math.min(root.width, tabContent.implicitWidth + Style.margin2L)
      height: Math.max(Math.round(34 * Style.uiScaleRatio), tabContent.implicitHeight + Style.margin2S)
      radius: Style.iRadiusS
      baseColor: selected ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerLow
      stateColor: selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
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
          color: tab.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
          Layout.alignment: Qt.AlignVCenter
        }

        NText {
          Layout.fillWidth: true
          text: tab.modelData.title
          pointSize: Style.fontSizeM
          font.weight: tab.selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
          color: tab.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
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
