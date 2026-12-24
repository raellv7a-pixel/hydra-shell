pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldKeyboard.js" as Keyboard

ColumnLayout {
  id: root

  property var values: ({})
  property var fallbackValues: ({})
  property bool editable: true
  property bool owned: false
  property bool advancedOpen: false
  property bool allowInherited: false

  signal changed(string field, var value)

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property bool inheritMode: root.allowInherited === true
  readonly property var safeValues: root.values && typeof root.values === "object" ? root.values : ({})
  readonly property var fallbackTable: root.fallbackValues && typeof root.fallbackValues === "object" ? root.fallbackValues : ({})
  readonly property bool layoutExplicit: root.inheritMode && root.safeValues.layout !== undefined
  readonly property bool variantExplicit: root.inheritMode && root.safeValues.variant !== undefined
  readonly property bool modelExplicit: root.inheritMode && root.safeValues.model !== undefined
  readonly property bool optionsExplicit: root.inheritMode && root.safeValues.options !== undefined
  readonly property string ownLayoutRaw: root.safeValues.layout !== undefined ? String(root.safeValues.layout) : ""
  readonly property string ownVariantRaw: root.safeValues.variant !== undefined ? String(root.safeValues.variant) : ""
  readonly property string ownModelRaw: root.safeValues.model !== undefined ? String(root.safeValues.model) : ""
  readonly property string ownOptionsRaw: root.safeValues.options !== undefined ? String(root.safeValues.options) : ""
  readonly property string fallbackLayoutRaw: root.fallbackTable.layout !== undefined ? String(root.fallbackTable.layout) : ""
  readonly property string fallbackVariantRaw: root.fallbackTable.variant !== undefined ? String(root.fallbackTable.variant) : ""
  readonly property string fallbackModelRaw: root.fallbackTable.model !== undefined ? String(root.fallbackTable.model) : ""
  readonly property string fallbackOptionsRaw: root.fallbackTable.options !== undefined ? String(root.fallbackTable.options) : ""
  readonly property string layoutRaw: root.inheritMode && !root.layoutExplicit ? root.fallbackLayoutRaw : root.ownLayoutRaw
  readonly property string variantRaw: root.inheritMode && !root.variantExplicit ? root.fallbackVariantRaw : root.ownVariantRaw
  readonly property string modelRaw: root.inheritMode && !root.modelExplicit ? root.fallbackModelRaw : root.ownModelRaw
  readonly property string optionsRaw: root.inheritMode && !root.optionsExplicit ? root.fallbackOptionsRaw : root.ownOptionsRaw
  readonly property string firstLayout: root.layoutRaw.split(",")[0].trim().toLowerCase()
  readonly property var previewPreset: Keyboard.findLayout(root.firstLayout)
  readonly property string previewLayout: root.previewPreset ? root.previewPreset.id : root.firstLayout
  readonly property bool systemDefault: root.layoutRaw.trim() === ""
  readonly property bool editableNow: root.editable && !root.owned
  readonly property string layoutKey: {
    if (root.inheritMode && !root.layoutExplicit)
      return "__inherit__";
    if (root.layoutRaw.trim() === "")
      return "";
    if (root.layoutRaw.indexOf(",") !== -1)
      return "__custom__";
    const preset = Keyboard.findLayout(root.layoutRaw.trim());
    return preset ? preset.id : "__custom__";
  }
  readonly property string variantKey: {
    if (root.inheritMode && !root.variantExplicit)
      return "__inherit__";
    const variants = Keyboard.variantsFor(root.previewLayout || "");
    if (variants.some(variant => variant.id === root.variantRaw.toLowerCase()))
      return root.variantRaw.toLowerCase();
    return root.variantRaw === "" ? "" : "__custom__";
  }
  readonly property string modelKey: {
    if (root.inheritMode && !root.modelExplicit)
      return "__inherit__";
    if (root.modelRaw === "")
      return "";
    const found = Keyboard.MODELS.find(model => model.id === root.modelRaw);
    return found ? found.id : "__custom__";
  }

  function trOr(key, fallback) {
    return I18n.hasTranslation(key) ? I18n.tr(key) : fallback;
  }

  function layoutLabel(layoutRaw) {
    const raw = String(layoutRaw || "").trim();
    if (raw === "")
      return I18n.tr("studioFields.ui.keyboard.systemDefault");
    const first = raw.split(",")[0].trim().toLowerCase();
    const preset = Keyboard.findLayout(first);
    if (preset)
      return root.trOr(preset.labelKey, preset.id);
    return I18n.tr("studioFields.ui.keyboard.customLayoutValue", { "value": raw });
  }

  function variantLabel(layoutRaw, variantRaw) {
    const raw = String(variantRaw || "").trim();
    const variants = Keyboard.variantsFor(root.firstLayoutFrom(layoutRaw));
    if (raw === "") {
      const fallbackVariant = variants.find(variant => variant.id === "");
      return root.trOr(fallbackVariant ? fallbackVariant.labelKey : "studioFields.ui.keyboard.variant_default", "Default");
    }
    const found = variants.find(variant => variant.id === raw.toLowerCase());
    return found ? root.trOr(found.labelKey, found.id) : raw;
  }

  function firstLayoutFrom(layoutRaw) {
    return String(layoutRaw || "").split(",")[0].trim().toLowerCase();
  }

  function modelLabel(modelRaw) {
    const raw = String(modelRaw || "");
    if (raw === "")
      return I18n.tr("studioFields.ui.automatic");
    const found = Keyboard.MODELS.find(model => model.id === raw);
    if (found)
      return root.trOr(found.labelKey, found.id);
    return raw;
  }

  function optionList() {
    return Keyboard.splitOptions(root.optionsRaw);
  }

  readonly property var layoutModel: {
    const items = [];
    if (root.inheritMode) {
      items.push({
        key: "__inherit__",
        name: I18n.tr("panels.umbriel.inputPeripherals.keyboardInheritLayout", {
          "value": root.layoutLabel(root.fallbackLayoutRaw)
        })
      });
    }
    items.push({ key: "", name: root.trOr("studioFields.ui.keyboard.systemDefault", "System default") });
    for (const layout of Keyboard.LAYOUTS)
      items.push({ key: layout.id, name: root.trOr(layout.labelKey, layout.id) });
    if (root.layoutKey === "__custom__")
      items.push({ key: "__custom__", name: I18n.tr("studioFields.ui.keyboard.customLayoutValue", { "value": root.layoutRaw }) });
    return items;
  }

  readonly property var variantModel: {
    const items = [];
    if (root.inheritMode) {
      items.push({
        key: "__inherit__",
        name: I18n.tr("panels.umbriel.inputPeripherals.keyboardInheritVariant", {
          "value": root.variantLabel(root.fallbackLayoutRaw, root.fallbackVariantRaw)
        })
      });
    }
    const variants = Keyboard.variantsFor(root.previewLayout || "");
    for (const variant of variants)
      items.push({ key: variant.id, name: root.trOr(variant.labelKey, variant.id === "" ? "Default" : variant.id) });
    if (root.variantKey === "__custom__")
      items.push({ key: "__custom__", name: I18n.tr("studioFields.ui.keyboard.currentCustom", { "value": root.variantRaw }) });
    return items;
  }

  readonly property var modelModel: {
    const items = [];
    if (root.inheritMode) {
      items.push({
        key: "__inherit__",
        name: I18n.tr("panels.umbriel.inputPeripherals.keyboardInheritModel", {
          "value": root.modelLabel(root.fallbackModelRaw)
        })
      });
    }
    for (const model of Keyboard.MODELS)
      items.push({ key: model.id, name: root.trOr(model.labelKey, model.id === "" ? "Automatic" : model.id) });
    if (root.modelKey === "__custom__")
      items.push({ key: "__custom__", name: I18n.tr("studioFields.ui.keyboard.currentCustom", { "value": root.modelRaw }) });
    return items;
  }

  UmbrielGeneralNote {
    Layout.fillWidth: true
    visible: root.inheritMode
    icon: "info-circle"
    text: I18n.tr("panels.umbriel.inputPeripherals.keyboardDeviceScope")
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
        if (key === "" && !root.inheritMode) {
          root.changed("layout", undefined);
          root.changed("variant", undefined);
          root.changed("model", undefined);
          root.changed("options", undefined);
          return;
        }
        const inherit = key === "__inherit__";
        const layout = inherit ? root.fallbackLayoutRaw : key;
        const variant = root.variantRaw.toLowerCase();
        root.changed("layout", inherit ? undefined : key);
        if (inherit && !root.variantExplicit)
          return;
        if (variant && !Keyboard.variantsFor(root.firstLayoutFrom(layout)).some(item => item.id === variant))
          root.changed("variant", root.inheritMode && !inherit && root.fallbackVariantRaw ? "" : undefined);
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
        if (key === "__inherit__") {
          root.changed("variant", undefined);
          return;
        }
        if (root.inheritMode)
          root.changed("variant", key);
        else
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
      text: root.inheritMode
        ? I18n.tr("panels.umbriel.inputPeripherals.keyboardDevicePreviewCaption")
        : I18n.tr("studioFields.ui.keyboard.previewCaption")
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
          if (key === "__inherit__") {
            root.changed("model", undefined);
            return;
          }
          if (root.inheritMode)
            root.changed("model", key);
          else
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

      UmbrielGeneralNote {
        Layout.fillWidth: true
        visible: root.inheritMode && !root.optionsExplicit
        icon: "link"
        text: I18n.tr("panels.umbriel.inputPeripherals.keyboardOptionsInheritedNote")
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
              if (root.inheritMode)
                root.changed("options", next === root.fallbackOptionsRaw ? undefined : next);
              else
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

      UmbrielGeneralNote {
        Layout.fillWidth: true
        visible: root.inheritMode
        icon: "info-circle"
        text: I18n.tr("panels.umbriel.inputPeripherals.keyboardManualInheritHint")
      }

      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualLayout")
        description: I18n.tr("studioFields.ui.keyboard.manualLayoutDescription")
        value: root.safeValues.layout
        onCommitted: value => root.changed("layout", value)
      }
      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualVariant")
        description: I18n.tr("studioFields.ui.keyboard.manualVariantDescription")
        value: root.safeValues.variant
        onCommitted: value => root.changed("variant", value)
      }
      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualModel")
        description: I18n.tr("studioFields.ui.keyboard.manualModelDescription")
        value: root.safeValues.model
        onCommitted: value => root.changed("model", value)
      }
      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.keyboard.manualOptions")
        description: I18n.tr("studioFields.ui.keyboard.manualOptionsDescription")
        value: root.safeValues.options
        onCommitted: value => root.changed("options", value)
      }

      NButton {
        text: root.inheritMode
          ? I18n.tr("panels.umbriel.inputPeripherals.keyboardInheritAll")
          : I18n.tr("studioFields.ui.keyboard.resetSystem")
        icon: "restore"
        outlined: true
        enabled: root.inheritMode
          ? (root.layoutExplicit || root.variantExplicit || root.modelExplicit || root.optionsExplicit)
          : (!root.systemDefault || root.variantRaw !== "" || root.modelRaw !== "" || root.optionsRaw !== "")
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
