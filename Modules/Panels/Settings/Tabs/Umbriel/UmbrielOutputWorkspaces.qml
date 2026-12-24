pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "../Display"
import "../Display/DisplayProfiles.js" as Logic
import "UmbrielOutputSchema.js" as OutputSchema

ColumnLayout {
  id: root

  property var field
  property string errorText: ""

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var effective: root.field ? root.field.effectiveValue : undefined
  readonly property bool allowAutomatic: root.field && root.field.fallback === undefined && !root.field.hasValue
  readonly property string mode: root.modeFor(root.effective)
  readonly property var policy: {
    const output = root.field?.outputValues || {};
    return Logic.workspacePolicy(root.mode === "names" ? root.namesArray() : root.effective, {
      minimum: output.min_workspaces,
      axis: output.workspace_axis,
      cyclic: output.cyclic_workspaces === true
    });
  }
  property int countMemory: 4
  property var namesMemory: ["1"]

  Component.onCompleted: root.syncMemory()
  onEffectiveChanged: {
    root.errorText = "";
    root.syncMemory();
  }

  function isListValue(value) {
    return OutputSchema.isList(value);
  }

  function modeFor(value) {
    if (isListValue(value))
      return "names";
    if (typeof value === "number")
      return "count";
    if (value === "global")
      return "global";
    return "dynamic";
  }

  function namesArray() {
    if (root.mode !== "names")
      return [];
    const source = OutputSchema.toArray(root.effective);
    const result = [];
    for (let index = 0; index < source.length; ++index)
      result.push(String(source[index]));
    return result;
  }

  function countValue() {
    if (typeof root.effective === "number" && Number.isFinite(root.effective))
      return Math.max(1, Math.min(64, Math.round(root.effective)));
    return Math.max(1, Math.min(64, root.countMemory));
  }

  function syncMemory() {
    if (typeof root.effective === "number" && Number.isFinite(root.effective))
      root.countMemory = Math.max(1, Math.min(64, Math.round(root.effective)));
    const list = root.namesArray();
    if (list.length > 0)
      root.namesMemory = list;
  }

  function hasName(list, name, exceptIndex) {
    for (let index = 0; index < list.length; ++index) {
      if (index !== exceptIndex && list[index] === name)
        return true;
    }
    return false;
  }

  function emitNames(list) {
    if (!root.field)
      return;
    root.errorText = "";
    root.field.edited(list);
  }

  function updateName(index, raw) {
    const list = root.namesArray();
    if (index < 0 || index >= list.length)
      return false;
    const name = String(raw === undefined || raw === null ? "" : raw).trim();
    if (name === "") {
      root.errorText = I18n.tr("panels.umbriel.output-studio.validation.workspaces-name");
      return false;
    }
    if (root.hasName(list, name, index)) {
      root.errorText = I18n.tr("panels.umbriel.output-studio.validation.workspaces-duplicate", { "name": name });
      return false;
    }
    if (name === list[index]) {
      root.errorText = "";
      return true;
    }
    list[index] = name;
    root.emitNames(list);
    return true;
  }

  function removeName(index) {
    const list = root.namesArray();
    if (list.length <= 1 || index < 0 || index >= list.length)
      return;
    list.splice(index, 1);
    root.emitNames(list);
  }

  function addName(raw) {
    const name = String(raw === undefined || raw === null ? "" : raw).trim();
    const list = root.namesArray();
    if (name === "") {
      root.errorText = I18n.tr("panels.umbriel.output-studio.validation.workspaces-name");
      return false;
    }
    if (list.length >= 64) {
      root.errorText = I18n.tr("panels.umbriel.output-studio.workspaces-max");
      return false;
    }
    if (root.hasName(list, name, -1)) {
      root.errorText = I18n.tr("panels.umbriel.output-studio.validation.workspaces-duplicate", { "name": name });
      return false;
    }
    list.push(name);
    root.emitNames(list);
    if (addNameInput) {
      addNameInput.text = "";
      addNameInput.inputItem.forceActiveFocus();
    }
    return true;
  }

  function chooseMode(key) {
    if (!root.field)
      return;
    root.errorText = "";
    if (key === "__auto__") {
      root.field.edited(undefined);
      return;
    }
    if (key === "dynamic" || key === "global") {
      root.field.edited(key);
      return;
    }
    if (key === "count") {
      root.field.edited(root.countValue());
      return;
    }
    if (key === "names") {
      const existing = OutputSchema.toArray(root.namesMemory);
      const list = [];
      for (let index = 0; index < existing.length && list.length < 64; ++index) {
        const name = String(existing[index]);
        if (name.trim() !== "" && !root.hasName(list, name, -1))
          list.push(name);
      }
      root.field.edited(list.length > 0 ? list : ["1"]);
    }
  }

  readonly property var modeModel: {
    const items = [];
    if (root.allowAutomatic)
      items.push({ key: "__auto__", name: I18n.tr("studioFields.ui.automatic") });
    items.push({
      key: "dynamic",
      name: root.field ? root.field.choiceLabel("dynamic") : I18n.tr("studioFields.choices.dynamic")
    });
    items.push({
      key: "global",
      name: root.field ? root.field.choiceLabel("global") : I18n.tr("studioFields.choices.global")
    });
    items.push({
      key: "count",
      name: I18n.tr("panels.umbriel.output-studio.workspaces-mode-count")
    });
    items.push({
      key: "names",
      name: I18n.tr("panels.umbriel.output-studio.workspaces-mode-names")
    });
    return items;
  }

  readonly property string currentKey: root.allowAutomatic ? "__auto__" : root.mode

  DisplayWorkspacesPreview {
    Layout.fillWidth: true
    mode: root.policy.mode
    count: root.policy.count
    names: root.policy.names
    axis: root.policy.axis
    cyclic: root.policy.cyclic
    minimum: root.policy.minimum
  }

  NComboBox {
    Layout.fillWidth: true
    label: ""
    description: ""
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    placeholder: I18n.tr("studioFields.ui.automatic")
    model: root.modeModel
    currentKey: root.currentKey
    onSelected: key => root.chooseMode(key)
  }

  ColumnLayout {
    Layout.fillWidth: true
    visible: root.mode === "count"
    spacing: Style.marginS

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.output-studio.workspaces-count-label")
      description: I18n.tr("panels.umbriel.output-studio.workspaces-count-description")
      from: 1
      to: 64
      stepSize: 1
      snapAlways: true
      value: root.countValue()
      text: String(Math.round(value))
      onMoved: value => {
        if (root.field)
          root.field.edited(Math.round(value));
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    visible: root.mode === "names"
    spacing: Style.marginS

    NLabel {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.output-studio.workspaces-names-label")
      description: I18n.tr("panels.umbriel.output-studio.workspaces-names-description")
    }

    Repeater {
      model: root.namesArray()
      delegate: RowLayout {
        id: nameRow
        required property var modelData
        required property int index
        Layout.fillWidth: true
        spacing: Style.marginS

        NTextInput {
          id: nameInput
          Layout.fillWidth: true
          label: ""
          description: ""
          placeholderText: I18n.tr("panels.umbriel.output-studio.workspaces-name-placeholder")
          Component.onCompleted: text = String(nameRow.modelData)
          onEditingFinished: {
            text = text.trim();
            if (!root.updateName(nameRow.index, text))
              text = String(nameRow.modelData);
          }
        }

        NIconButton {
          Layout.alignment: Qt.AlignVCenter
          icon: "trash"
          tooltipText: I18n.tr("panels.umbriel.output-studio.workspaces-remove")
          enabled: root.namesArray().length > 1
          onClicked: root.removeName(nameRow.index)
        }
      }
    }

    NTextInput {
      id: addNameInput
      Layout.fillWidth: true
      label: ""
      description: ""
      placeholderText: I18n.tr("panels.umbriel.output-studio.workspaces-name-placeholder")
      onAccepted: root.addName(text)
    }

    NButton {
      Layout.fillWidth: true
      outlined: true
      icon: "plus"
      text: I18n.tr("panels.umbriel.output-studio.workspaces-add")
      enabled: root.namesArray().length < 64
      onClicked: root.addName(addNameInput.text)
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
    Accessible.role: Accessible.AlertMessage
  }
}
