pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property bool hasFallback: field && field.fallback !== undefined
  readonly property bool checked: !!field && field.effectiveValue === true

  readonly property var choiceModel: [
    { key: "auto", name: I18n.tr("studioFields.ui.automatic") },
    { key: "true", name: I18n.tr("studioFields.ui.on") },
    { key: "false", name: I18n.tr("studioFields.ui.off") }
  ]

  NToggle {
    visible: root.hasFallback
    Layout.fillWidth: true
    label: root.field ? root.field.label : ""
    description: root.field ? root.field.description : ""
    checked: root.checked
    onToggled: checked => {
      if (root.field)
        root.field.edited(checked);
    }
  }

  NComboBox {
    visible: !root.hasFallback
    Layout.fillWidth: true
    label: root.field ? root.field.label : ""
    description: root.field ? root.field.description : ""
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    model: root.choiceModel
    currentKey: !root.field ? "auto" : (root.field.hasValue ? (root.checked ? "true" : "false") : "auto")
    onSelected: key => {
      if (!root.field)
        return;
      if (key === "auto")
        root.field.edited(undefined);
      else
        root.field.edited(key === "true");
    }
  }
}
