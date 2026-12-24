pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Icon-led, keyboard accessible target row used by target choices, windows,
// installed apps and session recents. Selecting is always an explicit click
// or Return/Space activation.
Item {
  id: root

  property string label: ""
  property string description: ""
  property string appId: ""
  property string iconName: ""
  property string fallbackIcon: "apps"
  property string badge: ""
  property string tooltip: ""
  property bool highlighted: false

  signal activated()

  Layout.fillWidth: true
  implicitHeight: Math.max(Math.round(44 * Style.uiScaleRatio),
                           optionRow.implicitHeight + Style.marginS * 2 + Style.borderS * 2)
  activeFocusOnTab: true
  Accessible.role: Accessible.Button
  Accessible.name: root.label + (root.description !== "" ? " · " + root.description : "") + (root.badge !== "" ? " · " + root.badge : "")
  Accessible.description: root.tooltip
  Accessible.onPressAction: root.activate()
  Keys.onReturnPressed: event => {
    event.accepted = true;
    root.activate();
  }
  Keys.onEnterPressed: event => {
    event.accepted = true;
    root.activate();
  }
  Keys.onSpacePressed: event => {
    event.accepted = true;
    root.activate();
  }

  function activate() {
    root.activated();
  }

  Rectangle {
    anchors.fill: parent
    radius: Luminous.radius
    color: root.activeFocus || root.highlighted || pointer.containsMouse ? Luminous.hover : Luminous.surface
    border.width: root.activeFocus ? Style.borderM : 0
    border.color: Luminous.accent

    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
  }

  RowLayout {
    id: optionRow
    anchors.fill: parent
    anchors.leftMargin: Style.marginM
    anchors.rightMargin: Style.marginM
    anchors.topMargin: Style.marginS
    anchors.bottomMargin: Style.marginS
    spacing: Style.marginM

    Rectangle {
      Layout.preferredWidth: Math.round(34 * Style.uiScaleRatio)
      Layout.preferredHeight: Layout.preferredWidth
      Layout.alignment: Qt.AlignVCenter
      radius: Luminous.radius
      color: HydraColor.mSurfaceContainerHigh
      Accessible.ignored: true

      UmbrielRuleIcon {
        anchors.centerIn: parent
        appId: root.appId
        iconName: root.iconName
        fallbackIcon: root.fallbackIcon
        iconSize: 18
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: root.label
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightMedium
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.description !== ""
        text: root.description
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NText {
      visible: root.badge !== ""
      text: root.badge
      pointSize: Style.fontSizeXS
      font.weight: Style.fontWeightSemiBold
      color: HydraColor.mTertiary
      wrapMode: Text.NoWrap
    }

    NIcon {
      icon: "chevron-right"
      pointSize: Style.fontSizeM
      color: HydraColor.mOnSurfaceVariant
      Accessible.ignored: true
    }
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      root.forceActiveFocus(Qt.MouseFocusReason);
      root.activate();
    }
  }
}
