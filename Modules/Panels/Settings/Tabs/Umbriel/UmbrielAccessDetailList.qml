pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var items: []
  property bool compact: false

  Layout.fillWidth: true
  spacing: root.compact ? Style.marginXS : Style.marginS

  function toneColor(tone) {
    if (tone === "error")
      return HydraColor.mError;
    if (tone === "warning")
      return HydraColor.mTertiary;
    if (tone === "success")
      return HydraColor.mPrimary;
    return HydraColor.mOnSurface;
  }

  Repeater {
    model: root.items || []

    delegate: RowLayout {
      id: detailRow
      required property var modelData

      Layout.fillWidth: true
      spacing: Style.marginM

      readonly property string valueText: modelData && modelData.value !== undefined && modelData.value !== null && String(modelData.value) !== "" ? String(modelData.value) : "—"

      NText {
        Layout.preferredWidth: Math.round(150 * Style.uiScaleRatio)
        Layout.maximumWidth: Math.round(190 * Style.uiScaleRatio)
        Layout.alignment: Qt.AlignTop
        text: detailRow.modelData ? String(detailRow.modelData.label || "") : ""
        color: HydraColor.mOnSurfaceVariant
        pointSize: root.compact ? Style.fontSizeS : Style.fontSizeM
        font.weight: Style.fontWeightMedium
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignTop
        text: detailRow.valueText
        color: root.toneColor(detailRow.modelData ? detailRow.modelData.tone : "")
        pointSize: root.compact ? Style.fontSizeS : Style.fontSizeM
        font.weight: detailRow.modelData && detailRow.modelData.tone ? Style.fontWeightSemiBold : Style.fontWeightRegular
        wrapMode: Text.WrapAnywhere
        elide: Text.ElideNone
      }
    }
  }
}
