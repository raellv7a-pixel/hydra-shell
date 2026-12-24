pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property var descriptor: ({})
  property string relativeKey: ""
  property var explicitValue
  property bool hasValue: false
  property var fallback
  property bool owned: false
  property bool editable: true

  signal edited(var value)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property bool hideHeader: descriptor.type === "bool"
  readonly property var tokens: Schema.pathTokens(descriptor.path)
  readonly property string leafText: {
    const path = String(descriptor.path || "");
    const leaf = path.split(".").pop() || "";
    return Schema.humanize(leaf.replace(/\[\]$/g, ""));
  }
  readonly property string label: {
    for (const token of tokens) {
      const key = "studioFields.labels." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return leafText;
  }
  readonly property string description: {
    for (const token of tokens) {
      const key = "studioFields.descriptions." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return I18n.tr("studioFields.ui.fieldFallbackDescription", { "field": label });
  }
  readonly property bool effectiveDefined: hasValue || fallback !== undefined
  readonly property var effectiveValue: hasValue ? explicitValue : fallback
  readonly property bool inheritedActive: !hasValue && descriptor.default === undefined && fallback !== undefined
  readonly property string statusText: {
    if (owned)
      return I18n.tr("studioFields.ui.externallyManaged");
    if (inheritedActive)
      return I18n.tr("studioFields.ui.inheritedValue", { "value": formatValue(effectiveValue) });
    return "";
  }
  readonly property string resetTooltip: descriptor.default !== undefined || fallback !== undefined
    ? I18n.tr("studioFields.ui.restoreDefault")
    : I18n.tr("studioFields.ui.useAutomatic")

  function formatValue(value) {
    if (value === undefined || value === null) return I18n.tr("studioFields.ui.automatic");
    if (typeof value === "boolean") return value ? I18n.tr("studioFields.ui.on") : I18n.tr("studioFields.ui.off");
    if (Schema.isList(value)) {
      const list = Schema.toArray(value);
      if (list.length === 0) return I18n.tr("studioFields.ui.none");
      return list.map(item => String(item)).join(", ");
    }
    if (typeof value === "object") return I18n.tr("studioFields.ui.customTable");
    return String(value);
  }

  function choiceLabel(value) {
    for (const token of Schema.choiceTokens(descriptor.path, value)) {
      const key = "studioFields.choices." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return Schema.humanize(value);
  }

  function editorComponent(desc) {
    if (!desc) return null;
    if (desc.type === "bool") return boolComponent;
    if (desc.type === "int" || desc.type === "float") return numberComponent;
    if (desc.type === "enum") return enumComponent;
    if (desc.type === "color") return colorComponent;
    if (desc.type === "string" && desc.format === "curve") return curveComponent;
    if (desc.type === "string" && desc.format === "effect") return effectComponent;
    if (desc.type === "string" && Schema.isList(desc.values)) return enumComponent;
    if (desc.type === "string" || desc.type === "int_or_string") return textComponent;
    if (desc.type === "string_array" || desc.type === "int_array" || desc.type === "float_array" ||
        desc.type === "enum_or_array" || desc.type === "string_or_string_array" ||
        desc.type === "int_or_string_array")
      return arrayComponent;
    return textComponent;
  }

  NLabel {
    visible: !root.hideHeader && (root.label !== "" || root.description !== "")
    label: root.label
    description: root.description
    Layout.fillWidth: true
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    enabled: root.editable && !root.owned

    Loader {
      id: editorLoader
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignTop
      sourceComponent: root.editorComponent(root.descriptor)
      onLoaded: {
        if (item)
          item.field = root;
      }
    }

    NIconButton {
      id: resetButton
      visible: root.hasValue
      Layout.alignment: Qt.AlignTop
      baseSize: Style.baseWidgetSize * 0.8
      icon: "restore"
      tooltipText: root.resetTooltip
      onClicked: root.edited(undefined)
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.statusText !== ""
    text: root.statusText
    color: root.owned ? HydraColor.mError : HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Component { id: boolComponent; UmbrielFieldBool {} }
  Component { id: numberComponent; UmbrielFieldNumber {} }
  Component { id: enumComponent; UmbrielFieldEnum {} }
  Component { id: textComponent; UmbrielFieldText {} }
  Component { id: colorComponent; UmbrielFieldColor {} }
  Component { id: arrayComponent; UmbrielFieldArray {} }
  Component { id: curveComponent; UmbrielFieldCurve {} }
  Component { id: effectComponent; UmbrielFieldEffect {} }
}
