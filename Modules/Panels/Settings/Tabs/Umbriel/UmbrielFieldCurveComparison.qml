pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

GridLayout {
  id: root

  property string summary: ""
  property bool editable: true

  signal restoreRequested()

  Layout.fillWidth: true
  columns: root.width >= Math.round(360 * Style.uiScaleRatio) ? 2 : 1
  columnSpacing: Style.marginM
  rowSpacing: Style.marginXS

  readonly property bool stacked: root.columns < 2

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.alignment: Qt.AlignVCenter
    text: root.summary
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NButton {
    Layout.alignment: root.stacked ? Qt.AlignLeft : (Qt.AlignRight | Qt.AlignVCenter)
    text: I18n.tr("panels.umbriel.curveEditor.restoreSaved")
    icon: "restore"
    outlined: true
    fontSize: Style.fontSizeS
    iconSize: Style.fontSizeM
    enabled: root.editable
    onClicked: root.restoreRequested()
  }
}
