import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  property string label: ""
  property string placeholderText: ""
  property alias text: input.text

  Layout.fillWidth: true
  spacing: Style.marginS

  NText {
    id: fieldLabel
    visible: root.label !== ""
    text: root.label
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
  }

  Rectangle {
    id: field
    Layout.fillWidth: true
    implicitHeight: Luminous.height
    radius: Luminous.radius
    color: hover.hovered ? Luminous.hover : Luminous.surface
    border.color: input.activeFocus ? Luminous.accent : Luminous.outline
    border.width: input.activeFocus ? Style.borderM : Style.borderS

    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation { duration: Luminous.fast; easing.type: Easing.OutCubic }
    }

    Behavior on border.color {
      enabled: Luminous.motion
      ColorAnimation { duration: Luminous.fast; easing.type: Easing.OutCubic }
    }

    HoverHandler { id: hover }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.marginL
      anchors.rightMargin: Style.marginS
      spacing: Style.marginM

      NIcon { icon: "search"; color: HydraColor.mOnSurfaceVariant; pointSize: Style.fontSizeM }
      TextField {
        id: input
        Layout.fillWidth: true
        Layout.fillHeight: true
        background: null
        leftPadding: 0
        rightPadding: 0
        topPadding: 0
        bottomPadding: 0
        verticalAlignment: TextInput.AlignVCenter
        placeholderText: root.placeholderText
        placeholderTextColor: Qt.alpha(HydraColor.mOnSurface, 0.78)
        color: HydraColor.mOnSurface
        font.family: fieldLabel.font.family
        font.pointSize: fieldLabel.font.pointSize
        selectByMouse: true
        Accessible.name: root.label || root.placeholderText
      }
      NIconButton {
        visible: input.text !== ""
        icon: "x"
        baseSize: Style.baseWidgetSize * 0.8
        tooltipText: I18n.tr("panels.umbriel.search-clear")
        onClicked: { input.clear(); input.forceActiveFocus(); }
      }
    }
  }
}
