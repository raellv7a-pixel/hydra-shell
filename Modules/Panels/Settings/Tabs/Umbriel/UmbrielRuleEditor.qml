pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns

// One window rule row. The summary and reorder controls stay cheap; the
// criteria/actions editors and the schema-driven Fields loader are created
// only while the row is expanded.
Item {
  id: root

  property var rule: ({})
  property int entryIndex: -1
  property bool expanded: false
  property bool first: false
  property bool last: false
  property bool advancedOpen: false
  property var allRules: []
  property var draft: ({})

  readonly property var matchData: rule.match && typeof rule.match === "object" && !Array.isArray(rule.match) ? rule.match : ({})

  signal changed(var updatedRule)
  signal removed()
  signal moveRequested(int delta)
  signal toggleRequested()
  signal focusRuleRequested(int index)
  signal openScratchpadsRequested()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: contentColumn.implicitHeight + Style.margin2M

  onExpandedChanged: {
    if (!root.expanded)
      root.advancedOpen = false;
  }

  function hasMatchKey(key) {
    return Object.prototype.hasOwnProperty.call(root.matchData, key);
  }

  function modeLabel(mode) {
    switch (mode) {
    case "scrolling":
      return I18n.tr("studioRules.layout-mode-scrolling");
    case "dwindle":
      return I18n.tr("studioRules.layout-mode-dwindle");
    case "master":
      return I18n.tr("studioRules.layout-mode-master");
    case "stacking":
      return I18n.tr("studioRules.layout-mode-stacking");
    default:
      return String(mode);
    }
  }

  function appLabel(appId) {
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

  function titleTextParts() {
    if (!root.hasMatchKey("title"))
      return null;
    const raw = Patterns.firstString(root.matchData.title);
    if (raw === null)
      return {
        kind: "custom",
        "text": ""
      };
    const exact = Patterns.literalExact(raw);
    if (exact !== null)
      return {
        kind: "exact",
        "text": exact
      };
    const contains = Patterns.literalContains(raw);
    if (contains !== null)
      return {
        kind: "contains",
        "text": contains
      };
    return {
      kind: "custom",
      "text": ""
    };
  }

  function criteriaSummary() {
    const match = root.matchData;
    const keys = Object.keys(match);
    if (keys.length === 0)
      return I18n.tr("studioRules.rule-summary-all-windows");
    const parts = [];
    let known = 0;
    if (root.hasMatchKey("app_id")) {
      known += 1;
      const value = Patterns.decodedLiteral(match.app_id);
      parts.push(value === null ? I18n.tr("studioRules.rule-summary-custom-app") : root.appLabel(value));
    }
    if (root.hasMatchKey("title")) {
      known += 1;
      const info = root.titleTextParts();
      if (info.kind === "exact")
        parts.push(I18n.tr("studioRules.rule-summary-exact-title", {
                              "title": info.text
                            }));
      else if (info.kind === "contains")
        parts.push(I18n.tr("studioRules.rule-summary-contains-title", {
                              "title": info.text
                            }));
      else
        parts.push(I18n.tr("studioRules.rule-summary-custom-title"));
    }
    if (root.hasMatchKey("output")) {
      known += 1;
      const value = Patterns.decodedLiteral(match.output);
      parts.push(value === null ? I18n.tr("studioRules.rule-summary-custom-output") : I18n.tr("studioRules.rule-summary-output", {
                                                                                                   "output": value
                                                                                                 }));
    }
    if (root.hasMatchKey("layout")) {
      known += 1;
      const value = match.layout;
      if (typeof value === "string" && ["scrolling", "dwindle", "master", "stacking"].indexOf(value) !== -1)
        parts.push(root.modeLabel(value));
      else
        parts.push(I18n.tr("studioRules.rule-summary-custom-layout"));
    }
    if (known === 0 || known < keys.length)
      parts.push(I18n.tr("studioRules.rule-summary-other-criteria"));
    return parts.join(" · ");
  }

  function effectsSummary() {
    const rule = root.rule;
    const parts = [];
    if (rule.default_floating === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-floating"));
    if (rule.default_position !== null && typeof rule.default_position === "object") {
      if (rule.default_position.anchor === "center")
        parts.push(I18n.tr("studioRules.rule-summary-effect-centered"));
      else
        parts.push(I18n.tr("studioRules.rule-summary-effect-position"));
    }
    if (rule.default_maximize === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-maximized"));
    if (rule.default_maximize_to_edges === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-maximized-edges"));
    if (rule.default_fullscreen === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-fullscreen"));
    if (typeof rule.default_output === "string" && rule.default_output !== "")
      parts.push(I18n.tr("studioRules.rule-summary-effect-output", {
                           "output": rule.default_output
                         }));
    if (rule.default_workspace !== undefined && rule.default_workspace !== null && rule.default_workspace !== "") {
      if (typeof rule.default_workspace === "number")
        parts.push(I18n.tr("studioRules.rule-summary-effect-workspace-position", {
                             "position": String(rule.default_workspace)
                           }));
      else
        parts.push(I18n.tr("studioRules.rule-summary-effect-workspace-name", {
                             "name": String(rule.default_workspace)
                           }));
    }
    if (typeof rule.default_scratchpad === "string" && rule.default_scratchpad !== "")
      parts.push(I18n.tr("studioRules.rule-summary-effect-scratchpad", {
                           "name": rule.default_scratchpad
                         }));
    if (typeof rule.opacity === "number")
      parts.push(I18n.tr("studioRules.rule-summary-effect-opacity", {
                           "value": String(Math.round(rule.opacity * 100))
                         }));
    if (rule.blur === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-blur"));
    if (rule.block_capture === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-capture"));
    const customColors = ["border_color_focused", "border_color_unfocused", "border_color_outer"].some(key =>
      Patterns.isValidColor(rule[key]));
    if (customColors)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-colors"));
    const customShape = ["border_width", "outer_border_width", "corner_radius"].some(key => {
      const state = Patterns.borderNumberState(rule, root.draft, key);
      return state.custom && state.valid;
    });
    if (customShape)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-shape"));
    for (const kind of ["border", "window", "backdrop"]) {
      const effect = Patterns.borderEffectState(rule, kind + "_effect");
      if (effect.custom)
        parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-" + kind + "-effect", {
                             "name": effect.off ? I18n.tr("panels.umbriel.studioReview.rule.effect-off") : effect.value
                           }));
    }
    if (typeof rule.border_effect_unfocused === "boolean")
      parts.push(rule.border_effect_unfocused
        ? I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect-unfocused")
        : I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect-focused-only"));
    if (parts.length === 0)
      return Patterns.hasEffects(rule) ? I18n.tr("studioRules.rule-summary-effect-advanced") : I18n.tr("studioRules.rule-summary-effect-none");
    return parts.join(" · ");
  }

  function ruleTitle() {
    if (root.hasMatchKey("app_id")) {
      const appId = Patterns.decodedLiteral(root.matchData.app_id);
      return appId === null ? I18n.tr("studioRules.rule-title-custom") : I18n.tr("studioRules.rule-title-app", {
                                                                                   "app": root.appLabel(appId)
                                                                                 });
    }
    if (root.hasMatchKey("title")) {
      const info = root.titleTextParts();
      if (info.kind !== "custom")
        return I18n.tr("studioRules.rule-title-title", {
                         "title": info.text
                       });
      return I18n.tr("studioRules.rule-title-custom");
    }
    if (root.hasMatchKey("output")) {
      const output = Patterns.decodedLiteral(root.matchData.output);
      return output === null ? I18n.tr("studioRules.rule-title-custom") : I18n.tr("studioRules.rule-title-output", {
                                                                                     "output": output
                                                                                   });
    }
    if (root.hasMatchKey("layout")) {
      const value = root.matchData.layout;
      return typeof value === "string" && ["scrolling", "dwindle", "master", "stacking"].indexOf(value) !== -1 ? I18n.tr("studioRules.rule-title-layout", {
                                                                                                                                "layout": root.modeLabel(value)
                                                                                                                              }) : I18n.tr("studioRules.rule-title-custom");
    }
    if (Object.keys(root.matchData).length > 0)
      return I18n.tr("studioRules.rule-title-custom");
    return I18n.tr("studioRules.rule-title-all");
  }

  function applyAdvanced(key, value) {
    let next = Studio.updated(root.rule, key, value);
    root.changed(Patterns.pruneTables(next));
  }

  Rectangle {
    anchors.fill: parent
    radius: Luminous.radius
    color: rowHover.hovered && !root.expanded ? Luminous.hover : Luminous.surface
    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation { duration: Luminous.fast; easing.type: Easing.OutCubic }
    }
  }

  HoverHandler { id: rowHover }

  ColumnLayout {
    id: contentColumn
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.marginM
    spacing: Style.marginM

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: root.ruleTitle()
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          text: root.criteriaSummary() + " · " + root.effectsSummary()
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NIconButton {
          icon: "arrow-up"
          tooltipText: I18n.tr("studioRules.move-up")
          baseSize: Style.baseWidgetSize * 0.8
          enabled: !root.first
          onClicked: root.moveRequested(-1)
        }
        NIconButton {
          icon: "arrow-down"
          tooltipText: I18n.tr("studioRules.move-down")
          baseSize: Style.baseWidgetSize * 0.8
          enabled: !root.last
          onClicked: root.moveRequested(1)
        }
        NButton {
          icon: root.expanded ? "chevron-up" : "pencil"
          text: root.expanded ? I18n.tr("studioRules.close-editor") : I18n.tr("studioRules.edit")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.toggleRequested()
        }
        NButton {
          icon: "trash"
          text: I18n.tr("studioRules.remove")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mError
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mError
          onClicked: root.removed()
        }
      }
    }

    Loader {
      id: bodyLoader
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      active: root.expanded
      visible: active
      asynchronous: true
      sourceComponent: ColumnLayout {
        width: bodyLoader.width
        spacing: Style.marginL

        UmbrielRulePreview {
          Layout.fillWidth: true
          rule: root.rule
          entryIndex: root.entryIndex
          allRules: root.allRules
          draft: root.draft
          onFocusRuleRequested: index => root.focusRuleRequested(index)
          onClearFieldRequested: key => root.applyAdvanced(key, undefined)
          onOpenScratchpadsRequested: root.openScratchpadsRequested()
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.studioReview.rule.criteria-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightMedium
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        UmbrielRuleCriteria {
          rule: root.rule
          onChanged: updated => root.changed(Patterns.pruneTables(updated))
        }

        UmbrielRuleActions {
          rule: root.rule
          onChanged: updated => root.changed(Patterns.pruneTables(updated))
        }

        UmbrielRuleAppearance {
          Layout.fillWidth: true
          rule: root.rule
          draft: root.draft
          onChanged: updated => root.changed(Patterns.pruneTables(updated))
        }

        NButton {
          Layout.fillWidth: true
          icon: "adjustments"
          text: root.advancedOpen ? I18n.tr("studioRules.rule-advanced-hide") : I18n.tr("studioRules.rule-advanced-show")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.advancedOpen = !root.advancedOpen
        }

        Loader {
          id: advancedLoader
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          active: root.expanded && root.advancedOpen
          visible: active
          asynchronous: true
          sourceComponent: ColumnLayout {
            width: advancedLoader.width
            spacing: Style.marginM

            NText {
              Layout.fillWidth: true
              text: I18n.tr("studioRules.rule-advanced-timing")
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            UmbrielStudioFields {
              path: "window_rule[]"
              values: root.rule
              onEdited: (key, value) => root.applyAdvanced(key, value)
            }
          }
        }
      }
    }
  }
}
