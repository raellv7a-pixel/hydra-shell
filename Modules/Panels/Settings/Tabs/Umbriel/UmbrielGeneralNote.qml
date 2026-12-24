pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Quiet inline guidance for General options; no enclosing card or decoration.
RowLayout {
  id: root

  property string text: ""
  property string icon: "info-circle"
  property bool warning: false

  Layout.fillWidth: true
  spacing: Style.marginS
  visible: root.text !== ""

  NIcon {
    icon: root.icon
    color: root.warning ? HydraColor.mError : HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeM
    Layout.alignment: Qt.AlignTop
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: root.text
    color: root.warning ? HydraColor.mError : HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: root.warning ? Accessible.AlertMessage : Accessible.StaticText
  }
}
