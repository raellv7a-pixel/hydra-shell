pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielFieldKeyboard.js" as Keyboard

ColumnLayout {
  id: root

  property var devices: []
  property bool loading: false
  property bool loaded: false
  property string error: ""
  property string addError: ""
  property string selectedDevice: ""
  property string expandedName: ""
  property bool manualOpen: false
  property var ruleNames: []

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property bool editable: store.loaded && !store.busy
  readonly property bool owned: (typeof store.isOwned === "function" && store.isOwned("input.device")) ||
    (typeof store.ownersFor === "function" && store.ownersFor(["input.device"]).length > 0)
  readonly property bool editableNow: root.editable && !root.owned
  readonly property string rulesSignature: {
    const list = root.draft.input && Array.isArray(root.draft.input.device) ? root.draft.input.device : [];
    return list.map(rule => String(rule && rule.name !== undefined ? rule.name : "")).join("\u0001");
  }
  readonly property var availableDevices: {
    const names = root.ruleNames.slice();
    return root.devices.filter(device => device && device.name && names.indexOf(String(device.name)) === -1);
  }
  readonly property var availableModel: {
    return root.availableDevices.map(device => ({
      key: device.name,
      name: device.name + " · " + root.typeLabel(device)
    }));
  }

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: {
    root.syncRuleNames();
    root.refreshDevices();
  }
  onRulesSignatureChanged: root.syncRuleNames()
  onAvailableDevicesChanged: {
    if (root.selectedDevice === "" || !root.availableDevices.some(device => device.name === root.selectedDevice))
      root.selectedDevice = root.availableDevices.length > 0 ? String(root.availableDevices[0].name) : "";
  }

  function syncRuleNames() {
    const list = root.draft.input && Array.isArray(root.draft.input.device) ? root.draft.input.device : [];
    const names = list.map(rule => String(rule && rule.name !== undefined ? rule.name : ""));
    root.ruleNames = names;
    if (root.expandedName !== "" && names.indexOf(root.expandedName) === -1)
      root.expandedName = "";
    const available = root.devices.filter(device => device && device.name && names.indexOf(String(device.name)) === -1);
    if (root.selectedDevice !== "" && !available.some(device => device.name === root.selectedDevice))
      root.selectedDevice = available.length > 0 ? String(available[0].name) : "";
  }

  function refreshDevices() {
    if (root.loading)
      return;
    root.loading = true;
    root.error = "";
    deviceProcess.running = true;
  }

  function rulesList() {
    const list = root.draft.input && Array.isArray(root.draft.input.device) ? root.draft.input.device : [];
    return JSON.parse(JSON.stringify(list));
  }

  function ruleForName(name) {
    const list = root.draft.input && Array.isArray(root.draft.input.device) ? root.draft.input.device : [];
    const found = list.find(rule => rule && String(rule.name || "") === name);
    return found && typeof found === "object" ? found : ({});
  }

  function inventoryForName(name) {
    return root.devices.find(device => device && String(device.name) === name) || null;
  }

  function typesForRule(name, rule) {
    const inventory = root.inventoryForName(name);
    if (inventory && Array.isArray(inventory.types) && inventory.types.length > 0)
      return inventory.types.slice();
    if (inventory && inventory.type)
      return [inventory.type];
    const types = [];
    if (!rule || typeof rule !== "object")
      return types;
    const keys = Object.keys(rule);
    if (keys.some(key => ["tap", "tap_and_drag", "tap_button_map", "drag_lock", "disable_while_typing", "scroll_method", "click_method", "disable_on_external_mouse"].indexOf(key) !== -1))
      types.push("touchpad");
    if (keys.some(key => ["scroll_button", "scroll_button_lock", "natural_scroll", "left_handed", "accel_profile", "sensitivity"].indexOf(key) !== -1) && types.indexOf("mouse") === -1)
      types.push("mouse");
    if (keys.some(key => ["layout", "variant", "model", "options", "repeat_rate", "repeat_delay"].indexOf(key) !== -1))
      types.push("keyboard");
    return types.length > 0 ? types : [];
  }

  function primaryType(name, rule) {
    const types = root.typesForRule(name, rule);
    if (types.length > 0) return types[0];
    return "other";
  }

  function typeLabel(deviceOrName) {
    if (typeof deviceOrName === "string")
      return root.trOr("studioFields.ui.input.deviceType." + deviceOrName, Schema.humanize(deviceOrName));
    const device = deviceOrName || ({});
    const types = Array.isArray(device.types) && device.types.length > 0 ? device.types : [device.type || "other"];
    return types.map(type => root.trOr("studioFields.ui.input.deviceType." + type, Schema.humanize(type))).join(" · ");
  }

  function trOr(key, fallback) {
    return I18n.hasTranslation(key) ? I18n.tr(key) : fallback;
  }

  function typeIcon(type) {
    if (type === "keyboard") return "keyboard";
    if (type === "mouse") return "mouse";
    if (type === "touchpad") return "hand-finger";
    if (type === "tablet" || type === "touchscreen") return "device-tablet";
    return "devices";
  }

  function allowedFields(types) {
    const common = ["enabled"];
    const keyboard = ["layout", "variant", "model", "options", "repeat_delay", "repeat_rate"];
    const mouse = ["left_handed", "natural_scroll", "accel_profile", "sensitivity", "scroll_button", "scroll_button_lock"];
    const touchpad = ["tap", "tap_and_drag", "tap_button_map", "drag_lock", "natural_scroll", "left_handed", "accel_profile", "sensitivity", "disable_while_typing", "scroll_method", "click_method"];
    const allowed = new Set(common);
    if (!types || types.length === 0) {
      for (const key of keyboard.concat(mouse).concat(touchpad)) allowed.add(key);
    } else {
      if (types.indexOf("keyboard") !== -1) keyboard.forEach(key => allowed.add(key));
      if (types.indexOf("mouse") !== -1) mouse.forEach(key => allowed.add(key));
      if (types.indexOf("touchpad") !== -1) touchpad.forEach(key => allowed.add(key));
    }
    return allowed;
  }

  function excludeForRule(name) {
    const rule = root.ruleForName(name);
    const types = root.typesForRule(name, rule);
    const allowed = root.allowedFields(types);
    const result = ["name"];
    for (const field of root.allDeviceFields()) {
      if (!allowed.has(field)) result.push(field);
    }
    return result;
  }

  function allDeviceFields() {
    return ["accel_profile", "click_method", "disable_while_typing", "drag_lock", "enabled", "layout",
      "left_handed", "model", "name", "natural_scroll", "options", "repeat_delay", "repeat_rate", "scroll_button",
      "scroll_button_lock", "scroll_method", "sensitivity", "tap", "tap_and_drag", "tap_button_map",
      "variant"];
  }

  function effectiveAllowedFields(name) {
    const rule = root.ruleForName(name);
    const types = root.typesForRule(name, rule);
    const allowed = root.allowedFields(types);
    return root.allDeviceFields().filter(field => field !== "name" && allowed.has(field));
  }

  function overrideListFor(name) {
    const rule = root.ruleForName(name);
    return root.effectiveAllowedFields(name).filter(key => rule && rule[key] !== undefined);
  }

  function ruleSupportsKeyboard(name) {
    const rule = root.ruleForName(name);
    const types = root.typesForRule(name, rule);
    return types.length === 0 || types.indexOf("keyboard") !== -1;
  }

  function ruleHasKeyboardType(name) {
    const rule = root.ruleForName(name);
    const types = root.typesForRule(name, rule);
    return types.indexOf("keyboard") !== -1;
  }

  function guidedKeyboardFields(name) {
    return root.ruleSupportsKeyboard(name) ? ["layout", "variant", "model", "options"] : [];
  }

  function fieldLabel(key) {
    const token = String(key || "").replace(/\[\]$/g, "");
    const labelKey = "studioFields.labels." + token;
    if (I18n.hasTranslation(labelKey))
      return I18n.tr(labelKey);
    return Schema.humanize(token);
  }

  function firstLayoutToken(layoutRaw) {
    return String(layoutRaw || "").split(",")[0].trim().toLowerCase();
  }

  function keyboardPreviewLayout(layoutRaw) {
    const first = root.firstLayoutToken(layoutRaw);
    const preset = Keyboard.findLayout(first);
    return preset ? preset.id : first;
  }

  function keyboardLayoutLabel(layoutRaw) {
    const raw = String(layoutRaw || "").trim();
    if (raw === "")
      return I18n.tr("studioFields.ui.keyboard.systemDefault");
    const preset = Keyboard.findLayout(root.firstLayoutToken(raw));
    if (preset)
      return root.trOr(preset.labelKey, preset.id);
    return I18n.tr("studioFields.ui.keyboard.customLayoutValue", { "value": raw });
  }

  function keyboardVariantLabel(layoutRaw, variantRaw) {
    const raw = String(variantRaw || "").trim();
    const variants = Keyboard.variantsFor(root.firstLayoutToken(layoutRaw));
    if (raw === "") {
      const fallbackVariant = variants.find(variant => variant.id === "");
      return root.trOr(fallbackVariant ? fallbackVariant.labelKey : "studioFields.ui.keyboard.variant_default", "Default");
    }
    const found = variants.find(variant => variant.id === raw.toLowerCase());
    return found ? root.trOr(found.labelKey, found.id) : raw;
  }

  function formatRuleValue(key, value, layoutRaw) {
    if (value === undefined || value === null)
      return "";
    if (typeof value === "boolean")
      return value ? I18n.tr("studioFields.ui.on") : I18n.tr("studioFields.ui.off");
    if (typeof value === "number") {
      const decimal = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
      return String(value).replace(".", decimal);
    }
    if (typeof value === "string") {
      if (key === "layout")
        return root.keyboardLayoutLabel(value);
      if (key === "variant")
        return root.keyboardVariantLabel(layoutRaw, value);
      for (const token of Schema.choiceTokens("input.device[]." + key, value)) {
        const choiceKey = "studioFields.choices." + token;
        if (I18n.hasTranslation(choiceKey))
          return I18n.tr(choiceKey);
      }
      return value;
    }
    return String(value);
  }

  function globalFallbackFor(tableName, field) {
    const table = root.draft.input && root.draft.input[tableName];
    if (table && typeof table === "object" && table[field] !== undefined) return table[field];
    const def = Schema.descriptorDefault(root.store.options || [], "input." + tableName + "." + field);
    return def;
  }

  function fallbacksForRule(name) {
    const rule = root.ruleForName(name);
    const types = root.typesForRule(name, rule);
    const typeList = types.length > 0 ? types : ["keyboard", "mouse", "touchpad"];
    const allowed = root.allowedFields(types);
    const result = { enabled: true };
    if (typeList.indexOf("keyboard") !== -1) {
      for (const field of ["layout", "variant", "model", "options", "repeat_delay", "repeat_rate"]) {
        if (!allowed.has(field)) continue;
        const value = root.globalFallbackFor("keyboard", field);
        if (value !== undefined) result[field] = value;
      }
    }
    if (typeList.indexOf("mouse") !== -1) {
      for (const field of ["natural_scroll", "left_handed", "accel_profile", "sensitivity", "scroll_button", "scroll_button_lock"]) {
        if (!allowed.has(field)) continue;
        const value = root.globalFallbackFor("mouse", field);
        if (value !== undefined) result[field] = value;
      }
    }
    if (typeList.indexOf("touchpad") !== -1) {
      for (const field of ["tap", "tap_and_drag", "tap_button_map", "drag_lock", "disable_while_typing",
        "scroll_method", "click_method", "natural_scroll", "left_handed", "accel_profile", "sensitivity"]) {
        if (!allowed.has(field)) continue;
        if (result[field] !== undefined) continue;
        const value = root.globalFallbackFor("touchpad", field);
        if (value !== undefined) result[field] = value;
      }
    }
    return result;
  }

  function overrideCount(name) {
    const rule = root.ruleForName(name);
    return Object.keys(rule).filter(key => key !== "name" && rule[key] !== undefined).length;
  }

  function addRule(name) {
    const trimmed = String(name || "").trim();
    if (trimmed === "") {
      root.addError = I18n.tr("studioFields.ui.input.deviceNameRequired");
      return;
    }
    const rules = root.rulesList();
    if (rules.some(rule => rule && String(rule.name || "") === trimmed)) {
      root.addError = I18n.tr("studioFields.ui.input.deviceDuplicate", { "name": trimmed });
      return;
    }
    root.addError = "";
    rules.push({ name: trimmed });
    root.store.set("input.device", rules);
    root.expandedName = trimmed;
    root.manualOpen = false;
    if (root.selectedDevice === trimmed)
      root.selectedDevice = "";
  }

  function updateRule(name, key, value) {
    const rules = root.rulesList();
    const index = rules.findIndex(rule => rule && String(rule.name || "") === name);
    if (index === -1) return;
    rules[index] = Schema.immutableSet(rules[index], key, value);
    root.store.set("input.device", rules);
  }

  function removeRule(name) {
    const rules = root.rulesList().filter(rule => !rule || String(rule.name || "") !== name);
    root.store.set("input.device", rules.length > 0 ? rules : undefined);
    if (root.expandedName === name)
      root.expandedName = "";
  }

  Process {
    id: deviceProcess
    command: ["python3", Quickshell.shellDir + "/Scripts/python/umbriel_devices.py"]
    stdout: StdioCollector { id: deviceOutput }
    stderr: StdioCollector { id: deviceError }
    onExited: code => {
      root.loading = false;
      root.loaded = true;
      if (code !== 0) {
        root.error = deviceError.text.trim() || I18n.tr("studioFields.ui.input.devicesLoadFailed");
        return;
      }
      try {
        const payload = JSON.parse(deviceOutput.text);
        const list = Array.isArray(payload) ? payload : (payload.devices || []);
        root.devices = list.filter(device => device && device.name).map(device => ({
          name: String(device.name),
          type: String(device.type || "other"),
          types: Array.isArray(device.types) ? device.types.map(String) : [String(device.type || "other")],
          path: String(device.path || ""),
          vendor: String(device.vendor || ""),
          product: String(device.product || "")
        }));
        root.error = "";
        root.selectedDevice = root.availableDevices.length > 0 ? String(root.availableDevices[0].name) : "";
      } catch (error) {
        root.error = I18n.tr("studioFields.ui.input.devicesInvalid", { "error": String(error) });
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    enabled: root.editableNow
    title: I18n.tr("studioFields.ui.input.devicesTitle")
    description: I18n.tr("studioFields.ui.input.devicesDescription")
    icon: "devices"

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      NText {
        Layout.fillWidth: true
        visible: root.owned
        text: I18n.tr("studioFields.ui.externallyManaged")
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielGeneralNote {
        Layout.fillWidth: true
        icon: "info-circle"
        text: I18n.tr("panels.umbriel.inputPeripherals.deviceScopeNote")
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          text: root.loading
            ? I18n.tr("studioFields.ui.input.devicesChecking")
            : I18n.tr("studioFields.ui.input.devicesFound", { "count": String(root.devices.length) })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NIconButton {
          icon: "refresh"
          tooltipText: I18n.tr("studioFields.ui.input.refreshDevices")
          enabled: !root.loading
          onClicked: root.refreshDevices()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.error !== ""
        text: root.error
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.ruleNames.length === 0
        text: I18n.tr("studioFields.ui.input.devicesEmpty")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.ruleNames
        delegate: ColumnLayout {
          id: ruleCard
          required property var modelData
          readonly property var rule: root.ruleForName(modelData)
          readonly property string deviceType: root.primaryType(modelData, rule)
          readonly property bool expanded: root.expandedName === modelData
          Layout.fillWidth: true
          spacing: Style.marginM

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: ruleHeader.implicitHeight + Style.margin2L
            radius: Style.radiusM
            color: HydraColor.mSurfaceContainerLow

            RowLayout {
              id: ruleHeader
              anchors.fill: parent
              anchors.margins: Style.marginL
              spacing: Style.marginM

              Rectangle {
                Layout.preferredWidth: Math.round(Style.baseWidgetSize * 0.9 * Style.uiScaleRatio)
                Layout.preferredHeight: Layout.preferredWidth
                radius: Style.iRadiusM
                color: HydraColor.mSurfaceContainerHigh
                NIcon {
                  anchors.centerIn: parent
                  icon: root.typeIcon(ruleCard.deviceType)
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeL
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.marginXXS

                NText {
                  Layout.fillWidth: true
                  text: ruleCard.modelData
                  color: HydraColor.mOnSurface
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightSemiBold
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
                NText {
                  Layout.fillWidth: true
                  text: root.typeLabel(ruleCard.deviceType) + " · " +
                    I18n.tr("studioFields.ui.input.deviceOverrides", { "count": String(root.overrideCount(ruleCard.modelData)) })
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeS
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
              }

              NButton {
                text: ruleCard.expanded
                  ? I18n.tr("studioFields.ui.input.hideDevice")
                  : I18n.tr("studioFields.ui.input.editDevice")
                icon: ruleCard.expanded ? "chevron-up" : "chevron-down"
                outlined: true
                enabled: root.editableNow
                onClicked: root.expandedName = ruleCard.expanded ? "" : ruleCard.modelData
              }
              NButton {
                text: I18n.tr("studioFields.ui.input.removeDevice")
                icon: "trash"
                outlined: true
                backgroundColor: HydraColor.mError
                enabled: root.editableNow
                onClicked: root.removeRule(ruleCard.modelData)
              }
            }
          }

          Loader {
            Layout.fillWidth: true
            active: ruleCard.expanded
            sourceComponent: ruleEditorComponent
            onLoaded: {
              if (item)
                item.ruleName = ruleCard.modelData;
            }
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginM
        enabled: root.editableNow

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioFields.ui.input.addDeviceTitle")
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: !root.loading && root.availableDevices.length === 0
          text: root.loaded && root.devices.length > 0
            ? I18n.tr("studioFields.ui.input.devicesAllConfigured")
            : I18n.tr("studioFields.ui.input.devicesNoneAvailable")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        RowLayout {
          Layout.fillWidth: true
          visible: root.availableDevices.length > 0
          spacing: Style.marginS

          NComboBox {
            Layout.fillWidth: true
            minimumWidth: Math.round(220 * Style.uiScaleRatio)
            label: ""
            description: ""
            model: root.availableModel
            currentKey: root.selectedDevice
            placeholder: I18n.tr("studioFields.ui.input.chooseDevice")
            onSelected: key => root.selectedDevice = key
          }

          NButton {
            text: I18n.tr("studioFields.ui.input.addDevice")
            icon: "plus"
            enabled: root.selectedDevice !== "" && !root.owned
            onClicked: root.addRule(root.selectedDevice)
          }
        }

        NButton {
          text: root.manualOpen
            ? I18n.tr("studioFields.ui.input.hideManualDevice")
            : I18n.tr("studioFields.ui.input.addManualDevice")
          outlined: true
          icon: root.manualOpen ? "chevron-up" : "chevron-down"
          enabled: !root.owned
          onClicked: root.manualOpen = !root.manualOpen
        }

        Loader {
          Layout.fillWidth: true
          active: root.manualOpen
          sourceComponent: manualDeviceComponent
        }

        NText {
          Layout.fillWidth: true
          visible: root.addError !== ""
          text: root.addError
          color: HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  Component {
    id: ruleEditorComponent
    ColumnLayout {
      id: ruleEditor
      property string ruleName: ""
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      readonly property var ruleData: root.ruleForName(ruleEditor.ruleName)
      readonly property var ruleTypes: root.typesForRule(ruleEditor.ruleName, ruleEditor.ruleData)
      readonly property bool hasKeyboardEditor: root.ruleSupportsKeyboard(ruleEditor.ruleName)
      readonly property bool hasKeyboardType: root.ruleHasKeyboardType(ruleEditor.ruleName)
      readonly property var fallbacks: root.fallbacksForRule(ruleEditor.ruleName)
      readonly property var allowedKeys: root.effectiveAllowedFields(ruleEditor.ruleName)
      readonly property var overridesList: root.overrideListFor(ruleEditor.ruleName)
      readonly property int inheritedCount: Math.max(0, ruleEditor.allowedKeys.length - ruleEditor.overridesList.length)
      readonly property string effectiveLayout: ruleEditor.ruleData && ruleEditor.ruleData.layout !== undefined
        ? String(ruleEditor.ruleData.layout)
        : String(ruleEditor.fallbacks.layout !== undefined ? ruleEditor.fallbacks.layout : "")
      readonly property string effectiveVariant: ruleEditor.ruleData && ruleEditor.ruleData.variant !== undefined
        ? String(ruleEditor.ruleData.variant)
        : String(ruleEditor.fallbacks.variant !== undefined ? ruleEditor.fallbacks.variant : "")
      readonly property string previewLayoutId: root.keyboardPreviewLayout(ruleEditor.effectiveLayout)
      readonly property string previewKeyboardSummary: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewKeyboard", {
        "layout": root.keyboardLayoutLabel(ruleEditor.effectiveLayout),
        "variant": root.keyboardVariantLabel(ruleEditor.effectiveLayout, ruleEditor.effectiveVariant)
      })
      readonly property string overridesSummary: ruleEditor.overridesList.map(key => {
        const value = ruleEditor.ruleData && ruleEditor.ruleData[key] !== undefined ? ruleEditor.ruleData[key] : undefined;
        const formatted = root.formatRuleValue(key, value, ruleEditor.effectiveLayout);
        return formatted !== ""
          ? root.fieldLabel(key) + ": " + formatted
          : root.fieldLabel(key);
      }).join(" · ")

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: previewContent.implicitHeight + Style.margin2L
        radius: Luminous.radius
        color: Luminous.surface

        ColumnLayout {
          id: previewContent
          anchors.fill: parent
          anchors.margins: Style.marginL
          spacing: Style.marginM

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginM

            NIcon {
              icon: "eye"
              color: Luminous.accent
              pointSize: Style.fontSizeL
              Layout.alignment: Qt.AlignTop
              Accessible.ignored: true
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                text: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewTitle")
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                Accessible.role: Accessible.Heading
              }

              NText {
                Layout.fillWidth: true
                text: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewCounts", {
                  "overrides": String(ruleEditor.overridesList.length),
                  "inherited": String(ruleEditor.inheritedCount)
                })
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }

          NText {
            Layout.fillWidth: true
            text: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewScope")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          Flow {
            Layout.fillWidth: true
            visible: ruleEditor.ruleTypes.length > 0
            spacing: Style.marginXS

            Repeater {
              model: ruleEditor.ruleTypes
              delegate: Rectangle {
                id: typeChip
                required property string modelData
                implicitWidth: typeChipContent.implicitWidth + Style.marginM * 2
                implicitHeight: Math.max(Math.round(22 * Style.uiScaleRatio), Math.round(Style.baseWidgetSize * 0.62 * Style.uiScaleRatio))
                radius: height / 2
                color: HydraColor.blend(Luminous.surface, Luminous.accent, 0.12)

                RowLayout {
                  id: typeChipContent
                  anchors.centerIn: parent
                  spacing: Style.marginXS

                  NIcon {
                    icon: root.typeIcon(typeChip.modelData)
                    color: Luminous.accent
                    pointSize: Style.fontSizeXS
                    Accessible.ignored: true
                  }

                  NText {
                    text: root.typeLabel(typeChip.modelData)
                    color: HydraColor.mOnSurface
                    pointSize: Style.fontSizeXS
                  }
                }
              }
            }
          }

          NText {
            Layout.fillWidth: true
            visible: ruleEditor.ruleTypes.length === 0
            text: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewUnknown")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginS
            visible: ruleEditor.hasKeyboardType

            NText {
              Layout.fillWidth: true
              text: ruleEditor.previewKeyboardSummary
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            UmbrielFieldKeyboardPreview {
              layout: ruleEditor.previewLayoutId
              variant: ruleEditor.effectiveVariant
            }

            NText {
              Layout.fillWidth: true
              text: I18n.tr("panels.umbriel.inputPeripherals.keyboardDevicePreviewCaption")
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeXS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          NText {
            Layout.fillWidth: true
            visible: ruleEditor.overridesList.length > 0
            text: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewOverrides", {
              "fields": ruleEditor.overridesSummary
            })
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            visible: ruleEditor.overridesList.length === 0
            text: I18n.tr("panels.umbriel.inputPeripherals.devicePreviewInheritedAll")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS
        visible: ruleEditor.hasKeyboardEditor

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioFields.ui.input.keyboardTitle")
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          Accessible.role: Accessible.Heading
        }

        UmbrielFieldKeyboard {
          Layout.fillWidth: true
          values: ruleEditor.ruleData
          fallbackValues: ruleEditor.fallbacks
          allowInherited: true
          editable: root.editableNow
          owned: root.owned
          onChanged: (field, value) => root.updateRule(ruleEditor.ruleName, field, value)
        }
      }

      UmbrielStudioFields {
        Layout.fillWidth: true
        path: "input.device[]"
        values: ruleEditor.ruleData
        exclude: root.excludeForRule(ruleEditor.ruleName).concat(root.guidedKeyboardFields(ruleEditor.ruleName))
        fallbacks: ruleEditor.fallbacks
        onEdited: (key, value) => root.updateRule(ruleEditor.ruleName, key, value)
      }
    }
  }

  Component {
    id: manualDeviceComponent
    ColumnLayout {
      id: manualDeviceRoot
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginS

      function submit() {
        const name = manualDeviceInput.text.trim();
        root.addError = "";
        root.addRule(name);
        if (root.addError === "")
          manualDeviceInput.text = "";
      }

      NTextInput {
        id: manualDeviceInput
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.input.manualDeviceLabel")
        description: I18n.tr("studioFields.ui.input.manualDeviceDescription")
        placeholderText: I18n.tr("studioFields.ui.input.manualDevicePlaceholder")
        showClearButton: true
        onAccepted: manualDeviceRoot.submit()
      }

      NButton {
        text: I18n.tr("studioFields.ui.input.addManualDeviceButton")
        icon: "plus"
        outlined: true
        onClicked: manualDeviceRoot.submit()
      }
    }
  }
}
