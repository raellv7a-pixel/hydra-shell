pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielGeneralLogic.js" as Logic

// Key/value editor for the dynamic environment.<name> map. Each entry is
// written through the Studio draft API; empty maps stay absent from the draft.
ColumnLayout {
  id: root

  property string path: "environment"
  property string label: ""
  property string description: ""
  property bool editable: true

  readonly property var store: UmbrielStudioStore
  readonly property bool ready: root.editable && root.store.loaded && !root.store.busy
  readonly property bool wide: root.width >= Math.round(420 * Style.uiScaleRatio)
  readonly property var table: {
    const value = Schema.valueAt(root.store.draft || ({}), root.path);
    return Logic.isPlainObject(value) ? value : ({});
  }
  readonly property string valueKey: Logic.environmentSignature(Logic.environmentEntries(root.table))

  property var items: []
  property string lastValueKey: ""
  property string errorText: ""

  Layout.fillWidth: true
  spacing: Style.marginM

  Component.onCompleted: {
    root.lastValueKey = root.valueKey;
    root.syncFromStore(true);
  }
  onValueKeyChanged: root.syncFromStore(false)

  function currentTable() {
    const value = Schema.valueAt(root.store.draft || ({}), root.path);
    return Logic.isPlainObject(value) ? value : ({});
  }

  function copyTable(source) {
    const out = Object.create(null);
    if (!Logic.isPlainObject(source))
      return out;
    for (const key of Object.keys(source))
      out[key] = source[key];
    return out;
  }

  function tableHas(key, expected) {
    const table = root.currentTable();
    if (!Object.prototype.hasOwnProperty.call(table, key))
      return false;
    if (arguments.length < 2)
      return true;
    return String(table[key]) === String(expected);
  }

  function valueFor(key) {
    const table = root.currentTable();
    if (!Object.prototype.hasOwnProperty.call(table, key))
      return "";
    const value = table[key];
    return value === undefined || value === null ? "" : String(value);
  }

  function syncFromStore(force) {
    const next = Logic.environmentEntries(root.table);
    const key = Logic.environmentSignature(next);
    if (!force && key === root.lastValueKey)
      return;
    root.lastValueKey = key;
    if (key !== JSON.stringify(root.items))
      root.items = next;
  }

  function remember(nextTable) {
    const next = Logic.environmentEntries(nextTable);
    root.lastValueKey = Logic.environmentSignature(next);
    if (Logic.environmentKeys(next) !== Logic.environmentKeys(root.items))
      root.items = next;
  }

  function ownedMessage(owner) {
    if (owner !== "")
      return I18n.tr("panels.umbriel.general.owned-by", { "owner": owner });
    return I18n.tr("studioFields.ui.externallyManaged");
  }

  function nameMessage(reason) {
    if (reason === "env-empty")
      return I18n.tr("panels.umbriel.general.error-env-empty");
    return I18n.tr("panels.umbriel.general.error-env-name");
  }

  function isValidExistingName(name) {
    const text = String(name === undefined || name === null ? "" : name);
    const result = Logic.validateEnvironmentName(text);
    return result.ok && result.value === text;
  }

  function conflictOwner(targetPath) {
    const store = root.store;
    if (!store)
      return "";
    if (typeof store.isOwned === "function" && store.isOwned(targetPath)) {
      const label = typeof store.ownerOf === "function" ? store.ownerOf(targetPath) : "";
      return label || I18n.tr("studioFields.ui.externallyManaged");
    }
    return "";
  }

  function fail(text) {
    root.errorText = String(text || "");
  }

  function commitValue(index, raw) {
    const item = root.items[index];
    if (!item || !root.ready)
      return false;
    const key = String(item.key ?? "");
    const owner = root.conflictOwner(root.path + "." + key);
    if (owner !== "") {
      root.fail(root.ownedMessage(owner));
      return false;
    }
    const value = String(raw === undefined || raw === null ? "" : raw);
    if (Logic.hasControl(value)) {
      root.fail(I18n.tr("panels.umbriel.general.error-control"));
      return false;
    }
    const before = root.currentTable();
    const currentValue = before[key] === undefined ? "" : String(before[key]);
    root.errorText = "";
    if (value === currentValue)
      return true;
    const nextTable = root.copyTable(before);
    nextTable[key] = value;
    root.store.set(root.path + "." + key, value);
    if (!root.tableHas(key, value)) {
      root.fail(root.store.error || I18n.tr("panels.umbriel.general.error-generic"));
      root.syncFromStore(true);
      return false;
    }
    root.remember(nextTable);
    return true;
  }

  function commitKey(index, raw) {
    const item = root.items[index];
    if (!item || !root.ready)
      return null;
    const oldKey = String(item.key ?? "");
    const owner = root.conflictOwner(root.path + "." + oldKey);
    if (owner !== "") {
      root.fail(root.ownedMessage(owner));
      return null;
    }
    const result = Logic.validateEnvironmentName(raw);
    if (!result.ok) {
      root.fail(root.nameMessage(result.reason));
      return null;
    }
    const newKey = result.value;
    if (newKey === oldKey) {
      root.errorText = "";
      return newKey;
    }
    for (let i = 0; i < root.items.length; ++i) {
      if (i !== index && String(root.items[i].key ?? "") === newKey) {
        root.fail(I18n.tr("panels.umbriel.general.error-env-duplicate"));
        return null;
      }
    }
    const targetOwner = root.conflictOwner(root.path + "." + newKey);
    if (targetOwner !== "") {
      root.fail(root.ownedMessage(targetOwner));
      return null;
    }
    const before = root.currentTable();
    const currentValue = before[oldKey] === undefined ? String(item.value ?? "") : String(before[oldKey]);
    const nextTable = root.copyTable(before);
    delete nextTable[oldKey];
    nextTable[newKey] = currentValue;
    root.errorText = "";
    if (oldKey === "") {
      root.store.set(root.path, nextTable);
    } else {
      root.store.set(root.path + "." + newKey, currentValue);
      if (!root.tableHas(newKey, currentValue)) {
        root.fail(root.store.error || I18n.tr("panels.umbriel.general.error-generic"));
        return null;
      }
      root.store.set(root.path + "." + oldKey, undefined);
    }
    if (root.tableHas(oldKey) || !root.tableHas(newKey, currentValue)) {
      root.fail(root.store.error || I18n.tr("panels.umbriel.general.error-generic"));
      root.syncFromStore(true);
      return null;
    }
    root.remember(nextTable);
    return newKey;
  }

  function addEntry() {
    if (!root.ready)
      return false;
    const nameResult = Logic.validateEnvironmentName(newNameInput.text);
    if (!nameResult.ok) {
      root.fail(root.nameMessage(nameResult.reason));
      return false;
    }
    const name = nameResult.value;
    const value = String(newValueInput.text ?? "");
    if (Logic.hasControl(value)) {
      root.fail(I18n.tr("panels.umbriel.general.error-control"));
      return false;
    }
    const before = root.currentTable();
    if (Object.prototype.hasOwnProperty.call(before, name)) {
      root.fail(I18n.tr("panels.umbriel.general.error-env-duplicate"));
      return false;
    }
    const owner = root.conflictOwner(root.path + "." + name);
    if (owner !== "") {
      root.fail(root.ownedMessage(owner));
      return false;
    }
    root.errorText = "";
    const nextTable = root.copyTable(before);
    nextTable[name] = value;
    root.store.set(root.path + "." + name, value);
    if (!root.tableHas(name, value)) {
      root.fail(root.store.error || I18n.tr("panels.umbriel.general.error-generic"));
      return false;
    }
    root.remember(nextTable);
    newNameInput.text = "";
    newValueInput.text = "";
    if (newNameInput.inputItem)
      newNameInput.inputItem.forceActiveFocus();
    return true;
  }

  function removeEntry(index) {
    if (!root.ready)
      return;
    const item = root.items[index];
    if (!item)
      return;
    const key = String(item.key ?? "");
    const owner = root.conflictOwner(root.path + "." + key);
    if (owner !== "") {
      root.fail(root.ownedMessage(owner));
      return;
    }
    const before = root.currentTable();
    if (!Object.prototype.hasOwnProperty.call(before, key))
      return;
    const nextTable = root.copyTable(before);
    delete nextTable[key];
    root.errorText = "";
    root.store.set(root.path + "." + key, undefined);
    if (key === "" && root.tableHas(key)) {
      root.store.set(root.path, Object.keys(nextTable).length > 0 ? nextTable : undefined);
    }
    if (root.tableHas(key)) {
      root.fail(root.store.error || I18n.tr("panels.umbriel.general.error-generic"));
      root.syncFromStore(true);
      return;
    }
    root.remember(nextTable);
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.label !== "" || root.description !== ""

    NLabel {
      Layout.fillWidth: true
      label: root.label
      description: root.description
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.items.length === 0
    text: I18n.tr("panels.umbriel.general.env-empty")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.items.length > 0

    Repeater {
      model: root.items
      delegate: GridLayout {
        id: envRow
        required property var modelData
        required property int index
        readonly property string rowKey: String(modelData.key ?? "")
        readonly property string rowOwner: root.conflictOwner(root.path + "." + envRow.rowKey)
        readonly property bool rowReady: root.ready && envRow.rowOwner === ""
        readonly property bool rowKeyValid: root.isValidExistingName(envRow.rowKey)

        Layout.fillWidth: true
        columns: root.wide ? 3 : 1
        columnSpacing: Style.marginS
        rowSpacing: Style.marginS

        NTextInput {
          id: keyInput
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          Layout.preferredWidth: root.wide ? Math.round(160 * Style.uiScaleRatio) : -1
          enabled: envRow.rowReady
          label: ""
          description: ""
          placeholderText: I18n.tr("panels.umbriel.general.env-key-placeholder")
          fontFamily: Settings.data.ui.fontFixed
          inputMethodHints: Qt.ImhNoPredictiveText
          Component.onCompleted: {
            text = envRow.rowKey;
            inputItem.Accessible.name = I18n.tr("panels.umbriel.general.env-key-accessible", { "name": envRow.rowKey });
          }
          onEditingFinished: {
            const normalized = Logic.trimmed(text);
            text = normalized;
            if (root.commitKey(envRow.index, normalized) === null)
              text = envRow.rowKey;
          }
        }

        NTextInput {
          id: valueInput
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          enabled: envRow.rowReady
          label: ""
          description: ""
          placeholderText: I18n.tr("panels.umbriel.general.env-value-placeholder")
          fontFamily: Settings.data.ui.fontFixed
          inputMethodHints: Qt.ImhNone
          Component.onCompleted: {
            text = String(envRow.modelData.value ?? "");
            inputItem.Accessible.name = I18n.tr("panels.umbriel.general.env-value-accessible", { "name": envRow.rowKey });
          }
          onEditingFinished: {
            if (!root.commitValue(envRow.index, text))
              text = root.valueFor(envRow.rowKey);
          }
        }

        NIconButton {
          Layout.alignment: root.wide ? Qt.AlignVCenter : Qt.AlignRight
          icon: "trash"
          tooltipText: I18n.tr("studioFields.ui.removeItem")
          enabled: envRow.rowReady
          onClicked: root.removeEntry(envRow.index)
        }

        NText {
          Layout.columnSpan: root.wide ? 3 : 1
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: envRow.rowOwner !== ""
          text: root.ownedMessage(envRow.rowOwner)
          color: HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.columnSpan: root.wide ? 3 : 1
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: envRow.rowOwner === "" && !envRow.rowKeyValid
          text: I18n.tr("panels.umbriel.general.env-invalid-name")
          color: HydraColor.mError
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.wide ? 3 : 1
    columnSpacing: Style.marginS
    rowSpacing: Style.marginS
    enabled: root.ready

    NTextInput {
      id: newNameInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.preferredWidth: root.wide ? Math.round(160 * Style.uiScaleRatio) : -1
      label: ""
      description: ""
      placeholderText: I18n.tr("panels.umbriel.general.env-key-placeholder")
      fontFamily: Settings.data.ui.fontFixed
      inputMethodHints: Qt.ImhNoPredictiveText
      Component.onCompleted: inputItem.Accessible.name = I18n.tr("panels.umbriel.general.env-add-name-accessible")
      onAccepted: root.addEntry()
    }

    NTextInput {
      id: newValueInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      label: ""
      description: ""
      placeholderText: I18n.tr("panels.umbriel.general.env-value-placeholder")
      fontFamily: Settings.data.ui.fontFixed
      inputMethodHints: Qt.ImhNone
      Component.onCompleted: inputItem.Accessible.name = I18n.tr("panels.umbriel.general.env-add-value-accessible")
      onAccepted: root.addEntry()
    }

    NButton {
      text: I18n.tr("panels.umbriel.general.env-add")
      icon: "plus"
      outlined: true
      Layout.fillWidth: !root.wide
      Layout.alignment: root.wide ? Qt.AlignVCenter : Qt.AlignRight
      enabled: root.ready && newNameInput.text.trim() !== ""
      onClicked: root.addEntry()
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.errorText !== ""
    text: root.errorText
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }
}
