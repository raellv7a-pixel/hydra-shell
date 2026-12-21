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
  readonly property var permissions: service.capturePermissions || []
  readonly property bool locked: service.captureBusy || service.captureMutating

  property string confirmTarget: ""
  property string confirmApplication: ""
  property string confirmCapabilities: ""
  property bool detailsExpanded: false

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: root.service.refreshCapture()

  function applicationName(permission) {
    const application = String(permission && permission.application ? permission.application : "").trim();
    if (!application)
      return I18n.tr("studioAccess.common-unidentified-app");
    return Shared.appName(application, root.desktopApps, application);
  }

  function capabilitiesLabel(mask) {
    const value = Number(mask) || 0;
    if ((value & 3) === 3)
      return I18n.tr("studioAccess.perm-capture-cap-both");
    if ((value & 1) === 1)
      return I18n.tr("studioAccess.perm-capture-cap-keyboard");
    if ((value & 2) === 2)
      return I18n.tr("studioAccess.perm-capture-cap-pointer");
    return I18n.tr("studioAccess.perm-capture-cap-unknown", {
                     "mask": value
                   });
  }

  function persistLabel(mode) {
    if (Number(mode) === 1)
      return I18n.tr("studioAccess.perm-capture-persist-lifetime");
    if (Number(mode) === 2)
      return I18n.tr("studioAccess.perm-capture-persist-until-revoked");
    return I18n.tr("studioAccess.perm-capture-persist-unknown", {
                     "mode": Number(mode) || 0
                   });
  }

  function capabilityIcon(mask) {
    return (Number(mask) & 1) === 0 && (Number(mask) & 2) === 2 ? "mouse" : "keyboard";
  }

  function askRevoke(permission) {
    const application = root.applicationName(permission);
    const capabilities = root.capabilitiesLabel(permission.capabilities);
    root.confirmTarget = String(permission.id || "");
    root.confirmApplication = application;
    root.confirmCapabilities = capabilities;
    confirmDialog.ask(I18n.tr("studioAccess.perm-capture-revoke-title"), I18n.tr("studioConsent.capture-revoke-body", {
                                                                                   "application": application,
                                                                                   "capabilities": capabilities
                                                                                 }), I18n.tr("studioAccess.perm-capture-revoke-action"), true);
  }

  function askRevokeAll() {
    root.confirmTarget = "all";
    root.confirmApplication = "";
    root.confirmCapabilities = "";
    confirmDialog.ask(I18n.tr("studioAccess.perm-capture-revoke-all-title"), I18n.tr("studioConsent.capture-revoke-all-body"), I18n.tr("studioAccess.perm-capture-revoke-all-action"), true);
  }

  function performConfirmed() {
    if (root.confirmTarget !== "")
      root.service.revokeCapture(root.confirmTarget);
    root.confirmTarget = "";
    root.confirmApplication = "";
    root.confirmCapabilities = "";
  }

  NSettingsSection {
    title: I18n.tr("studioConsent.capture-title")
    icon: "mouse"
    description: I18n.tr("studioConsent.capture-desc")

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NBusyIndicator {
          running: root.service.captureBusy || root.service.captureMutating
          visible: running
          size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
        }

        NText {
          Layout.fillWidth: true
          visible: root.service.captureBusy || root.service.captureMutating
          text: root.service.captureBusy ? I18n.tr("studioAccess.perm-capture-loading") : I18n.tr("studioAccess.perm-capture-working")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Item {
          Layout.fillWidth: true
          visible: !(root.service.captureBusy || root.service.captureMutating)
        }

        NButton {
          text: I18n.tr("studioAccess.common-refresh")
          icon: "refresh"
          outlined: true
          backgroundColor: HydraColor.mPrimary
          activeFocusOnTab: true
          enabled: !root.locked
          onClicked: root.service.refreshCapture()
        }

        NButton {
          text: I18n.tr("studioAccess.perm-capture-revoke-all")
          icon: "trash"
          outlined: true
          backgroundColor: HydraColor.mError
          activeFocusOnTab: true
          enabled: root.permissions.length > 0 && !root.locked
          onClicked: root.askRevokeAll()
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.captureError !== ""
        text: root.service.captureError
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.captureActionError !== ""
        text: root.service.captureActionError
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.captureMessage !== ""
        text: root.service.captureMessage
        color: HydraColor.mPrimary
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.service.captureLoaded && root.permissions.length === 0 && root.service.captureError === "" && !root.service.captureBusy
        text: I18n.tr("studioConsent.capture-empty")
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.permissions

        delegate: Rectangle {
          id: permissionCard
          required property var modelData
          required property int index

          Layout.fillWidth: true
          implicitHeight: permissionRow.implicitHeight + Style.marginM * 2
          radius: Style.radiusM
          color: HydraColor.mSurfaceContainerLow
          border.width: 0

          RowLayout {
            id: permissionRow
            anchors.fill: parent
            anchors.margins: Style.marginM
            spacing: Style.marginM

            NIcon {
              icon: root.capabilityIcon(permissionCard.modelData.capabilities)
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
                text: root.applicationName(permissionCard.modelData)
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                text: root.capabilitiesLabel(permissionCard.modelData.capabilities) + " · " + root.persistLabel(permissionCard.modelData.persist_mode)
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NButton {
              text: I18n.tr("studioAccess.common-revoke")
              icon: "trash"
              outlined: true
              backgroundColor: HydraColor.mError
              activeFocusOnTab: true
              Layout.alignment: Qt.AlignVCenter
              enabled: !root.locked
              onClicked: root.askRevoke(permissionCard.modelData)
            }
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioConsent.capture-note")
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
          text: I18n.tr("studioConsent.capture-details")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  UmbrielAccessConfirmDialog {
    id: confirmDialog
    onConfirmed: root.performConfirmed()
  }
}
