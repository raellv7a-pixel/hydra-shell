pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "SettingsPendingChanges.js" as Pending
import "Tabs/Umbriel" as UmbrielTabs
import "Tabs/Umbriel/Chords.js" as Chords

// Compact Luminous pending-changes bar for the three native Umbriel stores.
// Each dirty store gets its own row and its own Save/Revert actions.
ColumnLayout {
  id: root

  readonly property bool hasPending: UmbrielStudioStore.dirty || UmbrielSettingsStore.dirty || UmbrielKeybindStore.dirty || UmbrielStudioStore.outputPending

  readonly property var studioTransaction: UmbrielStudioStore.outputTransaction || null
  readonly property bool studioTransactionPending: UmbrielStudioStore.outputPending === true
  readonly property bool studioTransactionConfirming: UmbrielStudioStore.outputConfirming === true
  readonly property bool studioTransactionFailed: UmbrielStudioStore.outputRollbackFailed === true
  readonly property bool studioTransactionBusy: UmbrielStudioStore.busy
  readonly property string studioTransactionError: {
    const value = UmbrielStudioStore.transactionError || (root.studioTransaction ? root.studioTransaction.error : "");
    return value ? String(value) : "";
  }
  readonly property string studioTransactionOutputs: {
    const list = root.studioTransaction && Array.isArray(root.studioTransaction.changedOutputs)
      ? root.studioTransaction.changedOutputs : [];
    return list.join(", ");
  }

  readonly property var studioLabels: ({
    "areas": Pending.studioAreaLabels().areas,
    "revert": "studio.page.revert",
    "save": "studio.page.save",
    "validating": "studio.page.validating"
  })

  readonly property var settingsLabels: ({
    "areas": {
      "overview": "panels.umbriel.tab-overview",
      "workspaces": "panels.umbriel.tab-workspaces",
      "input": "settings.sidebar.focus",
      "screencast": "settings.sidebar.sharing",
      "hot_corners": "panels.umbriel.tab-corners"
    },
    "revert": "panels.umbriel.revert",
    "save": "panels.umbriel.save",
    "validating": "panels.umbriel.validating"
  })

  readonly property var keybindLabels: ({
    "areas": {
      "version": "settings.sidebar.shortcuts",
      "overrides": "settings.sidebar.global",
      "custom": "settings.sidebar.custom"
    },
    "revert": "panels.umbriel.keybind-revert",
    "save": "panels.umbriel.keybind-save",
    "validating": "panels.umbriel.validating"
  })

  readonly property bool keybindConflicted: {
    if (!UmbrielKeybindStore.dirty)
      return false;
    return UmbrielKeybindStore.hasConflicts;
  }

  readonly property bool keybindInvalid: {
    if (!UmbrielKeybindStore.dirty)
      return false;
    return UmbrielKeybindStore.rows.some(row => !Chords.normalize(row.chord) || !row.action || !row.label
      || !Chords.isValidSubmap(row.submap || "")
      || !Chords.isValidRelease(row.release || "")
      || !Chords.releaseAllowedForChord(row.release || "", row.chord));
  }

  property int confirmIndex: -1

  function storeAt(index) {
    if (index === 0)
      return UmbrielStudioStore;
    if (index === 1)
      return UmbrielSettingsStore;
    if (index === 2)
      return UmbrielKeybindStore;
    return null;
  }

  function changedAreas(store, labels) {
    if (!store || store.dirty !== true)
      return [];
    const draft = store.draft && typeof store.draft === "object" ? store.draft : ({});
    const committed = store.committed && typeof store.committed === "object" ? store.committed : ({});
    const map = labels && typeof labels === "object" ? labels : ({});
    return Pending.changedAreas(draft, committed, map, key => I18n.tr(String(key)));
  }

  function risksFor(store) {
    if (!store || store.dirty !== true)
      return [];
    const draft = store.draft && typeof store.draft === "object" ? store.draft : ({});
    const committed = store.committed && typeof store.committed === "object" ? store.committed : ({});
    return Pending.risks(draft, committed);
  }

  function pendingText(areas) {
    const value = areas && areas.length > 0
      ? areas.join(", ")
      : I18n.tr("panels.umbriel.pending.unknown-area");
    return I18n.tr("panels.umbriel.pending.summary", { "areas": value });
  }

  function confirmationBody(risks) {
    const paragraphs = [];
    for (const key of Pending.riskMessageKeys(risks))
      paragraphs.push(I18n.tr(key));
    return paragraphs.join("\n\n");
  }

  function saveStore(index) {
    const store = root.storeAt(index);
    if (!store || store.loaded !== true || store.dirty !== true || store.busy === true)
      return;
    if (index === 0 && store.outputPending === true)
      return;
    if (store.externallyOwned === true)
      return;
    if (index === 2 && (root.keybindConflicted || root.keybindInvalid))
      return;
    store.save();
  }

  function requestSave(index) {
    const store = root.storeAt(index);
    if (!store || store.loaded !== true || store.dirty !== true || store.busy === true)
      return;
    if (index === 0 && store.outputPending === true)
      return;
    if (store.externallyOwned === true)
      return;
    if (index === 2 && (root.keybindConflicted || root.keybindInvalid))
      return;
    const storeRisks = index === 0 ? root.risksFor(store) : [];
    if (storeRisks.length === 0) {
      store.save();
      return;
    }
    root.confirmIndex = index;
    confirmDialog.ask(
      I18n.tr("panels.umbriel.pending.confirm-title"),
      root.confirmationBody(storeRisks),
      I18n.tr("panels.umbriel.pending.confirm-action"),
      true
    );
  }

  function finishConfirmed() {
    const index = root.confirmIndex;
    root.confirmIndex = -1;
    if (index >= 0)
      root.saveStore(index);
  }

  function finishCancelled() {
    root.confirmIndex = -1;
  }

  Layout.fillWidth: true
  visible: root.hasPending
  spacing: Style.marginS

  NBox {
    Layout.fillWidth: true
    luminous: true
    implicitHeight: barContent.implicitHeight + Style.margin2M

    ColumnLayout {
      id: barContent
      anchors.fill: parent
      anchors.margins: Style.marginM
      spacing: Style.marginS

      Rectangle {
        id: outputTransactionCard
        Layout.fillWidth: true
        visible: root.studioTransactionPending
        Layout.preferredHeight: outputTransactionLayout.implicitHeight + Style.margin2M
        color: root.studioTransactionFailed ? Qt.alpha(HydraColor.mError, 0.14) : Qt.alpha(HydraColor.mPrimary, 0.14)
        border.color: root.studioTransactionFailed ? HydraColor.mError : HydraColor.mPrimary
        border.width: Style.borderS
        radius: Style.radiusM

        GridLayout {
          id: outputTransactionLayout
          columns: width < Math.round(620 * Style.uiScaleRatio) ? 1 : 4
          columnSpacing: Style.marginM
          rowSpacing: Style.marginM
          anchors.fill: parent
          anchors.margins: Style.marginM

          NIcon {
            Layout.alignment: Qt.AlignTop
            icon: root.studioTransactionFailed ? "alert-triangle" : "alert-circle"
            color: root.studioTransactionFailed ? HydraColor.mError : HydraColor.mPrimary
            pointSize: Style.fontSizeL
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              visible: !root.studioTransactionFailed
              text: I18n.tr("panels.umbriel.output-rollback.title")
              font.weight: Style.fontWeightBold
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: !root.studioTransactionFailed
              text: I18n.tr("panels.umbriel.output-rollback.countdown", {
                              "seconds": Math.max(0, UmbrielStudioStore.confirmationRemainingSeconds)
                            })
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: !root.studioTransactionFailed && root.studioTransactionOutputs !== ""
              text: I18n.tr("panels.umbriel.output-rollback.outputs", {
                              "outputs": root.studioTransactionOutputs
                            })
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: root.studioTransactionFailed
              text: I18n.tr("panels.umbriel.output-rollback.failed-title")
              font.weight: Style.fontWeightBold
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              visible: root.studioTransactionFailed || root.studioTransactionError !== ""
              textFormat: Text.PlainText
              text: root.studioTransactionFailed
                ? I18n.tr("panels.umbriel.output-rollback.failed-body", {
                            "error": root.studioTransactionError || I18n.tr("panels.umbriel.output-rollback.failed-unknown")
                          })
                : root.studioTransactionError
              color: HydraColor.mError
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
              Accessible.role: Accessible.AlertMessage
            }
          }

          NButton {
            Layout.fillWidth: outputTransactionLayout.columns === 1
            Layout.alignment: Qt.AlignVCenter
            visible: !root.studioTransactionFailed
            text: I18n.tr("panels.umbriel.output-rollback.keep-action", {
                            "seconds": Math.max(0, UmbrielStudioStore.confirmationRemainingSeconds)
                          })
            icon: "check"
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeM
            backgroundColor: HydraColor.mPrimary
            textColor: HydraColor.mOnPrimary
            enabled: root.studioTransactionConfirming && !root.studioTransactionBusy
            onClicked: UmbrielStudioStore.confirmOutputChanges()
          }

          NButton {
            Layout.fillWidth: outputTransactionLayout.columns === 1
            Layout.alignment: Qt.AlignVCenter
            visible: !root.studioTransactionFailed
            text: I18n.tr("panels.umbriel.output-rollback.rollback-action")
            icon: "arrow-back"
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeM
            backgroundColor: HydraColor.mError
            textColor: HydraColor.mOnError
            enabled: !root.studioTransactionBusy
            onClicked: UmbrielStudioStore.rollbackOutputChanges()
          }

          NButton {
            Layout.fillWidth: outputTransactionLayout.columns === 1
            Layout.alignment: Qt.AlignVCenter
            visible: root.studioTransactionFailed
            text: I18n.tr("panels.umbriel.output-rollback.retry-action")
            icon: "refresh"
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeM
            backgroundColor: HydraColor.mError
            textColor: HydraColor.mOnError
            enabled: !root.studioTransactionBusy
            onClicked: UmbrielStudioStore.rollbackOutputChanges()
          }
        }
      }

      Repeater {
        model: 3

        delegate: ColumnLayout {
          id: row

          required property int index
          readonly property var store: root.storeAt(row.index)
          readonly property var labels: row.index === 0 ? root.studioLabels : row.index === 1 ? root.settingsLabels : root.keybindLabels
          readonly property bool guard: row.index !== 2 || (!root.keybindConflicted && !root.keybindInvalid)
          readonly property bool compact: row.width < Math.round(420 * Style.uiScaleRatio)

          readonly property bool dirty: !!row.store && row.store.dirty === true
          readonly property bool busy: !!row.store && row.store.busy === true
          readonly property bool outputPending: !!row.store && row.store.outputPending === true
          readonly property bool loaded: !!row.store && row.store.loaded === true
          readonly property bool externallyOwned: !!row.store && row.store.externallyOwned === true
          readonly property bool conflicted: row.dirty && !!row.store && row.store.hasConflicts === true
          readonly property string errorText: row.store && row.store.error ? String(row.store.error) : ""
          readonly property string ownersText: row.store && row.store.owners ? row.store.owners.join(", ") : ""
          readonly property var areas: {
            if (!row.dirty || !row.labels || !row.labels.areas)
              return [];
            return root.changedAreas(row.store, row.labels.areas);
          }
          readonly property string revertText: row.labels && row.labels.revert ? I18n.tr(row.labels.revert) : ""
          readonly property string saveText: row.labels && row.labels.save ? I18n.tr(row.labels.save) : ""
          readonly property string validatingText: row.labels && row.labels.validating ? I18n.tr(row.labels.validating) : ""

          Layout.fillWidth: true
          visible: row.dirty
          spacing: Style.marginXS

          GridLayout {
            Layout.fillWidth: true
            columns: row.compact ? 2 : 3
            columnSpacing: Style.marginS
            rowSpacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              Layout.columnSpan: row.compact ? 2 : 1
              Layout.alignment: Qt.AlignVCenter
              text: root.pendingText(row.areas)
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NButton {
              Layout.fillWidth: row.compact
              Layout.alignment: Qt.AlignVCenter
              text: row.revertText
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeM
              backgroundColor: HydraColor.mSurfaceContainerHigh
              textColor: HydraColor.mOnSurfaceVariant
              enabled: row.dirty && !row.busy && !row.externallyOwned
              onClicked: row.store.revert()
            }

            NButton {
              Layout.fillWidth: row.compact
              Layout.alignment: Qt.AlignVCenter
              text: row.busy ? row.validatingText : row.saveText
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeM
              enabled: row.loaded && row.dirty && !row.busy && row.guard && !row.externallyOwned && !row.outputPending
              onClicked: root.requestSave(row.index)
            }
          }

          NText {
            Layout.fillWidth: true
            visible: row.conflicted
            text: I18n.tr("panels.umbriel.keybind-conflicts-hint")
            color: HydraColor.mError
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            visible: row.dirty && row.externallyOwned
            text: I18n.tr("panels.umbriel.keybind-external-owned", { "owners": row.ownersText })
            color: HydraColor.mError
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            visible: row.errorText !== ""
            text: row.errorText
            color: HydraColor.mError
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            Accessible.role: Accessible.AlertMessage
          }
        }
      }
    }
  }

  UmbrielTabs.UmbrielAccessConfirmDialog {
    id: confirmDialog
    cancelLabel: I18n.tr("panels.umbriel.pending.cancel-action")
    onConfirmed: root.finishConfirmed()
    onCancelled: root.finishCancelled()
  }
}
