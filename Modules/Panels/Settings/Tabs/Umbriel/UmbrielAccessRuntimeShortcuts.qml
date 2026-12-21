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

  readonly property var service: UmbrielAccessService
  readonly property var desktopApps: (typeof DesktopEntries !== "undefined" ? DesktopEntries.applications.values : []) || []
  readonly property var applications: service.shortcutApplications || []
  readonly property bool locked: service.shortcutsBusy || service.shortcutsMutating

  property string editingApplication: ""
  property var editValues: ({})
  property string confirmKind: ""
  property string confirmTarget: ""
  property string confirmApplicationLabel: ""
  property bool detailsExpanded: false

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: root.service.refreshShortcuts()

  onApplicationsChanged: {
    if (root.editingApplication !== "" && !root.applications.some(app => app.application === root.editingApplication)) {
      root.editingApplication = "";
      root.editValues = {};
    }
  }

  function displayName(application) {
    const id = String(application && application.application ? application.application : "");
    if (!id)
      return I18n.tr("studioAccess.common-unidentified-app");
    return Shared.appName(id, root.desktopApps, id);
  }

  function shortcutTitle(row) {
    if (row && row.description)
      return String(row.description);
    if (row && row.id)
      return String(row.id);
    return I18n.tr("studioAccess.common-unnamed");
  }

  function sourceLabel(source) {
    switch (source) {
    case "config":
      return I18n.tr("studioAccess.perm-shortcuts-source-config");
    case "stored":
      return I18n.tr("studioAccess.perm-shortcuts-source-stored");
    case "preferred":
      return I18n.tr("studioAccess.perm-shortcuts-source-preferred");
    default:
      return "";
    }
  }

  function conflictLabel(conflict) {
    switch (conflict) {
    case "in_use":
      return I18n.tr("studioAccess.perm-shortcuts-conflict-in-use");
    case "reserved":
      return I18n.tr("studioAccess.perm-shortcuts-conflict-reserved");
    case "disabled":
      return I18n.tr("studioAccess.perm-shortcuts-conflict-disabled");
    case "unassigned":
      return I18n.tr("studioAccess.perm-shortcuts-conflict-unassigned");
    default:
      return "";
    }
  }

  function conflictTone(conflict) {
    if (conflict === "in_use" || conflict === "reserved")
      return "error";
    if (conflict === "disabled" || conflict === "unassigned")
      return "warning";
    return "";
  }

  function metaText(row) {
    const parts = [];
    if (row.pending)
      parts.push(I18n.tr("studioAccess.perm-shortcuts-pending"));
    const source = root.sourceLabel(row.source);
    if (source !== "")
      parts.push(source);
    const conflict = root.conflictLabel(row.conflict);
    if (conflict !== "")
      parts.push(conflict);
    return parts.join(" · ");
  }

  function metaColor(row) {
    if (row.conflict === "in_use" || row.conflict === "reserved")
      return HydraColor.mError;
    if (row.pending || row.conflict === "disabled" || row.conflict === "unassigned")
      return HydraColor.mTertiary;
    return HydraColor.mOnSurfaceVariant;
  }

  function isEditable(row) {
    return !!row && !row.pending && row.source !== "config";
  }

  function editValue(row) {
    if (Object.prototype.hasOwnProperty.call(root.editValues, row.id))
      return root.editValues[row.id];
    return row.trigger || "";
  }

  function beginEdit(application) {
    const values = {};
    for (const row of application.shortcuts || [])
      values[row.id] = row.trigger || "";
    root.editValues = values;
    root.editingApplication = application.application;
  }

  function toggleEdit(application) {
    if (root.editingApplication === application.application) {
      root.editingApplication = "";
      root.editValues = {};
      return;
    }
    root.beginEdit(application);
  }

  function updateEdit(id, value) {
    const next = Object.assign({}, root.editValues);
    next[id] = value;
    root.editValues = next;
  }

  function changeCount(application) {
    if (!application || root.editingApplication !== application.application)
      return 0;
    let count = 0;
    for (const row of application.shortcuts || []) {
      if (root.isEditable(row) && root.editValue(row) !== (row.trigger || ""))
        count++;
    }
    return count;
  }

  function applyEdit(application) {
    const entries = [];
    for (const row of application.shortcuts || []) {
      if (root.isEditable(row) && root.editValue(row) !== (row.trigger || ""))
        entries.push({
                       "id": row.id,
                       "chord": root.editValue(row)
                     });
    }
    if (entries.length === 0)
      return;
    root.editingApplication = "";
    root.editValues = {};
    root.service.editShortcuts(application.application, entries);
  }

  function askRevoke(application) {
    const label = root.displayName(application);
    root.confirmKind = "app";
    root.confirmTarget = application.application;
    root.confirmApplicationLabel = label;
    confirmDialog.ask(I18n.tr("studioConsent.shortcuts-revoke-title"), I18n.tr("studioConsent.shortcuts-revoke-body", {
                                                                                  "application": label
                                                                                }), I18n.tr("studioConsent.shortcuts-revoke-action"), true);
  }

  function askRevokeAll() {
    root.confirmKind = "all";
    root.confirmTarget = "";
    root.confirmApplicationLabel = "";
    confirmDialog.ask(I18n.tr("studioConsent.shortcuts-revoke-all-title"), I18n.tr("studioConsent.shortcuts-revoke-all-body"), I18n.tr("studioConsent.shortcuts-revoke-all-action"), true);
  }

  function performConfirmed() {
    if (root.confirmKind === "app")
      root.service.revokeShortcutApplication(root.confirmTarget, root.confirmApplicationLabel);
    else if (root.confirmKind === "all")
      root.service.revokeAllShortcuts();
    root.confirmKind = "";
    root.confirmTarget = "";
    root.confirmApplicationLabel = "";
  }

  NSettingsSection {
    title: I18n.tr("studioConsent.shortcuts-title")
    icon: "keyboard"
    description: I18n.tr("studioConsent.shortcuts-desc")

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NBusyIndicator {
          running: root.service.shortcutsBusy || root.service.shortcutsMutating
          visible: running
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NText {
          Layout.fillWidth: true
          visible: root.service.shortcutsBusy || root.service.shortcutsMutating
          text: root.service.shortcutsBusy ? I18n.tr("studioAccess.perm-shortcuts-loading") : I18n.tr("studioAccess.perm-shortcuts-working")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Item {
          Layout.fillWidth: true
          visible: !(root.service.shortcutsBusy || root.service.shortcutsMutating)
        }

        NButton {
          text: I18n.tr("studioAccess.common-refresh")
          icon: "refresh"
          outlined: true
          backgroundColor: HydraColor.mPrimary
          activeFocusOnTab: true
          enabled: !root.locked
          onClicked: root.service.refreshShortcuts()
        }

        NButton {
          text: I18n.tr("studioAccess.perm-shortcuts-revoke-all")
          icon: "trash"
          outlined: true
          backgroundColor: HydraColor.mError
          activeFocusOnTab: true
          enabled: root.applications.length > 0 && !root.locked
          onClicked: root.askRevokeAll()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.shortcutsError !== ""
        text: root.service.shortcutsError
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.shortcutsActionError !== ""
        text: root.service.shortcutsActionError
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.shortcutsMessage !== ""
        text: root.service.shortcutsMessage
        color: HydraColor.mPrimary
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.shortcutsLoaded && root.applications.length === 0 && root.service.shortcutsError === "" && !root.service.shortcutsBusy
        text: I18n.tr("studioConsent.shortcuts-empty")
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.applications

        delegate: ColumnLayout {
          id: appDelegate
          required property var modelData

          Layout.fillWidth: true
          spacing: Style.marginS

          readonly property var app: modelData

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: appColumn.implicitHeight + Style.marginM * 2
            radius: Style.radiusM
            color: HydraColor.mSurfaceContainerLow
            border.width: 0

            ColumnLayout {
              id: appColumn
              anchors.fill: parent
              anchors.margins: Style.marginM
              spacing: Style.marginM

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.marginM

                NIcon {
                  icon: "keyboard"
                  color: HydraColor.mPrimary
                  pointSize: Style.fontSizeL
                  Layout.alignment: Qt.AlignTop
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: Style.marginXXS

                  NText {
                    Layout.fillWidth: true
                    text: root.displayName(appDelegate.app)
                    color: HydraColor.mOnSurface
                    pointSize: Style.fontSizeL
                    font.weight: Style.fontWeightSemiBold
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  NText {
                    Layout.fillWidth: true
                    visible: String(appDelegate.app.application || "") !== ""
                    text: String(appDelegate.app.application || "")
                    color: HydraColor.mOnSurfaceVariant
                    pointSize: Style.fontSizeXXS
                    family: Settings.data.ui.fontFixed
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideNone
                  }

                  NText {
                    Layout.fillWidth: true
                    text: appDelegate.app.live ? I18n.tr("studioConsent.shortcuts-live") : I18n.tr("studioConsent.shortcuts-remembered")
                    color: appDelegate.app.live ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
                    pointSize: Style.fontSizeXS
                    font.weight: Style.fontWeightMedium
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }
                }

                NButton {
                  text: root.editingApplication === appDelegate.app.application ? I18n.tr("studioAccess.common-close") : I18n.tr("studioAccess.perm-shortcuts-edit")
                  icon: root.editingApplication === appDelegate.app.application ? "x" : "adjustments"
                  outlined: true
                  backgroundColor: HydraColor.mPrimary
                  activeFocusOnTab: true
                  Layout.alignment: Qt.AlignTop
                  enabled: !root.locked
                  onClicked: root.toggleEdit(appDelegate.app)
                }

                NButton {
                  text: I18n.tr("studioAccess.common-revoke")
                  icon: "trash"
                  outlined: true
                  backgroundColor: HydraColor.mError
                  activeFocusOnTab: true
                  Layout.alignment: Qt.AlignTop
                  enabled: !root.locked
                  onClicked: root.askRevoke(appDelegate.app)
                }
              }

              Repeater {
                model: appDelegate.app.shortcuts || []

                delegate: ColumnLayout {
                  id: shortcutDelegate
                  required property var modelData

                  Layout.fillWidth: true
                  spacing: Style.marginS

                  readonly property var row: modelData
                  readonly property bool editing: root.editingApplication === appDelegate.app.application

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.marginM

                    ColumnLayout {
                      Layout.fillWidth: true
                      Layout.minimumWidth: 0
                      spacing: Style.marginXXS

                      NText {
                        Layout.fillWidth: true
                        text: root.shortcutTitle(shortcutDelegate.row)
                        color: HydraColor.mOnSurface
                        pointSize: Style.fontSizeM
                        font.weight: Style.fontWeightMedium
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                      }

                      NText {
                        Layout.fillWidth: true
                        visible: root.metaText(shortcutDelegate.row) !== ""
                        text: root.metaText(shortcutDelegate.row)
                        color: root.metaColor(shortcutDelegate.row)
                        pointSize: Style.fontSizeS
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                      }
                    }

                    Rectangle {
                      implicitWidth: Math.max(triggerText.implicitWidth + Style.marginM * 2, 60 * Style.uiScaleRatio)
                      implicitHeight: Math.round(Style.baseWidgetSize * 0.9 * Style.uiScaleRatio)
                      radius: Style.iRadiusS
                      color: HydraColor.mSurfaceContainerHigh
                      border.width: 0

                      NText {
                        id: triggerText
                        anchors.centerIn: parent
                        text: shortcutDelegate.row.trigger || I18n.tr("studioAccess.common-not-assigned")
                        color: shortcutDelegate.row.trigger ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
                        family: shortcutDelegate.row.trigger ? Settings.data.ui.fontFixed : Settings.data.ui.fontDefault
                        pointSize: Style.fontSizeS
                        font.weight: shortcutDelegate.row.trigger ? Style.fontWeightSemiBold : Style.fontWeightRegular
                      }
                    }
                  }

                  Loader {
                    Layout.fillWidth: true
                    active: shortcutDelegate.editing
                    visible: active
                    sourceComponent: shortcutEditor
                    onLoaded: {
                      if (item) {
                        item.rowData = Qt.binding(() => shortcutDelegate.row);
                        item.editable = Qt.binding(() => root.isEditable(shortcutDelegate.row));
                      }
                    }
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                visible: root.editingApplication === appDelegate.app.application
                spacing: Style.marginS

                NText {
                  Layout.fillWidth: true
                  text: root.changeCount(appDelegate.app) > 0 ? I18n.tr("studioConsent.shortcuts-edit-hint", {
                                                                          "count": root.changeCount(appDelegate.app)
                                                                        }) : I18n.tr("studioConsent.shortcuts-edit-hint-none")
                  color: HydraColor.mOnSurfaceVariant
                  pointSize: Style.fontSizeS
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                NButton {
                  text: I18n.tr("studioAccess.common-cancel")
                  outlined: true
                  backgroundColor: HydraColor.mOnSurfaceVariant
                  activeFocusOnTab: true
                  onClicked: root.toggleEdit(appDelegate.app)
                }

                NButton {
                  text: I18n.tr("studioAccess.perm-shortcuts-apply")
                  icon: "check"
                  activeFocusOnTab: true
                  enabled: root.changeCount(appDelegate.app) > 0 && !root.locked
                  onClicked: root.applyEdit(appDelegate.app)
                }
              }
            }
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioConsent.shortcuts-note")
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
          text: I18n.tr("studioConsent.shortcuts-details")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  Component {
    id: shortcutEditor

    ColumnLayout {
      id: editorRoot

      property var rowData: ({
                               "id": "",
                               "description": "",
                               "pending": false,
                               "source": "none"
                             })
      property bool editable: true

      Layout.fillWidth: true
      spacing: Style.marginS

      UmbrielAccessChordField {
        visible: editorRoot.editable
        Layout.fillWidth: true
        label: I18n.tr("studioConsent.shortcuts-binding-label", {
                         "shortcut": root.shortcutTitle(editorRoot.rowData)
                       })
        description: I18n.tr("studioConsent.shortcuts-binding-desc")
        value: root.editValue(editorRoot.rowData)
        emptyText: I18n.tr("studioAccess.common-not-assigned")
        onCaptured: chord => root.updateEdit(editorRoot.rowData.id, chord)
        onCleared: root.updateEdit(editorRoot.rowData.id, "")
      }

      NText {
        Layout.fillWidth: true
        visible: !editorRoot.editable
        text: editorRoot.rowData.pending ? I18n.tr("studioAccess.perm-shortcuts-pending-hint") : I18n.tr("studioAccess.perm-shortcuts-config-hint")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }

  UmbrielAccessConfirmDialog {
    id: confirmDialog
    onConfirmed: root.performConfirmed()
  }
}
