pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns

// Guided behavior and destination controls for a window rule. The editor
// shows one `section` at a time (behavior or destination); the same functions
// also work when both sections are shown together.
ColumnLayout {
  id: root

  property var rule: ({})
  property string section: "all"
  signal changed(var updatedRule)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginM

  readonly property bool showBehavior: root.section === "all" || root.section === "behavior"
  readonly property bool showDestination: root.section === "all" || root.section === "destination"
  readonly property var draft: UmbrielStudioStore.draft ? UmbrielStudioStore.draft : ({})
  readonly property bool centerPreset: rule.default_floating === true &&
                                       rule.default_position !== null && typeof rule.default_position === "object" &&
                                       rule.default_position.anchor === "center" &&
                                       rule.default_position.x === 0 && rule.default_position.y === 0
  readonly property bool hasOpacity: typeof rule.opacity === "number"
  readonly property bool hasSavedPosition: rule.default_position !== null && typeof rule.default_position === "object" &&
                                           Object.keys(rule.default_position || {}).length > 0
  readonly property string workspaceKey: {
    const value = root.rule ? root.rule.default_workspace : undefined;
    if (value === undefined || value === null || value === "")
      return "__none__";
    if (typeof value === "number")
      return "pos:" + value;
    return "name:" + String(value);
  }
  readonly property var workspaceOptions: {
    const rows = [{
      key: "__none__",
      name: I18n.tr("studioRules.rule-action-workspace-none")
    }];
    const seen = {
      "__none__": true
    };
    const list = root.draft && Array.isArray(root.draft.workspace) ? root.draft.workspace : [];
    const positions = [];
    for (const entry of list) {
      if (!entry || typeof entry !== "object")
        continue;
      if (typeof entry.name === "string" && entry.name.trim() !== "") {
        const key = "name:" + entry.name;
        if (!seen[key]) {
          seen[key] = true;
          rows.push({
            key: key,
            name: I18n.tr("studioRules.rule-action-workspace-named", {
                            "name": entry.name
                          })
          });
        }
      }
      if (typeof entry.index === "number" && entry.index >= 1 && entry.index <= 64 && positions.indexOf(entry.index) === -1)
        positions.push(entry.index);
    }
    for (let position = 1; position <= 9; position++) {
      if (positions.indexOf(position) === -1)
        positions.push(position);
    }
    if (typeof root.rule.default_workspace === "number" && root.rule.default_workspace > 9 && root.rule.default_workspace <= 64 && positions.indexOf(root.rule.default_workspace) === -1)
      positions.push(root.rule.default_workspace);
    positions.sort((a, b) => a - b);
    for (const position of positions) {
      const key = "pos:" + position;
      if (!seen[key]) {
        seen[key] = true;
        rows.push({
          key: key,
          name: I18n.tr("studioRules.rule-action-workspace-position", {
                          "position": String(position)
                        })
        });
      }
    }
    if (!seen[root.workspaceKey]) {
      rows.push({
        key: root.workspaceKey,
        name: I18n.tr("studioRules.rule-action-workspace-custom", {
                        "value": String(root.rule.default_workspace)
                      })
      });
    }
    return rows;
  }
  readonly property string scratchpadKey: typeof root.rule.default_scratchpad === "string" && root.rule.default_scratchpad !== "" ? root.rule.default_scratchpad : "__none__"
  readonly property bool scratchpadActive: root.scratchpadKey !== "__none__"
  readonly property bool workspaceHidden: root.scratchpadActive && root.workspaceKey !== "__none__"
  readonly property var scratchpadOptions: {
    const rows = [{
      key: "__none__",
      name: I18n.tr("studioRules.rule-action-scratchpad-none")
    }];
    const seen = {
      "__none__": true
    };
    const names = Patterns.scratchpadNames(root.draft);
    const pads = names.slice();
    if (pads.length === 0)
      pads.push("default");
    for (const name of pads) {
      if (!name || seen[name])
        continue;
      seen[name] = true;
      rows.push({
        key: name,
        name: I18n.tr("studioRules.rule-action-scratchpad-named", {
                        "name": name
                      })
      });
    }
    if (root.scratchpadKey !== "__none__" && !seen[root.scratchpadKey]) {
      rows.push({
        key: root.scratchpadKey,
        name: I18n.tr("studioRules.rule-action-scratchpad-named", {
                        "name": root.scratchpadKey
                      })
      });
    }
    return rows;
  }

  function apply(key, value) {
    let next = Studio.updated(root.rule, key, value);
    root.changed(Patterns.pruneTables(next));
  }

  function setWorkspace(key) {
    if (key === "__none__") {
      root.apply("default_workspace", undefined);
      return;
    }
    if (key.startsWith("pos:")) {
      root.apply("default_workspace", Number(key.slice(4)));
      return;
    }
    if (key.startsWith("name:"))
      root.apply("default_workspace", key.slice(5));
  }

  function setScratchpad(key) {
    root.apply("default_scratchpad", key === "__none__" ? undefined : key);
  }

  function applyOpeningPreset(key) {
    const next = Object.assign({}, root.rule);
    delete next.default_floating;
    delete next.default_maximize;
    delete next.default_fullscreen;
    next[key] = true;
    if (key === "default_floating")
      next.default_position = {
        "x": 0,
        "y": 0,
        "anchor": "center"
      };
    root.changed(next);
  }

  ColumnLayout {
    visible: root.showBehavior
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-stage-behavior-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-actions-presets-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-actions-presets-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        icon: "window"
        text: I18n.tr("studioRules.rule-preset-floating-center")
        backgroundColor: root.centerPreset ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
        textColor: root.centerPreset ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        hoverColor: root.centerPreset ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest
        textHoverColor: root.centerPreset ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        onClicked: root.applyOpeningPreset("default_floating")
      }
      NButton {
        icon: "window-maximize"
        text: I18n.tr("studioRules.rule-preset-maximize")
        backgroundColor: root.rule.default_maximize === true ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
        textColor: root.rule.default_maximize === true ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        hoverColor: root.rule.default_maximize === true ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest
        textHoverColor: root.rule.default_maximize === true ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        onClicked: root.applyOpeningPreset("default_maximize")
      }
      NButton {
        icon: "maximize"
        text: I18n.tr("studioRules.rule-preset-fullscreen")
        backgroundColor: root.rule.default_fullscreen === true ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
        textColor: root.rule.default_fullscreen === true ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        hoverColor: root.rule.default_fullscreen === true ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest
        textHoverColor: root.rule.default_fullscreen === true ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        onClicked: root.applyOpeningPreset("default_fullscreen")
      }
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-actions-on-open-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-actions-on-open-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioRules.rule-action-floating")
      description: I18n.tr("studioRules.rule-action-floating-description")
      checked: root.rule.default_floating === true
      onToggled: checked => root.apply("default_floating", checked ? true : undefined)
    }

    NToggle {
      Layout.fillWidth: true
      visible: root.rule.default_fullscreen !== true || root.rule.default_maximize === true
      label: I18n.tr("studioRules.rule-action-maximize")
      description: I18n.tr("studioRules.rule-action-maximize-description")
      checked: root.rule.default_maximize === true
      onToggled: checked => root.apply("default_maximize", checked ? true : undefined)
    }

    NToggle {
      Layout.fillWidth: true
      visible: root.rule.default_maximize !== true || root.rule.default_fullscreen === true
      label: I18n.tr("studioRules.rule-action-fullscreen")
      description: I18n.tr("studioRules.rule-action-fullscreen-description")
      checked: root.rule.default_fullscreen === true
      onToggled: checked => root.apply("default_fullscreen", checked ? true : undefined)
    }

    NText {
      Layout.fillWidth: true
      visible: root.hasSavedPosition && root.rule.default_floating !== true
      text: I18n.tr("studioRules.rule-behavior-position-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-actions-live-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-actions-live-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioRules.rule-action-opacity-toggle")
      description: I18n.tr("studioRules.rule-action-opacity-toggle-description")
      checked: root.hasOpacity
      onToggled: checked => root.apply("opacity", checked ? 0.9 : undefined)
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: root.hasOpacity
      label: I18n.tr("studioRules.rule-action-opacity-label")
      description: I18n.tr("studioRules.rule-action-opacity-description")
      from: 0
      to: 1
      stepSize: 0.01
      value: root.hasOpacity ? root.rule.opacity : 1
      text: Math.round(value * 100) + "%"
      onMoved: value => root.apply("opacity", Math.round(value * 100) / 100)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioRules.rule-action-blur")
      description: I18n.tr("studioRules.rule-action-blur-description")
      checked: root.rule.blur === true
      onToggled: checked => root.apply("blur", checked ? true : undefined)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioRules.rule-action-block-capture")
      description: I18n.tr("studioRules.rule-action-block-capture-description")
      checked: root.rule.block_capture === true
      onToggled: checked => root.apply("block_capture", checked ? true : undefined)
    }
  }

  ColumnLayout {
    visible: root.showDestination
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-stage-destination-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.rule-destination-title")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielOutputPicker {
      label: I18n.tr("studioRules.rule-action-output-label")
      description: I18n.tr("studioRules.rule-action-output-description")
      value: typeof root.rule.default_output === "string" ? root.rule.default_output : ""
      onPicked: name => root.apply("default_output", name === "" ? undefined : name)
    }

    NComboBox {
      Layout.fillWidth: true
      visible: !root.workspaceHidden
      label: I18n.tr("studioRules.rule-action-workspace-label")
      description: I18n.tr("studioRules.rule-action-workspace-description")
      model: root.workspaceOptions
      currentKey: root.workspaceKey
      onSelected: key => root.setWorkspace(key)
    }

    NText {
      Layout.fillWidth: true
      visible: root.workspaceHidden
      text: I18n.tr("studioRules.rule-destination-workspace-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("studioRules.rule-action-scratchpad-label")
      description: I18n.tr("studioRules.rule-action-scratchpad-description")
      model: root.scratchpadOptions
      currentKey: root.scratchpadKey
      onSelected: key => root.setScratchpad(key)
    }
  }
}
