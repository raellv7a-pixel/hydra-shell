import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Services.Hardware
import qs.Widgets

// Monitor selector shared by layout/workspace and window-rule builders.
ColumnLayout {
  id: root

  property string value: ""
  property string label: ""
  property string description: ""
  property bool allowEmpty: true
  property string emptyLabel: I18n.tr("studioRules.output-picker-auto")
  signal picked(string name)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var options: {
    const rows = [];
    const seen = {};
    if (root.allowEmpty) {
      rows.push({
        key: "",
        name: root.emptyLabel
      });
      seen[""] = true;
    }
    const connected = CompositorService.backend ? (CompositorService.backend.outputs || []) : [];
    for (const output of connected) {
      const name = String(output && output.name ? output.name : "");
      if (!name || seen[name])
        continue;
      seen[name] = true;
      let text = name;
      if (output.width && output.height) {
        const refresh = output.refresh ? " @ " + (Math.round(output.refresh * 10) / 10) + " Hz" : "";
        text += " · " + output.width + "×" + output.height + refresh;
      }
      if (output.enabled === false)
        text += " (" + I18n.tr("studioRules.output-picker-disabled") + ")";
      if (name === MonitorService.selectedOutputId)
        text += " · " + I18n.tr("panels.display.overview-selected-badge");
      rows.push({
        key: name,
        name: text
      });
    }
    for (const screen of (Quickshell.screens || [])) {
      const name = String(screen && screen.name ? screen.name : "");
      if (!name || seen[name])
        continue;
      seen[name] = true;
      rows.push({
        key: name,
        name: name
      });
    }
    const draftOutput = UmbrielStudioStore.draft ? UmbrielStudioStore.draft.output : null;
    if (draftOutput && typeof draftOutput === "object" && !Array.isArray(draftOutput)) {
      for (const name of Object.keys(draftOutput)) {
        if (!name || seen[name])
          continue;
        seen[name] = true;
        rows.push({
          key: name,
          name: name + " (" + I18n.tr("studioRules.output-picker-configured") + ")"
        });
      }
    }
    if (root.value && !seen[root.value])
      rows.push({
        key: root.value,
        name: root.value
      });
    return rows;
  }

  NComboBox {
    Layout.fillWidth: true
    minimumWidth: 160
    label: root.label
    description: root.description
    model: root.options
    currentKey: root.value
    placeholder: root.emptyLabel
    onSelected: key => {
      root.picked(key);
      if (key !== "" && key !== MonitorService.selectedOutputId)
        MonitorService.selectOutput(key);
    }
  }
}
