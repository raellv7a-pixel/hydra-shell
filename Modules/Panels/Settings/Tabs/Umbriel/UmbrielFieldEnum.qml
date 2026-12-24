pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var values: Schema.toArray(field ? field.descriptor.values : null)
  readonly property string effectiveText: field && field.effectiveValue !== undefined && field.effectiveValue !== null
    ? String(field.effectiveValue) : ""
  readonly property bool allowAutomatic: field && field.fallback === undefined && !field.hasValue

  readonly property var model: {
    const items = [];
    if (root.allowAutomatic)
      items.push({ key: "__auto__", name: I18n.tr("studioFields.ui.automatic") });
    for (const value of root.values)
      items.push({ key: String(value), name: root.field ? root.field.choiceLabel(value) : String(value) });
    if (root.effectiveText !== "" && root.values.indexOf(root.effectiveText) === -1)
      items.push({ key: root.effectiveText, name: I18n.tr("studioFields.ui.currentCustomValue", { "value": root.effectiveText }) });
    return items;
  }

  readonly property string currentKey: {
    if (root.allowAutomatic) return "__auto__";
    if (root.effectiveText === "") return "";
    if (root.values.indexOf(root.effectiveText) !== -1) return root.effectiveText;
    return root.effectiveText;
  }

  NComboBox {
    Layout.fillWidth: true
    label: ""
    description: ""
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    placeholder: I18n.tr("studioFields.ui.automatic")
    model: root.model
    currentKey: root.currentKey
    onSelected: key => {
      if (!root.field)
        return;
      if (key === "__auto__")
        root.field.edited(undefined);
      else
        root.field.edited(key);
    }
  }
}
