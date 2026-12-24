pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielOutputSchema.js" as OutputSchema

ColumnLayout {
  id: root

  property var descriptor: ({})
  property string outputName: ""
  property var outputValues: ({})
  property var explicitValue
  property bool hasValue: false
  property var fallback
  property bool owned: false
  property bool editable: true
  property bool dynamicOnly: false

  signal edited(var value)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property string key: root.descriptor && root.descriptor.key ? String(root.descriptor.key) : ""
  readonly property bool hideHeader: root.descriptor && root.descriptor.type === "bool"
  readonly property var tokens: Schema.pathTokens(root.descriptor ? root.descriptor.path : "")
  readonly property string leafText: {
    const path = String(root.descriptor && root.descriptor.path ? root.descriptor.path : "");
    return Schema.humanize(path.split(".").pop() || "");
  }
  readonly property string label: {
    if (root.key === "layout.mode")
      return I18n.tr("panels.umbriel.output-studio.field-layout-mode");
    if (root.key === "layout.scrolling.default_extent_fraction")
      return I18n.tr("panels.umbriel.output-studio.field-default-extent-label");
    for (const token of root.tokens) {
      const translationKey = "studioFields.labels." + token;
      if (I18n.hasTranslation(translationKey))
        return I18n.tr(translationKey);
    }
    return root.leafText;
  }
  readonly property string description: {
    if (root.key === "layout.mode")
      return I18n.tr("panels.umbriel.output-studio.field-layout-mode-description");
    if (root.key === "layout.scrolling.default_extent_fraction")
      return I18n.tr("panels.umbriel.output-studio.field-default-extent-description");
    if (root.key === "workspaces")
      return I18n.tr("panels.umbriel.output-studio.field-workspaces-description");
    if (root.dynamicOnly)
      return I18n.tr("panels.umbriel.output-guidance.dynamic-only");
    for (const token of root.tokens) {
      const translationKey = "studioFields.descriptions." + token;
      if (I18n.hasTranslation(translationKey))
        return I18n.tr(translationKey);
    }
    return I18n.tr("studioFields.ui.fieldFallbackDescription", { "field": root.label });
  }
  readonly property bool effectiveDefined: root.hasValue || root.fallback !== undefined
  readonly property var effectiveValue: root.hasValue ? root.explicitValue : root.fallback
  readonly property bool inheritedActive: !root.hasValue && root.descriptor &&
    root.descriptor.default === undefined && root.fallback !== undefined
  readonly property string statusText: {
    if (root.owned)
      return I18n.tr("studioFields.ui.externallyManaged");
    if (root.inheritedActive)
      return I18n.tr("studioFields.ui.inheritedValue", { "value": root.formatValue(root.effectiveValue) });
    return "";
  }
  readonly property var issue: root.effectiveDefined
    ? OutputSchema.fieldIssue(root.descriptor, root.effectiveValue)
    : null
  readonly property string issueText: root.dynamicOnly && root.hasValue
    ? I18n.tr("panels.umbriel.output-guidance.reset-minimum")
    : root.issue ? I18n.tr(OutputSchema.issueKey(root.issue), root.issue.params || ({})) : ""
  readonly property color issueColor: root.issue && root.issue.severity === "warning"
    ? HydraColor.mTertiary : HydraColor.mError
  readonly property string resetTooltip: root.descriptor &&
    (root.descriptor.default !== undefined || root.fallback !== undefined)
    ? I18n.tr("studioFields.ui.restoreDefault")
    : I18n.tr("studioFields.ui.useAutomatic")

  function formatValue(value) {
    if (value === undefined || value === null)
      return I18n.tr("studioFields.ui.automatic");
    if (typeof value === "boolean")
      return value ? I18n.tr("studioFields.ui.on") : I18n.tr("studioFields.ui.off");
    if (Schema.isList(value)) {
      const list = Schema.toArray(value);
      if (list.length === 0)
        return I18n.tr("studioFields.ui.none");
      return list.map(item => String(item)).join(", ");
    }
    if (typeof value === "object")
      return I18n.tr("studioFields.ui.customTable");
    return String(value);
  }

  function choiceLabel(value) {
    for (const token of Schema.choiceTokens(root.descriptor.path, value)) {
      const translationKey = "studioFields.choices." + token;
      if (I18n.hasTranslation(translationKey))
        return I18n.tr(translationKey);
    }
    return Schema.humanize(value);
  }

  function editorComponent(desc) {
    if (!desc)
      return null;
    if (root.key === "bit_depth")
      return bitDepthComponent;
    if (root.key === "color_profile")
      return colorProfileComponent;
    if (root.key === "workspaces")
      return workspacesComponent;
    if (desc.type === "bool")
      return boolComponent;
    if (desc.type === "int" || desc.type === "float")
      return numberComponent;
    if (desc.type === "enum")
      return enumComponent;
    if (desc.type === "string" && desc.format === "curve")
      return curveComponent;
    if (desc.type === "string" && desc.format === "effect")
      return effectComponent;
    if (desc.type === "string" && Schema.isList(desc.values))
      return enumComponent;
    if (desc.type === "string" || desc.type === "int_or_string")
      return textComponent;
    if (desc.type === "string_array" || desc.type === "int_array" || desc.type === "float_array" ||
        desc.type === "enum_or_array" || desc.type === "string_or_string_array" ||
        desc.type === "int_or_string_array")
      return arrayComponent;
    return textComponent;
  }

  NLabel {
    Layout.fillWidth: true
    visible: !root.hideHeader && (root.label !== "" || root.description !== "")
    label: root.label
    description: root.description
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    // An explicit Studio override can be removed without modifying an external owner.
    enabled: root.editable

    Loader {
      id: editorLoader
      enabled: !root.owned && !root.dynamicOnly
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignTop
      sourceComponent: root.editorComponent(root.descriptor)
      onLoaded: {
        if (item)
          item.field = root;
      }
    }

    NIconButton {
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

  RowLayout {
    Layout.fillWidth: true
    visible: root.issueText !== ""
    spacing: Style.marginXS

    NIcon {
      Layout.alignment: Qt.AlignTop
      icon: root.issue && root.issue.severity === "warning" ? "alert-triangle" : "alert-circle"
      color: root.issueColor
      pointSize: Style.fontSizeS
    }

    NText {
      Layout.fillWidth: true
      text: root.issueText
      color: root.issueColor
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }
  }

  Component { id: boolComponent; UmbrielFieldBool {} }
  Component { id: numberComponent; UmbrielFieldNumber {} }
  Component { id: enumComponent; UmbrielFieldEnum {} }
  Component { id: textComponent; UmbrielFieldText {} }
  Component { id: arrayComponent; UmbrielFieldArray {} }
  Component { id: curveComponent; UmbrielFieldCurve {} }
  Component { id: effectComponent; UmbrielFieldEffect {} }
  Component { id: bitDepthComponent; UmbrielOutputBitDepth {} }
  Component { id: colorProfileComponent; UmbrielOutputColorProfile {} }
  Component { id: workspacesComponent; UmbrielOutputWorkspaces {} }
}
