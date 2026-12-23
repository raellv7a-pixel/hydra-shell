pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns
import "UmbrielFieldSchema.js" as Schema

// Readable rule summary: what the rule matches, what it changes, inherited
// defaults, competing rules and actionable validation before saving.
Rectangle {
  id: root

  property var rule: ({})
  property int entryIndex: -1
  property var allRules: []
  property var draft: ({})

  signal focusRuleRequested(int index)
  signal clearFieldRequested(string key)
  signal openScratchpadsRequested()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: previewContent.implicitHeight + Style.marginM * 2
  radius: Luminous.radius
  color: HydraColor.mSurfaceContainerLow

  readonly property var matchData: root.rule && root.rule.match && typeof root.rule.match === "object" && !Array.isArray(root.rule.match)
                                   ? root.rule.match : ({})
  readonly property var summaryRows: root.computeSummaryRows()
  readonly property var allInteractions: root.computeAllInteractions()
  readonly property var interactionEntries: root.computeInteractionEntries()
  readonly property int moreInteractions: Math.max(0, root.allInteractions.length - root.interactionEntries.length)
  readonly property var issueEntries: root.computeIssueEntries()

  function effectKindLabel(kind) {
    if (kind === "border")
      return I18n.tr("panels.umbriel.studioReview.rule.effect-kind-border");
    if (kind === "window")
      return I18n.tr("panels.umbriel.studioReview.rule.effect-kind-window");
    if (kind === "backdrop")
      return I18n.tr("panels.umbriel.studioReview.rule.effect-kind-backdrop");
    return String(kind || "");
  }

  function fieldLabel(key) {
    const labels = {
      "app_id": "field-app-id",
      "title": "field-title",
      "output": "field-output",
      "xdg_tag": "field-xdg-tag",
      "border_color_focused": "border-color-focused",
      "border_color_unfocused": "border-color-unfocused",
      "border_color_outer": "border-color-outer",
      "border_width": "border-width",
      "outer_border_width": "outer-border-width",
      "corner_radius": "corner-radius",
      "border_effect": "border-effect",
      "border_effect_unfocused": "border-effect-unfocused",
      "window_effect": "window-effect",
      "backdrop_effect": "backdrop-effect",
      "opacity": "field-opacity"
    };
    if (Patterns.hasOwn(labels, key))
      return I18n.tr("panels.umbriel.studioReview.rule." + labels[key]);
    if (key === "default_position")
      return I18n.tr("studioRules.rule-summary-effect-position");
    for (const token of Schema.pathTokens("window_rule[]." + key)) {
      const label = "studioFields.labels." + token;
      if (I18n.hasTranslation(label))
        return I18n.tr(label);
    }
    return Schema.humanize(key);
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
    return CompositorService.getCleanAppName(id, "") || id;
  }

  function modeLabel(mode) {
    const known = ["scrolling", "dwindle", "master", "stacking"];
    if (known.indexOf(mode) !== -1)
      return I18n.tr("studioRules.layout-mode-" + mode);
    return String(mode);
  }

  function titleParts() {
    if (!Object.prototype.hasOwnProperty.call(root.matchData, "title"))
      return null;
    const raw = Patterns.firstString(root.matchData.title);
    if (raw === null)
      return { "kind": "custom", "text": "" };
    const exact = Patterns.literalExact(raw);
    if (exact !== null)
      return { "kind": "exact", "text": exact };
    const contains = Patterns.literalContains(raw);
    if (contains !== null)
      return { "kind": "contains", "text": contains };
    return { "kind": "custom", "text": "" };
  }

  function scopeText() {
    const keys = Object.keys(root.matchData);
    if (keys.length === 0)
      return I18n.tr("panels.umbriel.studioReview.rule.scope-every-window");
    const parts = [];
    let known = 0;
    if (Object.prototype.hasOwnProperty.call(root.matchData, "app_id")) {
      known++;
      const value = Patterns.decodedLiteral(root.matchData.app_id);
      parts.push(value === null
        ? I18n.tr("studioRules.rule-summary-custom-app")
        : I18n.tr("panels.umbriel.studioReview.rule.scope-app", { "app": root.appLabel(value) }));
    }
    if (Object.prototype.hasOwnProperty.call(root.matchData, "title")) {
      known++;
      const info = root.titleParts();
      if (info.kind === "exact")
        parts.push(I18n.tr("studioRules.rule-summary-exact-title", { "title": info.text }));
      else if (info.kind === "contains")
        parts.push(I18n.tr("studioRules.rule-summary-contains-title", { "title": info.text }));
      else
        parts.push(I18n.tr("studioRules.rule-summary-custom-title"));
    }
    if (Object.prototype.hasOwnProperty.call(root.matchData, "output")) {
      known++;
      const value = Patterns.decodedLiteral(root.matchData.output);
      parts.push(value === null
        ? I18n.tr("studioRules.rule-summary-custom-output")
        : I18n.tr("studioRules.rule-summary-output", { "output": value }));
    }
    if (Object.prototype.hasOwnProperty.call(root.matchData, "layout")) {
      known++;
      const value = root.matchData.layout;
      if (typeof value === "string" && ["scrolling", "dwindle", "master", "stacking"].indexOf(value) !== -1)
        parts.push(I18n.tr("panels.umbriel.studioReview.rule.scope-layout", { "layout": root.modeLabel(value) }));
      else
        parts.push(I18n.tr("studioRules.rule-summary-custom-layout"));
    }
    if (known === 0 || known < keys.length)
      parts.push(I18n.tr("studioRules.rule-summary-other-criteria"));
    return parts.join(" · ");
  }

  function openingText() {
    const rule = root.rule || ({});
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
      parts.push(I18n.tr("studioRules.rule-summary-effect-output", { "output": rule.default_output }));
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
      parts.push(I18n.tr("studioRules.rule-summary-effect-scratchpad", { "name": rule.default_scratchpad }));
    return parts.join(" · ");
  }

  function liveText() {
    const rule = root.rule || ({});
    const parts = [];
    if (typeof rule.opacity === "number")
      parts.push(I18n.tr("studioRules.rule-summary-effect-opacity", {
                           "value": String(Math.round(rule.opacity * 100))
                         }));
    if (rule.blur === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-blur"));
    if (rule.block_capture === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-capture"));
    for (const kind of ["window", "backdrop"]) {
      const effect = Patterns.borderEffectState(rule, kind + "_effect");
      if (effect.custom)
        parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-" + kind + "-effect", {
                             "name": effect.off ? I18n.tr("panels.umbriel.studioReview.rule.effect-off") : effect.value
                           }));
    }
    if (rule.border_effect_unfocused === true)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect-unfocused"));
    else if (rule.border_effect_unfocused === false)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect-focused-only"));
    return parts.join(" · ");
  }

  function borderText() {
    const parts = [];
    const focused = Patterns.borderColorState(root.rule, root.draft, "border_color_focused");
    const unfocused = Patterns.borderColorState(root.rule, root.draft, "border_color_unfocused");
    const outer = Patterns.borderColorState(root.rule, root.draft, "border_color_outer");
    if (focused.custom && focused.valid)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-color", {
                           "label": I18n.tr("panels.umbriel.studioReview.rule.border-color-focused"),
                           "value": focused.effective.toUpperCase()
                         }));
    if (unfocused.custom && unfocused.valid)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-color", {
                           "label": I18n.tr("panels.umbriel.studioReview.rule.border-color-unfocused"),
                           "value": unfocused.effective.toUpperCase()
                         }));
    if (outer.custom && outer.valid)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-color", {
                           "label": I18n.tr("panels.umbriel.studioReview.rule.border-color-outer"),
                           "value": outer.effective.toUpperCase()
                         }));
    const width = Patterns.borderNumberState(root.rule, root.draft, "border_width");
    if (width.custom && width.valid)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-width", { "value": String(width.effective) }));
    const outerWidth = Patterns.borderNumberState(root.rule, root.draft, "outer_border_width");
    if (outerWidth.custom && outerWidth.valid)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-outer-width", { "value": String(outerWidth.effective) }));
    const radius = Patterns.borderNumberState(root.rule, root.draft, "corner_radius");
    if (radius.custom && radius.valid)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-radius", { "value": String(radius.effective) }));
    const effect = Patterns.borderEffectState(root.rule, "border_effect");
    if (effect.custom)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect", {
                           "name": effect.off ? I18n.tr("panels.umbriel.studioReview.rule.effect-off") : effect.value
                         }));
    return parts.join(" · ");
  }

  function inheritedText() {
    const overridden = Patterns.borderOverrideKeys(root.rule).map(key => root.fieldLabel(key));
    const defaults = I18n.tr("panels.umbriel.studioReview.rule.inherited-summary", {
      "focused": Patterns.globalBorderColor(root.draft, "border_color_focused").toUpperCase(),
      "unfocused": Patterns.globalBorderColor(root.draft, "border_color_unfocused").toUpperCase(),
      "outer": Patterns.globalBorderColor(root.draft, "border_color_outer").toUpperCase(),
      "width": String(Patterns.globalBorderNumber(root.draft, "border_width")),
      "radius": String(Patterns.globalBorderNumber(root.draft, "corner_radius"))
    });
    if (overridden.length === 0)
      return I18n.tr("panels.umbriel.studioReview.rule.inherited-none") + " " + defaults;
    return I18n.tr("panels.umbriel.studioReview.rule.inherited-overrides", {
                     "fields": overridden.join(", ")
                   }) + " " + defaults;
  }

  function computeSummaryRows() {
    const rows = [];
    const scopeHasCriteria = Object.keys(root.matchData).length > 0;
    rows.push({
      "label": I18n.tr("panels.umbriel.studioReview.rule.scope-label"),
      "value": root.scopeText(),
      "tone": scopeHasCriteria ? "" : "error"
    });
    const opening = root.openingText();
    if (opening !== "")
      rows.push({ "label": I18n.tr("panels.umbriel.studioReview.rule.changes-placement"), "value": opening, "tone": "" });
    const live = root.liveText();
    if (live !== "")
      rows.push({ "label": I18n.tr("panels.umbriel.studioReview.rule.changes-live"), "value": live, "tone": "" });
    const border = root.borderText();
    if (border !== "")
      rows.push({ "label": I18n.tr("panels.umbriel.studioReview.rule.changes-border"), "value": border, "tone": "" });
    if (opening === "" && live === "" && border === "") {
      const hasEffects = Patterns.hasEffects(root.rule);
      rows.push({
        "label": I18n.tr("panels.umbriel.studioReview.rule.changes-label"),
        "value": hasEffects ? Patterns.ruleEffectKeys(root.rule).map(key => root.fieldLabel(key)).join(", ")
                            : I18n.tr("panels.umbriel.studioReview.rule.changes-none"),
        "tone": hasEffects ? "" : "warning"
      });
    }
    rows.push({
      "label": I18n.tr("panels.umbriel.studioReview.rule.inherited-label"),
      "value": root.inheritedText(),
      "tone": ""
    });
    const total = Array.isArray(root.allRules) && root.allRules.length > 0 ? root.allRules.length : Math.max(1, root.entryIndex + 1);
    rows.push({
      "label": I18n.tr("panels.umbriel.studioReview.rule.precedence-label"),
      "value": I18n.tr("panels.umbriel.studioReview.rule.precedence-text", {
                         "position": String(Math.max(1, root.entryIndex + 1)),
                         "total": String(total)
                       }),
      "tone": ""
    });
    return rows;
  }

  function computeAllInteractions() {
    return Patterns.ruleInteractions(root.rule, root.entryIndex, root.allRules);
  }

  function interactionKeys(interaction) {
    return (interaction.shared || []).map(key => root.fieldLabel(key)).join(", ");
  }

  function computeInteractionEntries() {
    const list = root.allInteractions;
    const rows = [];
    for (let index = 0; index < Math.min(list.length, 4); index++) {
      const item = list[index];
      const shared = item.shared && item.shared.length > 0;
      const keyText = root.interactionKeys(item);
      rows.push({
        "index": item.index,
        "n": item.position,
        "tone": shared ? "warning" : "info",
        "text": shared
          ? (item.later
             ? I18n.tr("panels.umbriel.studioReview.rule.conflict-later", { "n": String(item.position), "keys": keyText })
             : I18n.tr("panels.umbriel.studioReview.rule.conflict-earlier", { "n": String(item.position), "keys": keyText }))
          : I18n.tr("panels.umbriel.studioReview.rule.overlap-info", { "n": String(item.position) }),
        "actionLabel": I18n.tr("panels.umbriel.studioReview.rule.action-open-rule", { "n": String(item.position) })
      });
    }
    return rows;
  }

  function computeIssueEntries() {
    const rows = [];
    for (const issue of Patterns.validateRule(root.rule, root.draft)) {
      let text = "";
      let clearKey = "";
      if (issue.code === "no-criteria") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-no-criteria");
      } else if (issue.code === "no-actions") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-no-actions");
      } else if (issue.code === "invalid-regex") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-invalid-regex", {
                         "field": root.fieldLabel(issue.field),
                         "detail": issue.pattern
                       });
      } else if (issue.code === "invalid-color") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-invalid-color", {
                         "field": root.fieldLabel(issue.field),
                         "value": issue.value
                       });
        clearKey = issue.field;
      } else if (issue.code === "invalid-number") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-invalid-number", {
                         "field": root.fieldLabel(issue.field),
                         "min": String(issue.min),
                         "max": String(issue.max),
                         "value": issue.value
                       });
        clearKey = issue.field;
      } else if (issue.code === "unknown-effect") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-unknown-effect", {
                         "field": root.fieldLabel(issue.field),
                         "value": issue.value,
                         "kind": root.effectKindLabel(issue.kind)
                       });
      } else if (issue.code === "missing-scratchpad") {
        text = I18n.tr("panels.umbriel.studioReview.rule.issue-missing-scratchpad", {
                         "name": issue.value
                       });
      }
      if (text === "")
        continue;
      const actionKind = clearKey !== ""
        ? "clear"
        : issue.code === "missing-scratchpad"
          ? "open-scratchpads"
          : "";
      rows.push({
        "code": issue.code,
        "tone": issue.tone,
        "text": text,
        "clearKey": clearKey,
        "actionKind": actionKind,
        "actionLabel": actionKind === "clear"
          ? I18n.tr("panels.umbriel.studioReview.rule.action-reset")
          : actionKind === "open-scratchpads"
            ? I18n.tr("panels.umbriel.studioReview.rule.action-open-scratchpads")
            : ""
      });
    }
    return rows;
  }

  function toneColor(tone) {
    if (tone === "error")
      return HydraColor.mError;
    if (tone === "warning")
      return HydraColor.mTertiary;
    return HydraColor.mOnSurfaceVariant;
  }

  function toneIcon(tone) {
    if (tone === "error")
      return "alert-triangle";
    if (tone === "warning")
      return "info-circle";
    return "info-circle";
  }

  ColumnLayout {
    id: previewContent
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      Rectangle {
        Layout.preferredWidth: Math.round(32 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        radius: Math.min(Luminous.radius, Layout.preferredWidth / 2)
        color: HydraColor.mSurfaceContainerHigh
        Accessible.ignored: true

        NIcon {
          anchors.centerIn: parent
          icon: "eye"
          pointSize: Style.fontSizeM
          color: Luminous.accent
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.studioReview.rule.preview-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.studioReview.rule.preview-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Repeater {
      model: root.summaryRows

      delegate: ColumnLayout {
        id: summaryRow
        required property var modelData

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: summaryRow.modelData.label
          pointSize: Style.fontSizeXS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: summaryRow.modelData.value
          pointSize: Style.fontSizeS
          color: summaryRow.modelData.tone === "error"
                 ? HydraColor.mError
                 : summaryRow.modelData.tone === "warning"
                   ? HydraColor.mTertiary
                   : HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS
      visible: root.interactionEntries.length > 0

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.rule.conflicts-title")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.interactionEntries

        delegate: RowLayout {
          id: interactionRow
          required property var modelData

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NIcon {
            icon: interactionRow.modelData.tone === "warning" ? "alert-triangle" : "info-circle"
            color: interactionRow.modelData.tone === "warning" ? HydraColor.mTertiary : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeM
            Layout.alignment: Qt.AlignTop
            Accessible.ignored: true
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: interactionRow.modelData.text
            pointSize: Style.fontSizeS
            color: interactionRow.modelData.tone === "warning" ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NButton {
            fontSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            activeFocusOnTab: true
            text: interactionRow.modelData.actionLabel
            onClicked: root.focusRuleRequested(interactionRow.modelData.index)
          }
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.moreInteractions > 0
        text: I18n.tr("panels.umbriel.studioReview.rule.more-overlaps", { "count": String(root.moreInteractions) })
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.rule.validation-title")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.issueEntries.length === 0
        text: I18n.tr("panels.umbriel.studioReview.rule.validation-none")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.issueEntries

        delegate: RowLayout {
          id: issueRow
          required property var modelData

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NIcon {
            icon: root.toneIcon(issueRow.modelData.tone)
            color: root.toneColor(issueRow.modelData.tone)
            pointSize: Style.fontSizeM
            Layout.alignment: Qt.AlignTop
            Accessible.ignored: true
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: issueRow.modelData.text
            pointSize: Style.fontSizeS
            color: issueRow.modelData.tone === "error" ? HydraColor.mError : HydraColor.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NButton {
            visible: issueRow.modelData.actionLabel !== ""
            fontSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            activeFocusOnTab: true
            text: issueRow.modelData.actionLabel
            onClicked: {
              if (issueRow.modelData.actionKind === "open-scratchpads")
                root.openScratchpadsRequested();
              else
                root.clearFieldRequested(issueRow.modelData.clearKey);
            }
          }
        }
      }
    }
  }
}
