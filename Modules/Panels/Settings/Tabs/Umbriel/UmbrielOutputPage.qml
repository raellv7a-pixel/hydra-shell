pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import qs.Services.Hardware
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielOutputSchema.js" as OutputSchema

// Advanced native Umbriel output settings hosted as a Display internal tab.
// Geometry/mode/position/scale/transform remain owned by Monitor layout; this
// page edits the remaining 18 output.<name> options through Studio's draft.
ColumnLayout {
  id: root

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property var configuredOutputs: OutputSchema.isPlainObject(root.draft.output)
    ? root.draft.output : ({})
  readonly property var backendOutputs: CompositorService.backend
    ? (CompositorService.backend.outputs || []) : []
  readonly property var screens: Quickshell.screens || []
  readonly property var outputRows: OutputSchema.outputNames(
    root.configuredOutputs, root.backendOutputs, root.screens)
  readonly property var names: {
    const result = [];
    for (const row of root.outputRows)
      result.push(row.name);
    return result;
  }
  property string selectedOutput: ""
  property var colorOutputs: ({})

  readonly property var selectedConfig: {
    if (!root.selectedOutput || !root.configuredOutputs)
      return {};
    const table = root.configuredOutputs[root.selectedOutput];
    return OutputSchema.isPlainObject(table) ? table : {};
  }
  readonly property var selectedColor: root.selectedOutput && root.colorOutputs
    ? (root.colorOutputs[root.selectedOutput] || null) : null
  readonly property bool editable: root.store.loaded && !root.store.busy
  readonly property bool hasOverrides: root.selectedOutput !== "" &&
    root.configuredOutputs !== null && root.configuredOutputs !== undefined &&
    Object.prototype.hasOwnProperty.call(root.configuredOutputs, root.selectedOutput)
  readonly property var selectedAdvancedPaths: {
    const paths = [];
    if (!root.selectedOutput)
      return paths;
    for (const key of OutputSchema.ADVANCED_KEYS)
      paths.push(OutputSchema.outputPath(root.selectedOutput, key));
    return paths;
  }
  readonly property var ownershipPaths: {
    const paths = [];
    for (const name of root.names) {
      for (const key of OutputSchema.ADVANCED_KEYS)
        paths.push(OutputSchema.outputPath(name, key));
    }
    return paths;
  }
  readonly property var selectedOwners: {
    if (!root.selectedOutput || typeof root.store.ownersFor !== "function")
      return [];
    return root.store.ownersFor(root.selectedAdvancedPaths);
  }
  readonly property var selectedRuntime: root.runtimeFor(root.selectedOutput)
  readonly property var issueList: root.collectIssues()
  readonly property var supportList: OutputSchema.supportNotes(
    root.selectedOutput, root.selectedConfig, root.selectedRuntime, root.selectedColor)
  readonly property var outputModel: {
    const items = [];
    for (const row of root.outputRows)
      items.push({ key: row.name, name: root.outputOptionLabel(row) });
    return items;
  }
  readonly property string selectedStatusText: {
    if (!root.selectedOutput)
      return "";
    const runtime = root.selectedRuntime;
    let statusKey = "panels.display.output-status-configured";
    if (runtime && runtime.connected) {
      statusKey = runtime.enabled === false
        ? "panels.display.output-status-disabled"
        : "panels.display.output-status-connected";
    }
    return I18n.tr("panels.display.output-status-line", {
                     "name": root.selectedOutput,
                     "status": I18n.tr(statusKey)
                   });
  }
  readonly property string statusDisplayText: {
    const runtime = root.selectedRuntime;
    if (!runtime || !runtime.connected)
      return "";
    const parts = [];
    if (runtime.make)
      parts.push(String(runtime.make));
    if (runtime.model)
      parts.push(String(runtime.model));
    if (parts.length === 0)
      return "";
    return I18n.tr("panels.umbriel.output-studio.status-display", { "detail": parts.join(" · ") });
  }
  readonly property string statusModeText: {
    const runtime = root.selectedRuntime;
    if (!runtime || !runtime.connected || runtime.width <= 0 || runtime.height <= 0)
      return "";
    let detail = runtime.width + "×" + runtime.height;
    if (runtime.refresh > 0)
      detail += " @ " + (Math.round(runtime.refresh * 10) / 10) + " Hz";
    if (runtime.scale > 0)
      detail += " · " + I18n.tr("panels.umbriel.output-studio.status-scale", { "scale": String(runtime.scale) });
    return I18n.tr("panels.umbriel.output-studio.status-mode", { "detail": detail });
  }
  readonly property string statusAdaptiveSyncText: {
    const runtime = root.selectedRuntime;
    if (!runtime || !runtime.connected)
      return "";
    const state = typeof runtime.adaptiveSync === "boolean"
      ? (runtime.adaptiveSync
        ? I18n.tr("panels.umbriel.output-studio.state-on")
        : I18n.tr("panels.umbriel.output-studio.state-off"))
      : I18n.tr("panels.umbriel.output-studio.state-unavailable");
    return I18n.tr("panels.umbriel.output-studio.status-adaptive-sync", { "state": state });
  }
  readonly property string statusHdrText: {
    const runtime = root.selectedRuntime;
    if (!runtime || !runtime.connected)
      return "";
    const active = root.selectedColor && typeof root.selectedColor.hdrActive === "boolean"
      ? root.selectedColor.hdrActive : runtime.hdrActive;
    if (typeof active !== "boolean")
      return "";
    const state = active
      ? I18n.tr("panels.umbriel.output-studio.state-on")
      : I18n.tr("panels.umbriel.output-studio.state-off");
    return I18n.tr("panels.umbriel.output-studio.status-hdr-active", { "state": state });
  }

  Component.onCompleted: {
    root.ensureSelection();
    if (!root.store.loaded || !root.store.dirty)
      root.store.refresh();
    if (CompositorService.isUmbriel)
      root.refreshRuntime();
  }

  Component.onDestruction: {
    if (colorProcess.running)
      colorProcess.running = false;
  }

  onNamesChanged: root.ensureSelection()
  onSelectedOutputChanged: {
    if (root.selectedOutput !== "" && root.selectedOutput !== MonitorService.selectedOutputId)
      MonitorService.selectOutput(root.selectedOutput);
  }

  Connections {
    target: MonitorService
    function onSelectedOutputIdChanged() {
      const shared = MonitorService.selectedOutputId || "";
      if (shared !== "" && root.names.indexOf(shared) !== -1 && root.selectedOutput !== shared)
        root.selectedOutput = shared;
    }
  }

  function ensureSelection() {
    const available = root.names;
    if (available.length === 0) {
      root.selectedOutput = "";
      return;
    }
    const shared = MonitorService.selectedOutputId || "";
    if (shared !== "" && available.indexOf(shared) !== -1) {
      if (root.selectedOutput !== shared)
        root.selectedOutput = shared;
      return;
    }
    if (root.selectedOutput !== "" && available.indexOf(root.selectedOutput) !== -1) {
      if (root.selectedOutput !== shared)
        MonitorService.selectOutput(root.selectedOutput);
      return;
    }
    const next = available[0];
    root.selectedOutput = next;
    if (next !== "" && next !== shared)
      MonitorService.selectOutput(next);
  }

  function runtimeFor(name) {
    if (!name)
      return { connected: false, name: "" };
    for (const output of root.backendOutputs) {
      if (!output || output.name !== name)
        continue;
      return {
        connected: true,
        name: name,
        make: output.make || "",
        model: output.model || output.description || "",
        width: Number(output.width) || 0,
        height: Number(output.height) || 0,
        refresh: Number(output.refresh) || 0,
        scale: Number(output.scale) || 0,
        transform: output.transform,
        enabled: output.enabled !== false,
        adaptiveSync: output.adaptiveSync,
        hdrActive: output.hdrActive
      };
    }
    for (const screen of root.screens) {
      if (!screen || screen.name !== name)
        continue;
      return {
        connected: true,
        name: name,
        make: "",
        model: "",
        width: Number(screen.width) || 0,
        height: Number(screen.height) || 0,
        refresh: 0,
        scale: Number(screen.devicePixelRatio) || 1,
        transform: "normal",
        enabled: true,
        adaptiveSync: undefined,
        hdrActive: undefined
      };
    }
    return { connected: false, name: name };
  }

  function outputOptionLabel(row) {
    const runtime = root.runtimeFor(row.name);
    if (!runtime.connected)
      return I18n.tr("panels.umbriel.output-studio.output-configured", { "name": row.name });
    let text = row.name;
    if (runtime.width > 0 && runtime.height > 0) {
      const refresh = runtime.refresh > 0
        ? " @ " + (Math.round(runtime.refresh * 10) / 10) + " Hz" : "";
      text += " · " + runtime.width + "×" + runtime.height + refresh;
    }
    if (runtime.enabled === false)
      text += " (" + I18n.tr("panels.umbriel.output-studio.output-disabled") + ")";
    return text;
  }

  function collectIssues() {
    const result = [];
    if (!root.selectedOutput)
      return result;
    const fields = OutputSchema.descriptors(root.store.options || [], root.selectedOutput, OutputSchema.ADVANCED_KEYS);
    for (const field of fields) {
      const value = Schema.valueAt(root.selectedConfig, field.key);
      if (value === undefined)
        continue;
      const issue = field.key === "min_workspaces" && !OutputSchema.dynamicWorkspaces(root.selectedConfig.workspaces)
        ? { severity: "error" } : OutputSchema.fieldIssue(field, value);
      if (issue)
        result.push({ field: field, issue: issue });
    }
    return result;
  }

  function supportText(note) {
    if (!note)
      return "";
    const params = {};
    const source = note.params || ({});
    for (const key of Object.keys(source))
      params[key] = source[key];
    if (params.reason !== undefined && String(params.reason).trim() === "")
      params.reason = I18n.tr("panels.umbriel.output-studio.support-unknown-reason");
    return I18n.tr(note.key, params);
  }

  function resetOutput() {
    if (!root.selectedOutput || !root.editable)
      return;
    const name = root.selectedOutput;
    root.store.setOutput(name, "", undefined);
  }

  function refreshRuntime() {
    if (!CompositorService.isUmbriel || colorProcess.running)
      return;
    // MonitorService.fetchOutputs() would replace the user's staged layout.
    CompositorService.updateDisplayScales();
    root.colorOutputs = {};
    colorProcess.running = true;
  }

  Process {
    id: colorProcess
    command: ["umbriel", "color", "--json"]
    stdout: StdioCollector { id: colorStdout }
    stderr: StdioCollector {}
    onExited: code => {
      if (code === 0 && colorStdout.text)
        root.colorOutputs = OutputSchema.parseColorOutputs(colorStdout.text);
    }
  }

  Component {
    id: refreshStatusAction
    NIconButton {
      icon: "refresh"
      tooltipText: I18n.tr("panels.umbriel.output-studio.status-refresh")
      enabled: CompositorService.isUmbriel && !colorProcess.running
      onClicked: root.refreshRuntime()
    }
  }

  UmbrielStudioHeader {
    Layout.fillWidth: true
    store: root.store
    ownershipPaths: root.ownershipPaths
  }

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("panels.umbriel.output-studio.output-section-title")
    description: I18n.tr("panels.umbriel.output-studio.output-section-description")
    icon: "device-desktop"

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      NText {
        Layout.fillWidth: true
        visible: root.outputRows.length === 0
        text: I18n.tr("panels.umbriel.output-studio.no-outputs")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        Layout.fillWidth: true
        visible: root.outputRows.length === 0
        outlined: true
        icon: "refresh"
        text: I18n.tr("panels.umbriel.output-studio.refresh-outputs")
        enabled: CompositorService.isUmbriel && !colorProcess.running
        onClicked: root.refreshRuntime()
      }

      NComboBox {
        Layout.fillWidth: true
        visible: root.outputRows.length > 0
        label: I18n.tr("panels.umbriel.output-studio.output-label")
        description: I18n.tr("panels.umbriel.output-studio.output-description")
        minimumWidth: Math.round(220 * Style.uiScaleRatio)
        model: root.outputModel
        currentKey: root.selectedOutput
        onSelected: key => {
          root.selectedOutput = key;
          if (key !== "" && key !== MonitorService.selectedOutputId)
            MonitorService.selectOutput(key);
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.selectedStatusText !== ""
        text: root.selectedStatusText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.selectedOutput !== "" && root.selectedRuntime && !root.selectedRuntime.connected
        text: I18n.tr("panels.display.output-configured-note")
        color: HydraColor.mTertiary
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.AlertMessage
      }

      NText {
        Layout.fillWidth: true
        visible: root.selectedOwners.length > 0
        text: I18n.tr("panels.umbriel.output-studio.external-owned", {
                        "owners": root.selectedOwners.join(", ")
                      })
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.issueList.length > 0
        text: I18n.tr("panels.umbriel.output-studio.validation-summary", {
                        "count": String(root.issueList.length)
                      })
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.AlertMessage
      }

      NButton {
        Layout.fillWidth: true
        visible: root.selectedOutput !== ""
        outlined: true
        icon: "restore"
        text: I18n.tr("panels.umbriel.output-studio.reset-output")
        enabled: root.editable && root.hasOverrides
        onClicked: root.resetOutput()
      }

      NText {
        Layout.fillWidth: true
        visible: root.selectedOutput !== ""
        text: I18n.tr("panels.umbriel.output-studio.reset-output-description")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.store.dirty
        text: I18n.tr("panels.umbriel.output-studio.draft-note")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.selectedOutput !== ""
    title: I18n.tr("panels.umbriel.output-studio.status-title")
    description: I18n.tr("panels.umbriel.output-studio.status-description")
    icon: "activity"
    headerAction: refreshStatusAction

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        visible: root.statusDisplayText !== ""
        text: root.statusDisplayText
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.statusModeText !== ""
        text: root.statusModeText
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.statusAdaptiveSyncText !== ""
        text: root.statusAdaptiveSyncText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.statusHdrText !== ""
        text: root.statusHdrText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.selectedRuntime.connected && !colorProcess.running && !root.selectedColor
        text: I18n.tr("panels.umbriel.output-guidance.color-unavailable")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.supportList

        delegate: RowLayout {
          required property var modelData
          Layout.fillWidth: true
          spacing: Style.marginXS

          NIcon {
            Layout.alignment: Qt.AlignTop
            icon: modelData.tone === "warning" ? "alert-triangle" : "info-circle"
            color: modelData.tone === "warning" ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
          }

          NText {
            Layout.fillWidth: true
            text: root.supportText(modelData)
            color: modelData.tone === "warning" ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            Accessible.role: modelData.tone === "warning" ? Accessible.AlertMessage : Accessible.StaticText
          }
        }
      }
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.selectedOutput !== ""
    title: I18n.tr("panels.umbriel.output-studio.section-behavior")
    description: I18n.tr("panels.umbriel.output-studio.section-behavior-description")
    icon: "adjustments"

    UmbrielOutputFields {
      Layout.fillWidth: true
      outputName: root.selectedOutput
      values: root.selectedConfig
      keys: ["direct_scanout", "focus_at_startup", "cyclic_workspaces", "tearing"]
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.selectedOutput !== ""
    title: I18n.tr("panels.umbriel.output-studio.section-color")
    description: I18n.tr("panels.umbriel.output-studio.section-color-description")
    icon: "palette"

    UmbrielOutputFields {
      Layout.fillWidth: true
      outputName: root.selectedOutput
      values: root.selectedConfig
      keys: ["hdr", "bit_depth", "color_profile", "sdr_gamut", "sdr_transfer", "sdr_white"]
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.selectedOutput !== ""
    title: I18n.tr("panels.umbriel.output-studio.section-effects")
    description: I18n.tr("panels.umbriel.output-studio.section-effects-description")
    icon: "sparkles"

    UmbrielOutputFields {
      Layout.fillWidth: true
      outputName: root.selectedOutput
      values: root.selectedConfig
      keys: ["vrr", "screen_effect", "screen_cast_effect"]
    }
  }

  NSettingsSection {
    Layout.fillWidth: true
    visible: root.selectedOutput !== ""
    title: I18n.tr("panels.umbriel.output-studio.section-layout")
    description: I18n.tr("panels.umbriel.output-studio.section-layout-description")
    icon: "layout-grid"


    UmbrielOutputFields {
      Layout.fillWidth: true
      outputName: root.selectedOutput
      values: root.selectedConfig
      keys: ["layout.mode", "layout.scrolling.default_extent_fraction", "workspaces",
             "min_workspaces", "workspace_axis"]
    }
  }
}
