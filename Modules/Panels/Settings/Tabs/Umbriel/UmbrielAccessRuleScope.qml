pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "UmbrielAccessPatterns.js" as Patterns
import "UmbrielAccessShared.js" as Shared
import qs.Commons
import qs.Widgets

// Readable scope, inherited base, combining rules and validation for one
// sandbox security context rule before saving.
Rectangle {
  id: root

  property var rule: ({})
  property int ruleIndex: -1
  property var allRules: []
  property var catalog: []
  property var engines: []
  property bool canEdit: true

  signal action(string kind, var payload)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: scopeContent.implicitHeight + Style.marginM * 2
  radius: Luminous.radius
  color: HydraColor.mSurfaceContainerLow

  readonly property var desktopApps: (typeof DesktopEntries !== "undefined" ? DesktopEntries.applications.values : []) || []
  readonly property var appPatterns: Patterns.rulePatterns(root.rule, "app_id")
  readonly property var enginePatterns: Patterns.rulePatterns(root.rule, "sandbox_engine")
  readonly property var globals: Patterns.ruleGlobals(root.rule)
  readonly property var riskCounts: Patterns.ruleRiskCounts(root.rule, root.catalog)
  readonly property var overlaps: Patterns.ruleInteractions(root.rule, root.ruleIndex, root.allRules)
  readonly property var issueEntries: root.buildIssueEntries()
  readonly property var scopeRows: root.buildScopeRows()

  function appPatternLabel(pattern) {
    const literalValue = Patterns.literal(pattern);
    if (!literalValue)
      return I18n.tr("studioAccess.sec-custom-pattern", { "pattern": String(pattern) });
    return Shared.appName(literalValue, root.desktopApps, literalValue);
  }

  function enginePatternLabel(pattern) {
    const literalValue = Patterns.literal(pattern);
    if (!literalValue)
      return I18n.tr("studioAccess.sec-custom-pattern", { "pattern": String(pattern) });
    for (const engine of root.engines) {
      if (engine && engine.id === literalValue)
        return String(engine.label || engine.id);
    }
    return literalValue;
  }

  function globalName(name) {
    const key = Patterns.globalKey(name);
    return I18n.hasTranslation(key) ? I18n.tr(key) : String(name);
  }

  function subjectText() {
    const parts = [];
    for (const pattern of root.appPatterns)
      parts.push(root.appPatternLabel(pattern));
    for (const pattern of root.enginePatterns)
      parts.push(root.enginePatternLabel(pattern));
    if (parts.length === 0)
      return I18n.tr("panels.umbriel.studioReview.security.scope-nobody");
    return parts.join(" · ");
  }

  function capabilityText() {
    if (root.globals.length === 0)
      return I18n.tr("panels.umbriel.studioReview.security.scope-no-capabilities");
    const names = [];
    for (const name of root.globals)
      names.push(root.globalName(name));
    return names.join(" · ");
  }

  function riskText() {
    const counts = root.riskCounts;
    const parts = [];
    const known = Number(counts.low || 0) + Number(counts.medium || 0) + Number(counts.high || 0);
    if (known > 0) {
      parts.push(I18n.tr("panels.umbriel.studioReview.security.scope-risk-count", {
                           "high": String(counts.high || 0),
                           "medium": String(counts.medium || 0),
                           "low": String(counts.low || 0)
                         }));
    }
    if (Number(counts.unknown || 0) > 0)
      parts.push(I18n.tr("panels.umbriel.studioReview.security.scope-risk-unknown", {
                           "count": String(counts.unknown || 0)
                         }));
    return parts.join(" · ");
  }

  function inheritedText() {
    const parts = [I18n.tr("panels.umbriel.studioReview.security.inherited-base")];
    if (root.overlaps.length === 0) {
      parts.push(I18n.tr("panels.umbriel.studioReview.security.combine-none"));
      return parts.join(" ");
    }
    const shown = Math.min(root.overlaps.length, 4);
    for (let index = 0; index < shown; index++) {
      const item = root.overlaps[index];
      const shared = item.shared && item.shared.length > 0;
      parts.push(shared
        ? I18n.tr("panels.umbriel.studioReview.security.combine-rule", {
                    "n": String(item.position),
                    "shared": String(item.shared.length)
                  })
        : I18n.tr("panels.umbriel.studioReview.security.combine-other", {
                    "n": String(item.position)
                  }));
    }
    if (root.overlaps.length > shown)
      parts.push(I18n.tr("panels.umbriel.studioReview.security.combine-more", {
                           "count": String(root.overlaps.length - shown)
                         }));
    return parts.join(" ");
  }

  function buildScopeRows() {
    const rows = [];
    rows.push({
      "label": I18n.tr("panels.umbriel.studioReview.security.scope-who"),
      "value": root.subjectText(),
      "tone": root.appPatterns.length + root.enginePatterns.length === 0 ? "error" : ""
    });
    rows.push({
      "label": I18n.tr("panels.umbriel.studioReview.security.scope-capabilities"),
      "value": root.capabilityText(),
      "tone": root.globals.length === 0 ? "error" : ""
    });
    if (root.globals.length > 0) {
      rows.push({
        "label": I18n.tr("panels.umbriel.studioReview.security.scope-risk"),
        "value": root.riskText(),
        "tone": ""
      });
    }
    rows.push({
      "label": I18n.tr("panels.umbriel.studioReview.security.inherited-title"),
      "value": root.inheritedText(),
      "tone": ""
    });
    return rows;
  }

  function duplicateSelectorText(issue) {
    const parts = [];
    if (Array.isArray(issue.apps)) {
      for (const pattern of issue.apps)
        parts.push(root.appPatternLabel(pattern));
    }
    if (Array.isArray(issue.engines)) {
      for (const pattern of issue.engines)
        parts.push(root.enginePatternLabel(pattern));
    }
    return parts.join(", ");
  }

  function globalNamesText(names) {
    return (names || []).map(name => root.globalName(name)).join(", ");
  }

  function buildIssueEntries() {
    const rows = [];
    for (const issue of Patterns.ruleIssues(root.rule, root.catalog)) {
      const entry = {
        "code": issue.code,
        "tone": issue.tone,
        "text": "",
        "actions": []
      };
      if (issue.code === "no-selector") {
        entry.text = I18n.tr("studioConsent.rule-selector-required");
      } else if (issue.code === "no-globals") {
        entry.text = I18n.tr("studioConsent.rule-globals-required");
      } else if (issue.code === "duplicate-selectors") {
        entry.text = I18n.tr("panels.umbriel.studioReview.security.issue-duplicate-selectors", {
                               "patterns": root.duplicateSelectorText(issue)
                             });
        entry.actions.push({
          "label": I18n.tr("panels.umbriel.studioReview.security.action-clean-duplicates"),
          "kind": "clean",
          "payload": null
        });
      } else if (issue.code === "duplicate-globals") {
        entry.text = I18n.tr("panels.umbriel.studioReview.security.issue-duplicate-globals", {
                               "names": root.globalNamesText(issue.names)
                             });
        entry.actions.push({
          "label": I18n.tr("panels.umbriel.studioReview.security.action-clean-duplicates"),
          "kind": "clean",
          "payload": null
        });
      } else if (issue.code === "invalid-regex") {
        entry.text = I18n.tr("panels.umbriel.studioReview.security.issue-invalid-regex", {
                               "pattern": issue.pattern,
                               "field": I18n.tr(issue.field === "sandbox_engine"
                                                 ? "panels.umbriel.studioReview.security.field-sandbox-engine"
                                                 : "panels.umbriel.studioReview.security.field-app-id")
                             });
        entry.actions.push({
          "label": I18n.tr("panels.umbriel.studioReview.security.action-remove-selector"),
          "kind": "drop-pattern",
          "payload": { "key": issue.field, "pattern": issue.pattern }
        });
      } else if (issue.code === "blocked-global") {
        entry.text = I18n.tr("panels.umbriel.studioReview.security.issue-blocked-global");
        entry.actions.push({
          "label": I18n.tr("panels.umbriel.studioReview.security.action-remove-capability"),
          "kind": "drop-globals",
          "payload": issue.names
        });
      } else if (issue.code === "unknown-globals") {
        entry.text = I18n.tr("panels.umbriel.studioReview.security.issue-unknown-globals", {
                               "names": root.globalNamesText(issue.names)
                             });
        entry.actions.push({
          "label": I18n.tr("panels.umbriel.studioReview.security.action-remove-unknown"),
          "kind": "drop-globals",
          "payload": issue.names
        });
      }
      if (entry.text === "")
        continue;
      if (issue.code === "invalid-regex" && !Patterns.canRemovePattern(root.rule, issue.field, issue.pattern))
        entry.actions = [];
      if ((issue.code === "blocked-global" || issue.code === "unknown-globals") && !Patterns.canRemoveGlobals(root.rule, issue.names))
        entry.actions = [];
      rows.push(entry);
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

  ColumnLayout {
    id: scopeContent
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NIcon {
        icon: "shield-check"
        color: Luminous.accent
        pointSize: Style.fontSizeM
        Layout.alignment: Qt.AlignTop
        Accessible.ignored: true
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.studioReview.security.summary-title")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.studioReview.security.summary-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Repeater {
      model: root.scopeRows

      delegate: ColumnLayout {
        id: scopeRow
        required property var modelData

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: scopeRow.modelData.label
          pointSize: Style.fontSizeXS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: scopeRow.modelData.value
          pointSize: Style.fontSizeS
          color: scopeRow.modelData.tone === "error" ? HydraColor.mError : HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.security.validation-title")
        pointSize: Style.fontSizeXS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.issueEntries.length === 0
        text: I18n.tr("panels.umbriel.studioReview.security.validation-none")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.issueEntries

        delegate: ColumnLayout {
          id: issueEntry
          required property var modelData

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXS

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NIcon {
              icon: issueEntry.modelData.tone === "error" ? "alert-triangle" : "info-circle"
              color: root.toneColor(issueEntry.modelData.tone)
              pointSize: Style.fontSizeM
              Layout.alignment: Qt.AlignTop
              Accessible.ignored: true
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: issueEntry.modelData.text
              pointSize: Style.fontSizeS
              color: issueEntry.modelData.tone === "error" ? HydraColor.mError : HydraColor.mOnSurface
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          Flow {
            Layout.fillWidth: true
            Layout.leftMargin: Style.marginL
            spacing: Style.marginS
            visible: issueEntry.modelData.actions.length > 0 && root.canEdit

            Repeater {
              model: issueEntry.modelData.actions

              delegate: NButton {
                id: issueAction
                required property var modelData

                fontSize: Style.fontSizeS
                fontWeight: Style.fontWeightMedium
                outlined: true
                activeFocusOnTab: true
                text: issueAction.modelData.label
                onClicked: root.action(issueAction.modelData.kind, issueAction.modelData.payload)
              }
            }
          }
        }
      }
    }
  }
}
