pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "UmbrielAccessPatterns.js" as Patterns
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  readonly property var store: UmbrielStudioStore
  readonly property var draft: (store && store.draft && typeof store.draft === "object") ? store.draft : ({})
  readonly property var rules: {
    const value = root.draft["security_context_rule"];
    return Array.isArray(value) ? value : [];
  }
  readonly property bool external: {
    if (!root.store)
      return false;
    if (root.store.isOwned("security_context_rule"))
      return true;
    return typeof root.store.ownersFor === "function" && root.store.ownersFor(["security_context_rule"]).length > 0;
  }
  readonly property bool locked: !root.store || !root.store.loaded || root.store.busy || root.external
  readonly property bool canEdit: !root.locked

  property bool newRuleOpen: false
  property var newRuleDraft: ({})
  property int pendingRemoveIndex: -1
  property string feedback: ""
  property bool detailsExpanded: false

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: UmbrielAccessService.ensureSources()

  onRulesChanged: {
    if (root.newRuleOpen && root.newRuleDraft && Object.keys(root.newRuleDraft).length === 0)
      root.newRuleOpen = false;
  }

  function beginAdd() {
    if (root.locked || root.newRuleOpen)
      return;
    root.newRuleDraft = {
      "match": {},
      "allow_globals": []
    };
    root.newRuleOpen = true;
    root.feedback = "";
  }

  function addRule(rule) {
    if (!root.canEdit || !Patterns.ruleValid(rule))
      return;
    const next = root.rules.concat([Patterns.cleanRule(rule)]);
    root.store.set("security_context_rule", next);
    root.newRuleOpen = false;
    root.newRuleDraft = ({});
    root.feedback = I18n.tr("studioConsent.sec-added");
  }

  function updateRule(index, updated) {
    if (!root.canEdit || index < 0 || index >= root.rules.length)
      return;
    const next = root.rules.slice();
    next[index] = updated;
    root.feedback = "";
    root.store.set("security_context_rule", next);
  }

  function removeRule(index) {
    if (!root.canEdit || index < 0 || index >= root.rules.length)
      return;
    const next = root.rules.slice();
    next.splice(index, 1);
    root.feedback = I18n.tr("studioConsent.sec-removed");
    root.store.set("security_context_rule", next.length > 0 ? next : undefined);
  }

  function askRemove(index) {
    if (!root.canEdit || index < 0 || index >= root.rules.length)
      return;
    root.pendingRemoveIndex = index;
    confirmDialog.ask(I18n.tr("studioConsent.sec-remove-title"), I18n.tr("studioConsent.sec-remove-body", {
                                                                           "n": index + 1
                                                                         }), I18n.tr("studioAccess.sec-remove-rule"), true);
  }

  function performConfirmed() {
    if (root.pendingRemoveIndex >= 0)
      root.removeRule(root.pendingRemoveIndex);
    root.pendingRemoveIndex = -1;
  }

  function cancelConfirmed() {
    root.pendingRemoveIndex = -1;
  }

  NSettingsSection {
    title: I18n.tr("studioConsent.sec-title")
    icon: "shield-lock"
    description: I18n.tr("studioConsent.sec-desc")

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NBusyIndicator {
          running: UmbrielAccessService.sourcesBusy
          visible: running
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NText {
          Layout.fillWidth: true
          visible: UmbrielAccessService.sourcesBusy
          text: I18n.tr("studioConsent.sec-loading")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Item {
          Layout.fillWidth: true
          visible: !UmbrielAccessService.sourcesBusy
        }

        NButton {
          visible: UmbrielAccessService.sourcesError !== "" || (!UmbrielAccessService.sourcesBusy && (!UmbrielAccessService.globalsCatalog || UmbrielAccessService.globalsCatalog.length === 0))
          text: I18n.tr("studioAccess.common-refresh")
          icon: "refresh"
          outlined: true
          backgroundColor: HydraColor.mPrimary
          activeFocusOnTab: true
          onClicked: UmbrielAccessService.ensureSources()
        }

        NButton {
          text: I18n.tr("studioAccess.sec-add-rule")
          icon: "plus"
          activeFocusOnTab: true
          enabled: root.canEdit && !root.newRuleOpen
          onClicked: root.beginAdd()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: UmbrielAccessService.sourcesError !== ""
        text: UmbrielAccessService.sourcesError
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.external
        text: I18n.tr("studioConsent.sec-external")
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.feedback !== ""
        text: root.feedback
        color: HydraColor.mPrimary
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielAccessSecuritySummary {
        Layout.fillWidth: true
        rules: root.rules
        catalog: UmbrielAccessService.globalsCatalog || []
      }

      NText {
        Layout.fillWidth: true
        visible: root.store && root.store.loaded && root.rules.length === 0 && !root.newRuleOpen && !root.external
        text: I18n.tr("studioConsent.sec-empty")
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.rules

        delegate: Rectangle {
          id: existingRuleCard
          required property var modelData
          required property int index

          Layout.fillWidth: true
          implicitHeight: ruleEditor.implicitHeight + Style.marginM * 2
          radius: Luminous.radius
          color: Luminous.surface
          border.width: 0

          UmbrielAccessRuleEditor {
            id: ruleEditor
            anchors.fill: parent
            anchors.margins: Style.marginM
            ruleIndex: existingRuleCard.index
            allRules: root.rules
            rule: existingRuleCard.modelData
            canEdit: root.canEdit
            onEdited: updated => root.updateRule(existingRuleCard.index, updated)
            onRemoved: root.askRemove(existingRuleCard.index)
          }
        }
      }

      Loader {
        Layout.fillWidth: true
        active: root.newRuleOpen
        visible: active
        sourceComponent: newRuleComponent
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          Layout.alignment: Qt.AlignLeft
          text: root.detailsExpanded ? I18n.tr("studioConsent.details-hide") : I18n.tr("studioConsent.details-show")
          icon: root.detailsExpanded ? "chevron-up" : "chevron-down"
          outlined: true
          backgroundColor: HydraColor.mOnSurfaceVariant
          activeFocusOnTab: true
          Accessible.checkable: true
          Accessible.checked: root.detailsExpanded
          onClicked: root.detailsExpanded = !root.detailsExpanded
        }

        NText {
          Layout.fillWidth: true
          visible: root.detailsExpanded
          text: I18n.tr("studioConsent.sec-details-1")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: root.detailsExpanded
          text: I18n.tr("studioConsent.sec-details-2")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  Component {
    id: newRuleComponent

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: newRuleEditor.implicitHeight + Style.marginM * 2
      radius: Luminous.radius
      color: Luminous.surface
      border.width: 0

      UmbrielAccessRuleEditor {
        id: newRuleEditor
        anchors.fill: parent
        anchors.margins: Style.marginM
        isNew: true
        ruleIndex: root.rules.length
        allRules: root.rules
        rule: root.newRuleDraft
        canEdit: root.canEdit
        onEdited: updated => root.newRuleDraft = updated
        onAdded: rule => root.addRule(rule)
        onCancelNew: {
          root.newRuleOpen = false;
          root.newRuleDraft = ({});
        }
      }
    }
  }

  UmbrielAccessConfirmDialog {
    id: confirmDialog
    onConfirmed: root.performConfirmed()
    onCancelled: root.cancelConfirmed()
  }
}
