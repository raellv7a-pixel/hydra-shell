pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielGeneralLogic.js" as Logic

// Guided editor for string-array options such as autostart commands, DRM
// device paths, and ignored PCI addresses. Empty defaults stay sparse.
ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property string format: "text"
  property string placeholder: ""
  property string emptyText: ""
  property string addText: ""
  property var explicitValue
  property bool hasValue: false
  property var fallback
  property bool owned: false
  property string owner: ""
  property bool editable: true

  signal edited(var value)

  readonly property bool ready: root.editable && !root.owned
  readonly property bool wide: root.width >= Math.round(360 * Style.uiScaleRatio)
  readonly property string ownerText: root.owned
    ? (root.owner !== "" ? I18n.tr("panels.umbriel.general.owned-by", { "owner": root.owner })
                         : I18n.tr("studioFields.ui.externallyManaged"))
    : ""

  property var items: []
  property string lastValueKey: ""
  property string errorText: ""

  readonly property string valueKey: root.signatureFor(root.hasValue ? root.explicitValue : root.fallback)

  Layout.fillWidth: true
  spacing: Style.marginM

  Component.onCompleted: {
    root.lastValueKey = root.valueKey;
    root.syncFromField(true);
  }
  onValueKeyChanged: root.syncFromField(false)

  function signatureFor(value) {
    return JSON.stringify(Schema.toArray(value).map(item => String(item)));
  }

  function syncFromField(force) {
    const next = Schema.toArray(root.hasValue ? root.explicitValue : root.fallback).map(item => String(item));
    const key = JSON.stringify(next);
    if (!force && key === root.lastValueKey)
      return;
    root.lastValueKey = key;
    if (key !== JSON.stringify(root.items)) {
      root.items = next;
      root.errorText = "";
    }
  }

  function emitItems(next) {
    root.items = next;
    root.lastValueKey = JSON.stringify(next);
    root.errorText = "";
    const fallbackItems = Schema.toArray(root.fallback).map(item => String(item));
    root.edited(next.length === 0 && fallbackItems.length === 0 ? undefined : next);
  }

  function errorMessage(reason) {
    if (reason === "control")
      return I18n.tr("panels.umbriel.general.error-control");
    if (reason === "path")
      return I18n.tr("panels.umbriel.general.error-path");
    if (reason === "pci")
      return I18n.tr("panels.umbriel.general.error-pci");
    if (reason === "duplicate")
      return I18n.tr("panels.umbriel.general.error-duplicate");
    return I18n.tr("panels.umbriel.general.error-empty");
  }

  function updateItem(index, raw) {
    const result = Logic.validateEntry(root.format, raw);
    if (!result.ok) {
      root.errorText = root.errorMessage(result.reason);
      return false;
    }
    const list = root.items.slice();
    const others = list.filter((_, position) => position !== index);
    if (Logic.isDuplicate(root.format, others, result.value)) {
      root.errorText = root.errorMessage("duplicate");
      return false;
    }
    if (String(list[index]) === result.value) {
      root.errorText = "";
      return true;
    }
    list[index] = result.value;
    root.emitItems(list);
    return true;
  }

  function appendItem(raw) {
    const result = Logic.validateEntry(root.format, raw);
    if (!result.ok) {
      root.errorText = root.errorMessage(result.reason);
      return false;
    }
    const list = root.items.slice();
    if (Logic.isDuplicate(root.format, list, result.value)) {
      root.errorText = root.errorMessage("duplicate");
      return false;
    }
    list.push(result.value);
    root.emitItems(list);
    return true;
  }

  function removeItem(index) {
    if (!root.ready)
      return;
    const list = root.items.slice();
    if (index < 0 || index >= list.length)
      return;
    list.splice(index, 1);
    root.emitItems(list);
  }

  function reset() {
    if (!root.ready)
      return;
    root.errorText = "";
    root.edited(undefined);
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NLabel {
      Layout.fillWidth: true
      label: root.label
      description: root.description
    }

    NIconButton {
      visible: root.hasValue
      Layout.alignment: Qt.AlignTop
      baseSize: Style.baseWidgetSize * 0.8
      icon: "restore"
      tooltipText: I18n.tr("studioFields.ui.restoreDefault")
      enabled: root.ready
      onClicked: root.reset()
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.owned && root.ownerText !== ""
    text: root.ownerText
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: !root.owned && root.items.length === 0 && root.emptyText !== ""
    text: root.emptyText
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
        id: itemRow
        required property var modelData
        required property int index
        readonly property bool rowReady: root.ready

        Layout.fillWidth: true
        columns: root.wide ? 2 : 1
        columnSpacing: Style.marginS
        rowSpacing: Style.marginS

        NTextInput {
          id: itemInput
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          enabled: itemRow.rowReady
          label: ""
          description: ""
          placeholderText: root.placeholder
          fontFamily: Settings.data.ui.fontFixed
          inputMethodHints: Qt.ImhNone
          Component.onCompleted: {
            text = String(itemRow.modelData);
            inputItem.Accessible.name = root.label + " " + String(itemRow.index + 1);
          }
          onEditingFinished: {
            const original = String(itemRow.modelData);
            const normalized = Logic.trimmed(text);
            text = normalized;
            if (!root.updateItem(itemRow.index, normalized))
              text = original;
          }
        }

        NIconButton {
          Layout.alignment: root.wide ? Qt.AlignVCenter : Qt.AlignRight
          icon: "trash"
          tooltipText: I18n.tr("studioFields.ui.removeItem")
          enabled: itemRow.rowReady
          onClicked: root.removeItem(itemRow.index)
        }
      }
    }
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.wide ? 2 : 1
    columnSpacing: Style.marginS
    rowSpacing: Style.marginS
    enabled: root.ready

    NTextInput {
      id: newItemInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      label: ""
      description: ""
      placeholderText: root.placeholder
      fontFamily: Settings.data.ui.fontFixed
      inputMethodHints: Qt.ImhNone
      onAccepted: {
        if (root.appendItem(text)) {
          text = "";
          if (inputItem)
            inputItem.forceActiveFocus();
        }
      }
      Component.onCompleted: inputItem.Accessible.name = root.addText
    }

    NButton {
      text: root.addText
      icon: "plus"
      outlined: true
      Layout.fillWidth: !root.wide
      Layout.alignment: root.wide ? Qt.AlignVCenter : Qt.AlignRight
      enabled: root.ready && newItemInput.text.trim() !== ""
      onClicked: {
        if (root.appendItem(newItemInput.text)) {
          newItemInput.text = "";
          if (newItemInput.inputItem)
            newItemInput.inputItem.forceActiveFocus();
        }
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: !root.owned && root.errorText !== ""
    text: root.errorText
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }
}
