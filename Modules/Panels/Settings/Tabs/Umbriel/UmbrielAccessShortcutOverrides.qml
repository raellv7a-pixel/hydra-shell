pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "UmbrielAccessShared.js" as Shared
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  readonly property var store: UmbrielStudioStore
  readonly property var desktopApps: (typeof DesktopEntries !== "undefined" ? DesktopEntries.applications.values : []) || []
  readonly property var draftMap: {
    const value = root.store && root.store.draft && typeof root.store.draft === "object" ? root.store.draft["global_shortcuts"] : undefined;
    return value && typeof value === "object" && !Array.isArray(value) ? value : ({});
  }
  readonly property var overrideGroups: {
    const result = [];
    for (const application of Object.keys(root.draftMap)) {
      const entriesMap = root.draftMap[application];
      if (!entriesMap || typeof entriesMap !== "object" || Array.isArray(entriesMap))
        continue;
      const entries = [];
      for (const id of Object.keys(entriesMap)) {
        const value = entriesMap[id];
        entries.push({
                       "id": id,
                       "chord": typeof value === "string" ? value : "",
                       "description": root.runtimeDescription(application, id)
                     });
      }
      if (entries.length > 0)
        result.push({
                      "application": application,
                      "entries": entries
                    });
    }
    return result;
  }
  readonly property bool external: {
    if (!root.store)
      return false;
    if (root.store.isOwned("global_shortcuts"))
      return true;
    return typeof root.store.ownersFor === "function" && root.store.ownersFor(["global_shortcuts"]).length > 0;
  }
  readonly property bool locked: !root.store || !root.store.loaded || root.store.busy || root.external
  readonly property bool canEdit: !root.locked
  readonly property var runtimeApplications: {
    const apps = UmbrielAccessService.shortcutApplications || [];
    return apps.filter(app => app && String(app.application || "") !== "");
  }
  readonly property var applicationChoices: {
    const choices = [
            {
              "key": "",
              "name": I18n.tr("studioAccess.overrides-choose-app")
            }
          ];
    for (const app of root.runtimeApplications)
      choices.push({
                     "key": String(app.application),
                     "name": root.applicationName(app.application)
                   });
    return choices;
  }
  readonly property var chosenShortcuts: {
    const application = root.chosenApplication;
    if (!application)
      return [];
    for (const app of root.runtimeApplications) {
      if (app && app.application === application)
        return Array.isArray(app.shortcuts) ? app.shortcuts : [];
    }
    return [];
  }
  readonly property var chosenShortcutRow: {
    for (const row of root.chosenShortcuts) {
      if (row && row.id === root.chosenShortcutId)
        return row;
    }
    return null;
  }
  readonly property string currentChord: root.chosenShortcutRow ? (root.chosenShortcutRow.trigger || "") : ""
  readonly property bool existingOverride: {
    const entries = root.draftMap[root.chosenApplication];
    return !!(root.chosenApplication !== "" && root.chosenShortcutId !== "" && entries && typeof entries === "object" && Object.prototype.hasOwnProperty.call(entries, root.chosenShortcutId));
  }
  readonly property var shortcutChoices: {
    const choices = [
            {
              "key": "",
              "name": I18n.tr("studioAccess.overrides-choose-shortcut")
            }
          ];
    for (const row of root.chosenShortcuts) {
      if (!row || !row.id)
        continue;
      const title = row.description ? String(row.description) : String(row.id);
      const trigger = row.trigger ? " — " + row.trigger : "";
      choices.push({
                     "key": String(row.id),
                     "name": title + trigger
                   });
    }
    return choices;
  }

  property string chosenApplication: ""
  property string chosenApplicationLabel: ""
  property string chosenShortcutId: ""
  property string newChord: ""
  property bool chordTouched: false
  property bool pickerOpen: false
  property string feedback: ""
  property bool detailsExpanded: false

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: {
    if (!UmbrielAccessService.shortcutsLoaded && !UmbrielAccessService.shortcutsBusy)
      UmbrielAccessService.refreshShortcuts();
  }

  function applicationName(application, fallback) {
    const id = String(application || "");
    if (!id)
      return I18n.tr("studioAccess.common-unidentified-app");
    return Shared.appName(id, root.desktopApps, fallback || id);
  }

  function runtimeShortcutsFor(application) {
    if (!application)
      return [];
    for (const app of root.runtimeApplications) {
      if (app && app.application === application)
        return Array.isArray(app.shortcuts) ? app.shortcuts : [];
    }
    return [];
  }

  function runtimeDescription(application, id) {
    for (const row of root.runtimeShortcutsFor(application)) {
      if (row && row.id === id && row.description)
        return String(row.description);
    }
    return "";
  }

  function writeMap(nextMap) {
    if (!root.canEdit)
      return;
    root.store.set("global_shortcuts", Object.keys(nextMap).length > 0 ? nextMap : undefined);
  }

  function setOverride(application, id, chord) {
    if (!root.canEdit || !application || !id)
      return;
    const next = Shared.clone(root.draftMap);
    if (!next[application] || typeof next[application] !== "object" || Array.isArray(next[application]))
      next[application] = {};
    next[application][id] = String(chord || "");
    root.feedback = I18n.tr("studioConsent.overrides-updated");
    root.writeMap(next);
  }

  function removeOverride(application, id) {
    if (!root.canEdit)
      return;
    const next = Shared.clone(root.draftMap);
    if (!next[application] || typeof next[application] !== "object" || Array.isArray(next[application]))
      return;
    delete next[application][id];
    if (Object.keys(next[application]).length === 0)
      delete next[application];
    root.feedback = I18n.tr("studioConsent.overrides-removed");
    root.writeMap(next);
  }

  function removeApplicationOverrides(application) {
    if (!root.canEdit)
      return;
    const next = Shared.clone(root.draftMap);
    delete next[application];
    root.feedback = I18n.tr("studioConsent.overrides-removed");
    root.writeMap(next);
  }

  function chooseApplication(id, label) {
    root.chosenApplication = String(id || "");
    root.chosenApplicationLabel = String(label || "");
    root.chosenShortcutId = "";
    root.newChord = "";
    root.chordTouched = false;
    root.pickerOpen = false;
    root.feedback = "";
  }

  function chooseShortcut(id) {
    root.chosenShortcutId = String(id || "");
    root.chordTouched = false;
    root.feedback = "";
    let current = "";
    for (const row of root.chosenShortcuts) {
      if (row && row.id === root.chosenShortcutId) {
        current = row.trigger || "";
        break;
      }
    }
    root.newChord = current;
  }

  function canAddOverride() {
    return root.canEdit && root.chosenApplication !== "" && root.chosenShortcutId !== "" && !root.existingOverride && root.chordTouched && root.newChord !== root.currentChord;
  }

  function addOverride() {
    if (!root.canAddOverride())
      return;
    const application = root.chosenApplication;
    const id = root.chosenShortcutId;
    const chord = root.newChord;
    root.setOverride(application, id, chord);
    root.chosenShortcutId = "";
    root.newChord = "";
    root.chordTouched = false;
    root.feedback = I18n.tr("studioConsent.overrides-added");
  }

  NSettingsSection {
    title: I18n.tr("studioConsent.overrides-title")
    icon: "adjustments"
    description: I18n.tr("studioConsent.overrides-desc")

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NBusyIndicator {
          running: UmbrielAccessService.shortcutsBusy
          visible: running
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NText {
          Layout.fillWidth: true
          visible: UmbrielAccessService.shortcutsBusy
          text: I18n.tr("studioAccess.perm-shortcuts-loading")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Item {
          Layout.fillWidth: true
          visible: !UmbrielAccessService.shortcutsBusy
        }

        NButton {
          text: I18n.tr("studioAccess.common-refresh")
          icon: "refresh"
          outlined: true
          backgroundColor: HydraColor.mPrimary
          activeFocusOnTab: true
          enabled: !UmbrielAccessService.shortcutsBusy
          onClicked: UmbrielAccessService.refreshShortcuts()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.external
        text: I18n.tr("studioConsent.overrides-external")
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: UmbrielAccessService.shortcutsError !== ""
        text: UmbrielAccessService.shortcutsError
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.overrideGroups.length === 0
        text: I18n.tr("studioConsent.overrides-empty")
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.overrideGroups

        delegate: Rectangle {
          id: overrideGroupCard
          required property var modelData

          Layout.fillWidth: true
          implicitHeight: overrideGroupColumn.implicitHeight + Style.marginM * 2
          radius: Style.radiusM
          color: HydraColor.mSurfaceContainerLow
          border.width: 0

          ColumnLayout {
            id: overrideGroupColumn
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginM

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginM

              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginXXS

                NText {
                  Layout.fillWidth: true
                  text: root.applicationName(overrideGroupCard.modelData.application)
                  color: HydraColor.mOnSurface
                  pointSize: Style.fontSizeM
                  font.weight: Style.fontWeightSemiBold
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                NText {
                  Layout.fillWidth: true
                  text: String(overrideGroupCard.modelData.application)
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeXXS
                  family: Settings.data.ui.fontFixed
                  wrapMode: Text.WrapAnywhere
                  elide: Text.ElideNone
                }
              }

              NButton {
                visible: overrideGroupCard.modelData.entries.length > 1
                text: I18n.tr("studioAccess.overrides-remove-app")
                icon: "trash"
                outlined: true
                backgroundColor: HydraColor.mError
                activeFocusOnTab: true
                enabled: root.canEdit
                onClicked: root.removeApplicationOverrides(overrideGroupCard.modelData.application)
              }
            }

            Repeater {
              model: overrideGroupCard.modelData.entries

              delegate: ColumnLayout {
                id: overrideEntry
                required property var modelData

                Layout.fillWidth: true
                spacing: Style.marginS

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Style.marginM

                  ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Style.marginXXS

                    NText {
                      Layout.fillWidth: true
                      text: overrideEntry.modelData.description ? String(overrideEntry.modelData.description) : String(overrideEntry.modelData.id)
                      color: HydraColor.mOnSurface
                      pointSize: Style.fontSizeM
                      font.weight: Style.fontWeightMedium
                      wrapMode: Text.WordWrap
                      elide: Text.ElideNone
                    }

                    NText {
                      Layout.fillWidth: true
                      visible: String(overrideEntry.modelData.description || "") !== ""
                      text: String(overrideEntry.modelData.id)
                      color: HydraColor.mOnSurfaceVariant
                      pointSize: Style.fontSizeXXS
                      family: Settings.data.ui.fontFixed
                      wrapMode: Text.WrapAnywhere
                      elide: Text.ElideNone
                    }
                  }

                  NButton {
                    text: I18n.tr("studioAccess.common-remove")
                    icon: "trash"
                    outlined: true
                    backgroundColor: HydraColor.mError
                    activeFocusOnTab: true
                    enabled: root.canEdit
                    onClicked: root.removeOverride(overrideGroupCard.modelData.application, overrideEntry.modelData.id)
                  }
                }

                UmbrielAccessChordField {
                  Layout.fillWidth: true
                  label: I18n.tr("studioConsent.overrides-binding-label")
                  description: I18n.tr("studioConsent.overrides-binding-desc")
                  value: overrideEntry.modelData.chord
                  emptyText: I18n.tr("studioAccess.overrides-disabled")
                  allowClear: true
                  enabled: root.canEdit
                  onCaptured: chord => root.setOverride(overrideGroupCard.modelData.application, overrideEntry.modelData.id, chord)
                  onCleared: root.setOverride(overrideGroupCard.modelData.application, overrideEntry.modelData.id, "")
                }
              }
            }
          }
        }
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioConsent.overrides-add-heading")
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NComboBox {
        Layout.fillWidth: true
        label: I18n.tr("studioAccess.overrides-application-label")
        description: I18n.tr("studioAccess.overrides-application-description")
        model: root.applicationChoices
        currentKey: {
          for (const choice of root.applicationChoices) {
            if (choice.key === root.chosenApplication)
              return root.chosenApplication;
          }
          return "";
        }
        enabled: root.canEdit
        onSelected: key => root.chooseApplication(key, "")
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          visible: root.chosenApplication !== ""
          text: I18n.tr("studioAccess.overrides-picked-app", {
                          "application": root.applicationName(root.chosenApplication, root.chosenApplicationLabel)
                        })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          text: root.pickerOpen ? I18n.tr("studioAccess.common-close") : I18n.tr("studioConsent.overrides-pick-app")
          icon: root.pickerOpen ? "x" : "search"
          outlined: true
          backgroundColor: HydraColor.mPrimary
          activeFocusOnTab: true
          enabled: root.canEdit
          onClicked: root.pickerOpen = !root.pickerOpen
        }
      }

      Loader {
        Layout.fillWidth: true
        active: root.pickerOpen && root.canEdit
        visible: active
        sourceComponent: pickerComponent
      }

      NText {
        Layout.fillWidth: true
        visible: root.chosenApplication !== "" && root.chosenShortcuts.length === 0
        text: I18n.tr("studioConsent.overrides-no-shortcuts")
        color: HydraColor.mTertiary
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NComboBox {
        visible: root.chosenShortcuts.length > 0
        Layout.fillWidth: true
        label: I18n.tr("studioAccess.overrides-shortcut-label")
        description: I18n.tr("studioConsent.overrides-shortcut-desc")
        model: root.shortcutChoices
        currentKey: root.chosenShortcutId
        enabled: root.canEdit && root.chosenShortcuts.length > 0
        onSelected: key => root.chooseShortcut(key)
      }

      NText {
        Layout.fillWidth: true
        visible: root.chosenShortcutRow !== null
        text: root.currentChord !== "" ? I18n.tr("studioConsent.overrides-current-chord", {
                                                   "chord": root.currentChord
                                                 }) : I18n.tr("studioConsent.overrides-current-none")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.existingOverride
        text: I18n.tr("studioConsent.overrides-existing-hint")
        color: HydraColor.mTertiary
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielAccessChordField {
        visible: root.chosenShortcutRow !== null && !root.existingOverride
        Layout.fillWidth: true
        label: I18n.tr("studioAccess.overrides-new-chord-label")
        description: I18n.tr("studioConsent.overrides-new-chord-desc")
        value: root.newChord
        emptyText: I18n.tr("studioAccess.overrides-disabled")
        allowClear: true
        enabled: root.canEdit
        onCaptured: chord => {
          root.newChord = chord;
          root.chordTouched = true;
        }
        onCleared: {
          root.newChord = "";
          root.chordTouched = true;
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          visible: root.feedback !== ""
          text: root.feedback
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Item {
          Layout.fillWidth: true
          visible: root.feedback === ""
        }

        NButton {
          text: I18n.tr("studioAccess.overrides-add-action")
          icon: "plus"
          activeFocusOnTab: true
          enabled: root.canAddOverride()
          onClicked: root.addOverride()
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioConsent.overrides-note")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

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
          text: I18n.tr("studioConsent.overrides-details")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  Component {
    id: pickerComponent

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      UmbrielTargetPicker {
        Layout.fillWidth: true
        onPicked: (appId, desktopId, label, windowId) => {
          const id = String(appId || "") || Shared.stripDesktop(String(desktopId || ""));
          if (id)
            root.chooseApplication(id, label);
        }
      }
    }
  }
}
