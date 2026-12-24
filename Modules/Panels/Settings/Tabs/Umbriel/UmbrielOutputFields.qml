pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielOutputSchema.js" as OutputSchema

ColumnLayout {
  id: root

  property string outputName: ""
  property var values: ({})
  property var keys: []

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property var optionsList: store.options || []
  readonly property var fields: OutputSchema.descriptors(root.optionsList, root.outputName, root.keys)

  Layout.fillWidth: true
  spacing: Style.marginL

  function valueFor(key) {
    return Schema.valueAt(root.values || ({}), key);
  }

  function hasValueFor(key) {
    const found = Schema.ownValue(root.values || ({}), key);
    return found.present && found.value !== undefined;
  }

  function fallbackFor(descriptor) {
    if (descriptor.default !== undefined) {
      return Schema.isList(descriptor.default)
        ? Schema.toArray(descriptor.default) : descriptor.default;
    }
    return Schema.inheritedValue(descriptor, root.draft, root.optionsList);
  }

  function ownedFor(descriptor) {
    if (!descriptor || !root.outputName)
      return false;
    const concrete = OutputSchema.outputPath(root.outputName, descriptor.key);
    let current = concrete;
    while (current !== "") {
      if (typeof root.store.isOwned === "function" && root.store.isOwned(current))
        return true;
      const dot = current.lastIndexOf(".");
      if (dot < 0)
        break;
      current = current.slice(0, dot);
    }
    return false;
  }

  function applyEdit(descriptor, value) {
    if (!descriptor || !root.outputName)
      return;
    root.store.setOutput(root.outputName, descriptor.key, value);
  }

  Repeater {
    model: root.fields

    delegate: UmbrielOutputField {
      required property var modelData
      Layout.fillWidth: true
      descriptor: modelData
      outputName: root.outputName
      outputValues: root.values
      explicitValue: root.valueFor(modelData.key)
      hasValue: root.hasValueFor(modelData.key)
      fallback: root.fallbackFor(modelData)
      owned: root.ownedFor(modelData)
      dynamicOnly: modelData.key === "min_workspaces" && !OutputSchema.dynamicWorkspaces(root.values.workspaces)
      editable: root.store.loaded && !root.store.busy
      onEdited: value => root.applyEdit(modelData, value)
    }
  }
}
