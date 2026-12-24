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

  readonly property string effectiveText: field && field.effectiveValue !== undefined && field.effectiveValue !== null
    ? String(field.effectiveValue) : "8"
  readonly property bool allowAutomatic: field && field.fallback === undefined && !field.hasValue

  readonly property var model: {
    const items = [];
    if (root.allowAutomatic)
      items.push({ key: "__auto__", name: I18n.tr("studioFields.ui.automatic") });
    items.push({
      key: "8",
      name: I18n.tr("panels.umbriel.output-studio.bit-depth-option", { "bits": "8" })
    });
    items.push({
      key: "10",
      name: I18n.tr("panels.umbriel.output-studio.bit-depth-option", { "bits": "10" })
    });
    if (root.effectiveText !== "8" && root.effectiveText !== "10" && root.effectiveText !== "")
      items.push({
        key: root.effectiveText,
        name: I18n.tr("studioFields.ui.currentCustomValue", { "value": root.effectiveText })
      });
    return items;
  }

  readonly property string currentKey: {
    if (root.allowAutomatic)
      return "__auto__";
    if (root.effectiveText === "8" || root.effectiveText === "10")
      return root.effectiveText;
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
        root.field.edited(parseInt(key, 10));
    }
  }
}
