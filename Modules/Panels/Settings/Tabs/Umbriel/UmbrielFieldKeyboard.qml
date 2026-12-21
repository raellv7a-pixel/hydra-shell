pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldKeyboard.js" as Keyboard

ColumnLayout {
  id: root

  property var values: ({})
  property bool editable: true
  property bool owned: false
  property bool advancedOpen: false

  signal changed(string field, var value)

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property string layoutRaw: String(root.values.layout || "")
  readonly property string variantRaw: String(root.values.variant || "")
  readonly property string modelRaw: String(root.values.model || "")
  readonly property string optionsRaw: String(root.values.options || "")
  readonly property string firstLayout: root.layoutRaw.split(",")[0].trim().toLowerCase()
  readonly property var previewPreset: Keyboard.findLayout(root.firstLayout)
  readonly property string previewLayout: root.previewPreset ? root.previewPreset.id : root.firstLayout
  readonly property bool systemDefault: root.layoutRaw.trim() === ""
  readonly property bool editableNow: root.editable && !root.owned
  readonly property string layoutKey: {
    if (root.systemDefault) return "";
    if (root.layoutRaw.indexOf(",") !== -1) return "__custom__";
    const preset = Keyboard.findLayout(root.layoutRaw.trim());
    return preset ? preset.id : "__custom__";
  }
  readonly property string variantKey: {
    const variants = Keyboard.variantsFor(root.previewLayout || "");
    if (variants.some(variant => variant.id === root.variantRaw.toLowerCase())) return root.variantRaw.toLowerCase();
    return root.variantRaw === "" ? "" : "__custom__";
  }
  readonly property string modelKey: {
    if (root.modelRaw === "") return "";
    const found = Keyboard.MODELS.find(model => model.id === root.modelRaw);
    return found ? found.id : "__custom__";
  }

  function trOr(key, fallback) {
    return I18n.hasTranslation(key) ? I18n.tr(key) : fallback;
  }

  function optionList() {
    return Keyboard.splitOptions(root.optionsRaw);
  }

  readonly property var layoutModel: {
    const items = [{ key: "", name: root.trOr("studioFields.ui.keyboard.systemDefault", "System default") }];
    for (const layout of Keyboard.LAYOUTS)
      items.push({ key: layout.id, name: root.trOr(layout.labelKey, layout.id) });
    if (root.layoutKey === "__custom__")
      items.push({ key: "__custom__", name: I18n.tr("studioFields.ui.keyboard.customLayoutValue", { "value": root.layoutRaw }) });
    return items;
  }

  readonly property var variantModel: {
    const items = [];
    const variants = Keyboard.variantsFor(root.previewLayout || "");
    for (const variant of variants)
      items.push({ key: variant.id, name: root.trOr(variant.labelKey, variant.id === "" ? "Default" : variant.id) });
    if (root.variantKey === "__custom__")
      items.push({ key: "__custom__", name: I18n.tr("studioFields.ui.keyboard.currentCustom", { "value": root.variantRaw }) });
    return items;
  }

  readonly property var modelModel: {
    const items = [];
    for (const model of Keyboard.MODELS)
      items.push({ key: model.id, name: root.trOr(model.labelKey, model.id === "" ? "Automatic" : model.id) });
    if (root.modelKey === "__custom__")
      items.push({ key: "__custom__", name: I18n.tr("studioFields.ui.keyboard.currentCustom", { "value": root.modelRaw }) });
    return items;
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginM
    enabled: root.editableNow

    NComboBox {
      Layout.fillWidth: true
      minimumWidth: Math.round(240 * Style.uiScaleRatio)
      label: I18n.tr("studioFields.ui.keyboard.layoutLabel")
      description: I18n.tr("studioFields.ui.keyboard.layoutDescription")
      model: root.layoutModel
      currentKey: root.layoutKey
      onSelected: key => {
        if (key === "__custom__") {
          root.advancedOpen = true;
          return;
        }
        if (key === "") {
          root.changed("layout", undefined);
          root.changed("variant", undefined);
          root.changed("model", undefined);
          root.changed("options", undefined);
          return;
        }
        root.changed("layout", key);
        const variants = Keyboard.variantsFor(key);
        if (!variants.some(variant => variant.id === root.variantRaw.toLowerCase()))
          root.changed("variant", undefined);
      }
    }

    NComboBox {
      Layout.fillWidth: true
      minimumWidth: Math.round(240 * Style.uiScaleRatio)
      visible: !root.systemDefault && root.layoutKey !== "__custom__"
      label: I18n.tr("studioFields.ui.keyboard.variantLabel")
      description: I18n.tr("studioFields.ui.keyboard.variantDescription")
      model: root.variantModel
      currentKey: root.variantKey
      onSelected: key => {
        if (key === "__custom__") {
          root.advancedOpen = true;
          return;
        }
        root.changed("variant", key === "" ? undefined : key);
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.systemDefault
      text: I18n.tr("studioFields.ui.keyboard.systemHint")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioFields.ui.keyboard.previewCaption")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielFieldKeyboardPreview {
      layout: root.previewLayout
      variant: root.variantRaw
    }
  }

  NButton {
    outlined: true
    icon: root.advancedOpen ? "chevron-up" : "chevron-down"
    text: root.advancedOpen
      ? I18n.tr("studioFields.ui.hideAdvanced")
      : I18n.tr("studioFields.ui.keyboard.showAdvanced")
    enabled: root.editableNow
    onClicked: root.advancedOpen = !root.advancedOpen
  }

  Loader {
    Layout.fillWidth: true
    active: root.advancedOpen
    sourceComponent: advancedComponent
  }

  NText {
    Layout.fillWidth: true
    visible: root.owned
    text: I18n.tr("studioFields.ui.externallyManaged")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Component {
    id: advancedComponent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL
      enabled: root.editableNow

      NComboBox {
        Layout.fillWidth: true
        minimumWidth: Math.round(240 * Style.uiScaleRatio)
        label: I18n.tr("studioFields.ui.keyboard.modelLabel")
        description: I18n.tr("studioFields.ui.keyboard.modelDescription")
        model: root.modelModel
        currentKey: root.modelKey
        onSelected: key => {
          if (key === "__custom__") return;
          root.changed("model", key === "" ? undefined : key);
        }
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.keyboard.optionsTitle")
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.keyboard.optionsDescription")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.systemDefault
        text: I18n.tr("studioFields.ui.keyboard.optionsNeedsLayout")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS
        enabled: !root.systemDefault

        Repeater {
          model: Keyboard.OPTIONS
          delegate: NCheckbox {
            required property var modelData
            Layout.fillWidth: true
            label: root.trOr(modelData.labelKey, modelData.id)
            checked: root.optionList().indexOf(modelData.id) !== -1
            onToggled: checked => {
              const next = Keyboard.toggleOption(root.optionsRaw, modelData.id, checked);
              root.changed("options", next === "" ? undefined : next);
            }
          }
        }
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.keyboard.manualTitle")
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.keyboard.manualDescription")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualLayout")
        description: I18n.tr("studioFields.ui.keyboard.manualLayoutDescription")
        value: root.values.layout
        onCommitted: value => root.changed("layout", value)
      }
      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualVariant")
        description: I18n.tr("studioFields.ui.keyboard.manualVariantDescription")
        value: root.values.variant
        onCommitted: value => root.changed("variant", value)
      }
      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualModel")
        description: I18n.tr("studioFields.ui.keyboard.manualModelDescription")
        value: root.values.model
        onCommitted: value => root.changed("model", value)
      }
      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualOptions")
        description: I18n.tr("studioFields.ui.keyboard.manualOptionsDescription")
        value: root.values.options
        onCommitted: value => root.changed("options", value)
      }

      NButton {
        text: I18n.tr("studioFields.ui.keyboard.resetSystem")
        icon: "restore"
        outlined: true
        enabled: !root.systemDefault || root.variantRaw !== "" || root.modelRaw !== "" || root.optionsRaw !== ""
        onClicked: {
          root.changed("layout", undefined);
          root.changed("variant", undefined);
          root.changed("model", undefined);
          root.changed("options", undefined);
        }
      }
    }
  }
}
