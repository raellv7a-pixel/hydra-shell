pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property var field
  property var items: []
  property string lastValueKey: ""
  property string errorText: ""
  property int editingIndex: -1

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property string type: field ? field.descriptor.type : ""
  readonly property bool enumChoices: type === "enum_or_array" ||
    (type === "string_array" && field && Schema.isList(field.descriptor.values))
  readonly property var allowedValues: Schema.toArray(field ? field.descriptor.values : null)
  readonly property bool numericItems: type === "int_array" || type === "float_array"
  readonly property bool autoTypedItems: type === "int_or_string_array"
  readonly property bool stringItems: type === "string_array" || type === "string_or_string_array" ||
    type === "int_or_string_array"

  readonly property string valueKey: {
    if (!field) return "";
    if (root.enumChoices)
      return JSON.stringify(Schema.normalizeArrayValue(field.effectiveValue).map(String));
    return JSON.stringify(Schema.normalizeArrayValue(field.effectiveValue));
  }

  Component.onCompleted: {
    root.lastValueKey = root.valueKey;
    root.syncFromField(true);
  }
  onValueKeyChanged: root.syncFromField(false)

  function normalizedValue() {
    if (!root.field) return [];
    if (root.enumChoices)
      return Schema.normalizeArrayValue(root.field.effectiveValue).map(String);
    if (root.type === "string_or_string_array")
      return Schema.normalizeRegexValue(root.field.effectiveValue);
    return Schema.normalizeArrayValue(root.field.effectiveValue);
  }

  function syncFromField(force) {
    const next = root.normalizedValue();
    const key = JSON.stringify(next);
    if (!force && key === root.lastValueKey) return;
    root.lastValueKey = key;
    if (key !== JSON.stringify(root.items)) {
      root.items = next;
      root.editingIndex = -1;
    }
  }

  function emitItems(next) {
    if (!root.field) return;
    root.items = next;
    root.lastValueKey = JSON.stringify(next.map(item => String(item)));
    root.field.edited(next);
  }

  function selected(value) {
    const list = root.items.map(item => String(item));
    return list.indexOf(String(value)) !== -1;
  }

  function toggleChoice(value, checked) {
    const text = String(value);
    let next = root.items.map(item => String(item));
    if (checked) {
      if (root.type === "enum_or_array" && text === "all") {
        next = [text];
      } else {
        if (root.type === "enum_or_array")
          next = next.filter(item => item !== "all");
        if (next.indexOf(text) === -1) next.push(text);
      }
    } else {
      next = next.filter(item => item !== text);
    }
    root.emitItems(next);
  }

  function parseNumeric(raw) {
    const text = String(raw ?? "").trim();
    if (text === "") return { ok: false, reason: "empty" };
    if (root.type === "int_array") {
      if (!/^-?\d+$/.test(text)) return { ok: false, reason: "number" };
      const value = parseInt(text, 10);
      return root.validateRange(value);
    }
    const value = Number(text);
    if (!Number.isFinite(value)) return { ok: false, reason: "number" };
    return root.validateRange(value);
  }

  function validateRange(value) {
    const desc = root.field ? root.field.descriptor : ({});
    if (desc.min !== undefined && value < desc.min) return { ok: false, reason: "range" };
    if (desc.max !== undefined && value > desc.max) return { ok: false, reason: "range" };
    return { ok: true, value: value };
  }

  function parseLoose(raw) {
    const text = String(raw ?? "").trim();
    if (text === "") return { ok: false, reason: "empty" };
    if (/^-?\d+$/.test(text)) return { ok: true, value: parseInt(text, 10) };
    return { ok: true, value: text };
  }

  function errorMessage(reason) {
    const desc = root.field ? root.field.descriptor : ({});
    if (reason === "range") {
      if (desc.min !== undefined && desc.max !== undefined)
        return I18n.tr("studioFields.ui.arrayRangeError", { "min": String(desc.min), "max": String(desc.max) });
      if (desc.min !== undefined)
        return I18n.tr("studioFields.ui.arrayMinError", { "min": String(desc.min) });
      return I18n.tr("studioFields.ui.arrayMaxError", { "max": String(desc.max) });
    }
    if (reason === "number") return I18n.tr("studioFields.ui.arrayNumberError");
    return I18n.tr("studioFields.ui.arrayValueError");
  }

  function parsedItem(raw) {
    if (root.type === "int_array" || root.type === "float_array")
      return root.parseNumeric(raw);
    if (root.type === "int_or_string_array")
      return root.parseLoose(raw);
    return { ok: String(raw ?? "").trim() !== "", value: String(raw ?? "") };
  }

  function updateItem(index, raw) {
    const parsed = root.parsedItem(raw);
    if (!parsed.ok) {
      root.errorText = root.errorMessage(parsed.reason);
      return false;
    }
    root.errorText = "";
    const next = root.items.slice();
    next[index] = parsed.value;
    root.editingIndex = -1;
    root.emitItems(next);
    return true;
  }

  function removeItem(index) {
    const next = root.items.slice();
    next.splice(index, 1);
    root.editingIndex = -1;
    root.errorText = "";
    root.emitItems(next);
  }

  function appendItem(raw) {
    const parsed = root.parsedItem(raw);
    if (!parsed.ok) {
      root.errorText = root.errorMessage(parsed.reason);
      return false;
    }
    root.errorText = "";
    const next = root.items.slice();
    next.push(parsed.value);
    root.emitItems(next);
    if (newItemInput) {
      newItemInput.text = "";
      newItemInput.inputItem.forceActiveFocus();
    }
    return true;
  }

  ColumnLayout {
    visible: root.enumChoices
    Layout.fillWidth: true
    spacing: Style.marginS

    Repeater {
      model: root.allowedValues
      delegate: NCheckbox {
        required property var modelData
        Layout.fillWidth: true
        label: root.field ? root.field.choiceLabel(modelData) : String(modelData)
        checked: root.selected(modelData)
        onToggled: checked => root.toggleChoice(modelData, checked)
      }
    }
  }

  ColumnLayout {
    visible: !root.enumChoices
    Layout.fillWidth: true
    spacing: Style.marginS

    Repeater {
      model: root.items
      delegate: RowLayout {
        id: itemRow
        required property var modelData
        required property int index
        Layout.fillWidth: true
        spacing: Style.marginS

        NTextInput {
          id: itemInput
          Layout.fillWidth: true
          label: ""
          description: ""
          showClearButton: false
          inputMethodHints: Qt.ImhNone
          Component.onCompleted: text = String(itemRow.modelData)
          onEditingFinished: {
            if (!root.updateItem(itemRow.index, text))
              text = String(itemRow.modelData);
          }
        }

        NIconButton {
          Layout.alignment: Qt.AlignVCenter
          icon: "trash"
          tooltipText: I18n.tr("studioFields.ui.removeItem")
          onClicked: root.removeItem(itemRow.index)
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NTextInput {
        id: newItemInput
        Layout.fillWidth: true
        label: ""
        description: ""
        showClearButton: false
        inputMethodHints: Qt.ImhNone
        placeholderText: I18n.tr("studioFields.ui.newItemPlaceholder")
      }

      NButton {
        text: I18n.tr("studioFields.ui.addItem")
        icon: "plus"
        outlined: true
        enabled: newItemInput.text.trim() !== ""
        onClicked: root.appendItem(newItemInput.text)
      }
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.errorText !== ""
    text: root.errorText
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
