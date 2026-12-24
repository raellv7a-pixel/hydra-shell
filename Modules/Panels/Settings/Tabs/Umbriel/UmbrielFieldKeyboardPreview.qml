import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldKeyboard.js" as Keyboard

Rectangle {
  id: root

  property string layout: ""
  property string variant: ""

  Layout.fillWidth: true
  implicitHeight: keyboardColumn.implicitHeight + Style.margin2L
  radius: Luminous.radius
  color: Luminous.surface
  Accessible.ignored: true

  readonly property var rows: Keyboard.rowsFor(root.layout, root.variant)
  readonly property real keyGap: Math.max(2, Math.round(3 * Style.uiScaleRatio))
  readonly property color keyColor: HydraColor.blend(Luminous.surface, HydraColor.mOnSurface, 0.085)

  ColumnLayout {
    id: keyboardColumn
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: root.keyGap

    Repeater {
      model: root.rows
      delegate: RowLayout {
        id: keyRow
        required property var modelData
        Layout.fillWidth: true
        spacing: root.keyGap

        Repeater {
          model: keyRow.modelData
          delegate: Rectangle {
            id: keyCap
            required property var modelData
            Layout.fillWidth: true
            Layout.preferredWidth: {
              const label = String(keyCap.modelData);
              if (label === "␣") return 5;
              if (label === "⇥" || label === "⇪" || label === "⇧" || label === "⌫" || label === "↵") return 1.35;
              return 1;
            }
            Layout.preferredHeight: Math.round(Style.baseWidgetSize * 0.7 * Style.uiScaleRatio)
            radius: Style.iRadiusXS
            color: root.keyColor

            NText {
              anchors.centerIn: parent
              width: Math.min(parent.width - 2, implicitWidth)
              horizontalAlignment: Text.AlignHCenter
              text: String(keyCap.modelData)
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeXS
              font.weight: Style.fontWeightMedium
              elide: Text.ElideRight
            }
          }
        }
      }
    }
  }
}
