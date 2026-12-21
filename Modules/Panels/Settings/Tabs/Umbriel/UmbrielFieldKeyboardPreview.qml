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
  radius: Style.radiusM
  color: HydraColor.mSurfaceContainerHigh
  Accessible.ignored: true

  readonly property var rows: Keyboard.rowsFor(root.layout, root.variant)

  ColumnLayout {
    id: keyboardColumn
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Math.max(2, Math.round(3 * Style.uiScaleRatio))

    Repeater {
      model: root.rows
      delegate: RowLayout {
        id: keyRow
        required property var modelData
        Layout.fillWidth: true
        spacing: Math.max(2, Math.round(3 * Style.uiScaleRatio))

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
            color: HydraColor.mSurfaceContainerHighest
            border.color: HydraColor.mOutline
            border.width: Math.max(1, Math.round(Style.borderS))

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
