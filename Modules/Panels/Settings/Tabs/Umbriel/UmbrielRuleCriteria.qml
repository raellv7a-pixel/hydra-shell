pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns

// Guided match builder for one window rule. It writes escaped, anchored
// patterns for user-entered values; the advanced Fields view can still edit
// raw schema values without being overwritten unless the user changes a field.
ColumnLayout {
  id: root

  property var rule: ({})
  signal changed(var updatedRule)
  signal targetPicked(string appId, string label, string desktopId)

  property string titleMode: "none"
  property string titleText: ""

  Layout.fillWidth: true
  spacing: Style.marginM

  readonly property var matchData: root.rule && root.rule.match && typeof root.rule.match === "object" && !Array.isArray(root.rule.match) ? root.rule.match : ({})
  readonly property bool hasApp: Object.prototype.hasOwnProperty.call(root.matchData, "app_id")
  readonly property bool hasTitle: Object.prototype.hasOwnProperty.call(root.matchData, "title")
  readonly property bool hasOutput: Object.prototype.hasOwnProperty.call(root.matchData, "output")
  readonly property bool hasLayout: Object.prototype.hasOwnProperty.call(root.matchData, "layout")
  readonly property string outputLiteral: {
    if (!root.hasOutput)
      return "";
    const value = Patterns.decodedLiteral(root.matchData.output);
    return value === null ? "" : value;
  }
  readonly property bool outputCustom: root.hasOutput && Patterns.isCustomPattern(root.matchData.output)
  readonly property string layoutKey: {
    if (!root.hasLayout)
      return "any";
    const value = root.matchData.layout;
    if (typeof value === "string" && ["scrolling", "dwindle", "master", "stacking"].indexOf(value) !== -1)
      return value;
    return "custom";
  }
  readonly property bool layoutCustom: root.hasLayout && root.layoutKey === "custom"
  readonly property var titleModeModel: {
    const rows = [
      {
        key: "none",
        name: I18n.tr("studioRules.rule-title-mode-none")
      },
      {
        key: "contains",
        name: I18n.tr("studioRules.rule-title-mode-contains")
      },
      {
        key: "exact",
        name: I18n.tr("studioRules.rule-title-mode-exact")
      }
    ];
    if (root.titleMode === "custom") {
      rows.push({
        key: "custom",
        name: I18n.tr("studioRules.rule-title-mode-custom")
      });
    }
    return rows;
  }

  Component.onCompleted: root.syncTitle()
  onRuleChanged: root.syncTitle()

  function appName(appId) {
    const id = String(appId || "");
    if (!id)
      return I18n.tr("studioRules.target-unknown-app");
    try {
      if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup) {
        const entry = DesktopEntries.heuristicLookup(id);
        if (entry && entry.name)
          return String(entry.name);
      }
    } catch (error) {}
    return CompositorService.getCleanAppName(id, "");
  }

  function appSummary() {
    if (!root.hasApp)
      return "";
    const value = Patterns.decodedLiteral(root.matchData.app_id);
    if (value === null || value === "")
      return I18n.tr("studioRules.rule-custom-condition");
    return root.appName(value);
  }

  function applyMatch(key, value) {
    let next = Studio.updated(root.rule, "match." + key, value);
    root.changed(Patterns.pruneTables(next));
  }

  function clearMatch(key) {
    root.applyMatch(key, undefined);
  }

  function syncTitle() {
    const match = root.rule && root.rule.match && typeof root.rule.match === "object" && !Array.isArray(root.rule.match) ? root.rule.match : {};
    if (!Object.prototype.hasOwnProperty.call(match, "title")) {
      root.titleMode = "none";
      root.titleText = "";
      return;
    }
    const raw = Patterns.firstString(match.title);
    if (raw === null) {
      root.titleMode = "custom";
      root.titleText = "";
      return;
    }
    const exact = Patterns.literalExact(raw);
    if (exact !== null) {
      root.titleMode = "exact";
      root.titleText = exact;
      return;
    }
    const contains = Patterns.literalContains(raw);
    if (contains !== null) {
      root.titleMode = "contains";
      root.titleText = contains;
      return;
    }
    root.titleMode = "custom";
    root.titleText = "";
  }

  function selectTitleMode(key) {
    if (key === "custom")
      return;
    if (key === "none") {
      root.titleMode = "none";
      root.titleText = "";
      root.clearMatch("title");
      return;
    }
    root.titleMode = key;
    if (root.titleText.trim() !== "")
      root.commitTitle();
  }

  function commitTitle() {
    if (root.titleMode !== "contains" && root.titleMode !== "exact")
      return;
    const text = root.titleText.trim();
    if (text === "") {
      root.clearMatch("title");
      return;
    }
    const pattern = root.titleMode === "exact" ? Patterns.exactPattern(text) : Patterns.containsPattern(text);
    root.applyMatch("title", pattern);
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("studioRules.rule-criteria-intro")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  UmbrielTargetPicker {
    label: I18n.tr("studioRules.rule-criteria-app-label")
    description: I18n.tr("studioRules.rule-criteria-app-description")
    selectedLabel: root.appSummary()
    onPicked: (appId, desktopId, label, windowId) => {
      if (!appId)
        return;
      root.applyMatch("app_id", Patterns.exactPattern(appId));
      root.targetPicked(appId, label, desktopId);
    }
  }

  NButton {
    Layout.fillWidth: true
    visible: root.hasApp
    icon: "x"
    text: I18n.tr("studioRules.rule-criteria-app-clear")
    backgroundColor: HydraColor.mSurfaceContainerHigh
    textColor: HydraColor.mOnSurfaceVariant
    hoverColor: HydraColor.mSurfaceContainerHighest
    textHoverColor: HydraColor.mOnSurface
    onClicked: root.clearMatch("app_id")
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("studioRules.rule-criteria-title-label")
    description: I18n.tr("studioRules.rule-criteria-title-description")
    model: root.titleModeModel
    currentKey: root.titleMode
    onSelected: key => root.selectTitleMode(key)
  }

  NTextInput {
    Layout.fillWidth: true
    visible: root.titleMode === "contains" || root.titleMode === "exact"
    label: I18n.tr("studioRules.rule-criteria-title-text-label")
    description: root.titleMode === "exact" ? I18n.tr("studioRules.rule-criteria-title-exact-description") : I18n.tr("studioRules.rule-criteria-title-contains-description")
    placeholderText: I18n.tr("studioRules.rule-criteria-title-placeholder")
    text: root.titleText
    onTextChanged: root.titleText = text
    onEditingFinished: root.commitTitle()
  }

  NText {
    Layout.fillWidth: true
    visible: root.titleMode === "custom"
    text: I18n.tr("studioRules.rule-criteria-title-custom-note")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("studioRules.rule-criteria-title-note")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  UmbrielOutputPicker {
    label: I18n.tr("studioRules.rule-criteria-output-label")
    description: I18n.tr("studioRules.rule-criteria-output-description")
    value: root.outputLiteral
    onPicked: name => root.applyMatch("output", name === "" ? undefined : Patterns.exactPattern(name))
  }

  NText {
    Layout.fillWidth: true
    visible: root.outputCustom
    text: I18n.tr("studioRules.rule-criteria-output-custom-note")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NComboBox {
    Layout.fillWidth: true
    label: I18n.tr("studioRules.rule-criteria-layout-label")
    description: I18n.tr("studioRules.rule-criteria-layout-description")
    model: {
      const rows = [
        {
          key: "any",
          name: I18n.tr("studioRules.rule-layout-any")
        },
        {
          key: "scrolling",
          name: I18n.tr("studioRules.layout-mode-scrolling")
        },
        {
          key: "dwindle",
          name: I18n.tr("studioRules.layout-mode-dwindle")
        },
        {
          key: "master",
          name: I18n.tr("studioRules.layout-mode-master")
        },
        {
          key: "stacking",
          name: I18n.tr("studioRules.layout-mode-stacking")
        }
      ];
      if (root.layoutCustom) {
        rows.push({
          key: "custom",
          name: I18n.tr("studioRules.rule-layout-custom")
        });
      }
      return rows;
    }
    currentKey: root.layoutKey
    onSelected: key => {
      if (key === "custom")
        return;
      root.applyMatch("layout", key === "any" ? undefined : key);
    }
  }
}
