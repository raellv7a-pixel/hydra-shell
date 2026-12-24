import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Rectangle {
  id: root

  property var screen
  property color selectedColor: "black"
  property bool luminous: Luminous.inSettings(root)

  signal colorSelected(color color)

  Layout.margins: Style.borderS
  implicitWidth: 150
  implicitHeight: root.luminous ? Luminous.height : Math.round(Style.baseWidgetSize * 1.1)

  radius: root.luminous ? Luminous.radius : Style.iRadiusM
  color: root.luminous ? (pickerMouse.containsMouse ? Luminous.hover : Luminous.surface) : HydraColor.mSurface
  border.color: root.luminous ? Luminous.outline : HydraColor.mOutline
  border.width: Style.borderS

  Behavior on color {
    enabled: root.luminous && Luminous.motion
    ColorAnimation {
      duration: Luminous.fast
      easing.type: Easing.OutCubic
    }
  }

  // Minimized Look
  MouseArea {
    id: pickerMouse
    anchors.fill: parent
    hoverEnabled: root.luminous
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      var dialog = Qt.createComponent("NColorPickerDialog.qml").createObject(root, {
                                                                               "selectedColor": selectedColor,
                                                                               "parent": Overlay.overlay,
                                                                               "screen": root.screen
                                                                             });
      // Connect the dialog's signal to the picker's signal
      dialog.colorSelected.connect(function (color) {
        root.selectedColor = color;
        root.colorSelected(color);
      });

      dialog.open();
    }

    RowLayout {
      anchors.fill: parent
      anchors {
        leftMargin: Style.marginL
        rightMargin: Style.marginL
      }
      spacing: Style.marginS

      // Color preview circle
      Rectangle {
        Layout.preferredWidth: root.height * 0.6
        Layout.preferredHeight: root.height * 0.6
        radius: Math.min(Style.iRadiusL, Layout.preferredWidth / 2)
        color: root.selectedColor
        border.color: root.luminous ? Luminous.outline : HydraColor.mOutline
        border.width: Style.borderS
      }

      NText {
        text: root.selectedColor.toString().toUpperCase()
        family: Settings.data.ui.fontFixed
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
      }

      NIcon {
        icon: "color-picker"
        color: root.luminous ? Luminous.accent : HydraColor.mOnSurfaceVariant
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
      }
    }
  }
}
