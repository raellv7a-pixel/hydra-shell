pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "UmbrielPadLogic.js" as PadLogic
import qs.Commons
import qs.Widgets

// Readable scope, inherited behavior and conflict summary for one scratchpad.
Rectangle {
  id: root

  property var controller: null
  property var pad: ({})
  property var diagnostics: ({})
  property bool padsEditable: false

  signal renameRequested()
  signal reviewRulesRequested()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: summaryContent.implicitHeight + Style.marginM * 2
  radius: Luminous.radius
  color: HydraColor.mSurfaceContainerLow

  readonly property string padName: root.pad ? String(root.pad.name ?? "") : ""
  readonly property var safeDiag: root.diagnostics && typeof root.diagnostics === "object"
                                    ? root.diagnostics : ({})
  readonly property var validationIssues: PadLogic.padValidation(root.pad, root.safeDiag)
  readonly property var summaryRows: root.buildSummaryRows()
  readonly property var issueRows: root.buildIssueRows()

  function appName(appId) {
    if (root.controller && typeof root.controller.appLabel === "function")
      return root.controller.appLabel(appId);
    return String(appId || "");
  }

  function toggleValue(value, defaultOn) {
    if (value === undefined)
      return I18n.tr(defaultOn ? "panels.umbriel.studioReview.pad.state-default-on"
                               : "panels.umbriel.studioReview.pad.state-default-off");
    return I18n.tr(value ? "panels.umbriel.studioReview.pad.state-on"
                         : "panels.umbriel.studioReview.pad.state-off");
  }

  function behaviorText() {
    const pad = root.pad || ({});
    const parts = [];
    parts.push(I18n.tr("panels.umbriel.studioReview.pad.behavior-item", {
                         "field": I18n.tr("panels.umbriel.studioReview.pad.behavior-modal"),
                         "value": root.toggleValue(pad.modal, true)
                       }));
    parts.push(I18n.tr("panels.umbriel.studioReview.pad.behavior-item", {
                         "field": I18n.tr("panels.umbriel.studioReview.pad.behavior-sticky"),
                         "value": root.toggleValue(pad.sticky, false)
                       }));
    parts.push(I18n.tr("panels.umbriel.studioReview.pad.behavior-item", {
                         "field": I18n.tr("panels.umbriel.studioReview.pad.behavior-proportional"),
                         "value": root.toggleValue(pad.proportional_size, false)
                       }));
    parts.push(I18n.tr("panels.umbriel.studioReview.pad.behavior-item", {
                         "field": I18n.tr("panels.umbriel.studioReview.pad.behavior-capture"),
                         "value": root.toggleValue(pad.capture_launches, true)
                       }));
    parts.push(I18n.tr("panels.umbriel.studioReview.pad.behavior-item", {
                         "field": I18n.tr("panels.umbriel.studioReview.pad.behavior-hide-empty"),
                         "value": root.toggleValue(pad.hide_when_empty, false)
                       }));
    return parts.join(" · ");
  }

  function layoutText() {
    const layout = PadLogic.padLayoutSummary(root.pad || ({}));
    if (layout.inherited && !layout.custom)
      return I18n.tr("panels.umbriel.studioReview.pad.scope-layout-inherit");
    if (layout.mode !== "") {
      let text = I18n.tr("studioRules.layout-mode-" + layout.mode);
      if (layout.custom)
        text += " · " + I18n.tr("panels.umbriel.studioReview.pad.scope-layout-extra");
      return text;
    }
    return I18n.tr("panels.umbriel.studioReview.pad.scope-layout-custom");
  }

  function spawnText() {
    const pad = root.pad || ({});
    const command = typeof pad.spawn_when_empty === "string" ? pad.spawn_when_empty : "";
    if (command === "")
      return I18n.tr("panels.umbriel.studioReview.pad.scope-spawn-none");
    const desktopId = PadLogic.desktopIdFromSpawn(command);
    if (desktopId !== "") {
      const app = root.controller && typeof root.controller.appLabelForDesktop === "function"
                  ? root.controller.appLabelForDesktop(desktopId) : desktopId;
      return I18n.tr("panels.umbriel.studioReview.pad.scope-spawn-app", { "app": app });
    }
    return I18n.tr("panels.umbriel.studioReview.pad.scope-spawn-custom", { "command": command });
  }

  function shortcutsText() {
    const diag = root.safeDiag;
    const managed = Array.isArray(diag.managedBindings) ? diag.managedBindings : [];
    const external = Array.isArray(diag.externalKeybinds) ? diag.externalKeybinds : [];
    const parts = [];
    if (managed.length > 0) {
      const chords = managed.map(item => String(item.chord || "")).filter(item => item !== "").join(" · ");
      if (chords !== "")
        parts.push(I18n.tr("panels.umbriel.studioReview.pad.scope-shortcuts-managed", { "chords": chords }));
    }
    if (external.length > 0) {
      const chords = external.map(item => String(item.chord || "")).filter(item => item !== "").join(" · ");
      if (chords !== "")
        parts.push(I18n.tr("panels.umbriel.studioReview.pad.scope-shortcuts-external", { "chords": chords }));
    }
    if (parts.length === 0)
      return I18n.tr("panels.umbriel.studioReview.pad.scope-shortcuts-none");
    return parts.join(" · ");
  }

  function liveScopeState() {
    if (!root.controller)
      return "unavailable";
    if (root.controller.liveAvailable)
      return "live";
    const store = root.controller.store;
    if (!store || typeof store !== "object")
      return "unavailable";
    const loaded = store.loaded === true;
    const busy = store.busy === true;
    const dirty = store.dirty === true;
    const error = typeof store.error === "string" ? store.error : "";
    if (!loaded)
      return error !== "" ? "error" : (busy ? "loading" : "unavailable");
    if (busy)
      return "busy";
    if (error !== "")
      return "error";
    if (dirty)
      return "draft";
    return "unavailable";
  }

  function liveScopeText() {
    const state = root.liveScopeState();
    if (state === "live") {
      const name = root.padName;
      const windows = Array.isArray(root.controller.liveWindows) ? root.controller.liveWindows : [];
      const count = name === "" ? 0 : windows.filter(window => window && window.scratchpad === name).length;
      return I18n.tr("panels.umbriel.studioReview.pad.scope-live-windows", { "count": String(count) });
    }
    if (state === "draft")
      return I18n.tr("panels.umbriel.studioReview.pad.scope-live-draft");
    if (state === "loading")
      return I18n.tr("panels.umbriel.padSummary.live-loading");
    if (state === "busy")
      return I18n.tr("panels.umbriel.padSummary.live-busy");
    if (state === "error")
      return I18n.tr("panels.umbriel.padSummary.live-error");
    return I18n.tr("panels.umbriel.padSummary.live-unavailable");
  }

  function buildSummaryRows() {
    const diag = root.safeDiag;
    const apps = Array.isArray(diag.apps) ? diag.apps : [];
    const appText = apps.length > 0
                    ? apps.map(item => root.appName(item && item.appId ? item.appId : "")).join(", ")
                    : I18n.tr("panels.umbriel.studioReview.pad.scope-no-apps");
    const liveText = root.liveScopeText();
    return [
      {
        "label": I18n.tr("panels.umbriel.studioReview.pad.scope-apps"),
        "value": appText
      },
      {
        "label": I18n.tr("panels.umbriel.studioReview.pad.scope-behavior"),
        "value": root.behaviorText()
      },
      {
        "label": I18n.tr("panels.umbriel.studioReview.pad.scope-layout-spawn"),
        "value": root.layoutText() + " · " + root.spawnText()
      },
      {
        "label": I18n.tr("panels.umbriel.studioReview.pad.scope-shortcuts"),
        "value": root.shortcutsText() + " · " + liveText
      }
    ];
  }

  function conflictDetail(conflicts) {
    const parts = [];
    for (const entry of conflicts) {
      if (!entry)
        continue;
      parts.push(I18n.tr("panels.umbriel.studioReview.pad.conflict-app-pair", {
                           "app": root.appName(entry.appId),
                           "pads": (entry.otherPads || []).join(", ")
                         }));
    }
    return parts.join("; ");
  }

  function buildIssueRows() {
    const rows = [];
    for (const issue of root.validationIssues) {
      let text = "";
      let action = "";
      if (issue.code === "empty-name") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-empty-name");
        action = "rename";
      } else if (issue.code === "reserved-name") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-reserved-name", { "name": issue.name });
        action = "rename";
      } else if (issue.code === "control-name") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-control-name");
        action = "rename";
      } else if (issue.code === "duplicate-name") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-duplicate-name");
        action = "rename";
      } else if (issue.code === "duplicate-apps") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-duplicate-apps", {
                         "apps": (issue.apps || []).map(appId => root.appName(appId)).join(", ")
                       });
        action = "rules";
      } else if (issue.code === "conflicting-apps") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-conflicting-apps", {
                         "apps": root.conflictDetail(issue.conflicts || [])
                       });
        action = "rules";
      } else if (issue.code === "external-rules") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-external-rules", {
                         "count": String(issue.count)
                       });
        action = "rules";
      } else if (issue.code === "external-keybinds") {
        text = I18n.tr("panels.umbriel.studioReview.pad.issue-external-keybinds", {
                         "chords": (issue.chords || []).join(" · ")
                       });
      }
      if (text === "")
        continue;
      rows.push({
        "tone": issue.tone,
        "text": text,
        "action": action,
        "actionLabel": action === "rename"
          ? I18n.tr("panels.umbriel.studioReview.pad.action-rename")
          : action === "rules"
            ? I18n.tr("panels.umbriel.studioReview.pad.action-review-rules")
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

  ColumnLayout {
    id: summaryContent
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NIcon {
        icon: "list-details"
        color: Luminous.accent
        pointSize: Style.fontSizeM
        Layout.alignment: Qt.AlignTop
        Accessible.ignored: true
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.pad.summary-title")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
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
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS
      visible: root.issueRows.length > 0

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.pad.conflicts-title")
        pointSize: Style.fontSizeXS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.issueRows

        delegate: RowLayout {
          id: issueRow
          required property var modelData

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NIcon {
            icon: issueRow.modelData.tone === "error" ? "alert-triangle" : "info-circle"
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
            visible: issueRow.modelData.action === "rename" && root.padsEditable
              || issueRow.modelData.action === "rules"
            fontSize: Style.fontSizeS
            fontWeight: Style.fontWeightMedium
            outlined: true
            enabled: issueRow.modelData.action === "rename" ? root.padsEditable : true
            text: issueRow.modelData.actionLabel
            onClicked: {
              if (issueRow.modelData.action === "rename")
                root.renameRequested();
              else if (issueRow.modelData.action === "rules")
                root.reviewRulesRequested();
            }
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.issueRows.length === 0
      text: I18n.tr("panels.umbriel.studioReview.pad.conflicts-none")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
