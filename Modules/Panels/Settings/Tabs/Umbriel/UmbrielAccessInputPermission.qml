import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  readonly property var store: UmbrielStudioStore
  readonly property bool external: !!(root.store && root.store.isOwned("input.x11_input_allow"))
  readonly property bool locked: !root.store || !root.store.loaded || root.store.busy || root.external
  readonly property bool allowed: {
    const input = root.store && root.store.draft && typeof root.store.draft === "object" ? root.store.draft.input : null;
    return !!(input && typeof input === "object" && input.x11_input_allow === true);
  }

  property bool detailsExpanded: false

  Layout.fillWidth: true
  spacing: Style.marginL

  function setAllowed(value) {
    if (root.locked)
      return;
    root.store.set("input.x11_input_allow", value);
  }

  NSettingsSection {
    title: I18n.tr("studioConsent.x11-title")
    icon: "device-desktop"
    description: I18n.tr("studioConsent.x11-desc")

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NToggle {
        Layout.fillWidth: true
        label: I18n.tr("studioConsent.x11-label")
        description: I18n.tr("studioConsent.x11-allow-desc")
        checked: root.allowed
        enabled: !root.locked
        onToggled: checked => {
          if (checked) {
            confirmDialog.ask(I18n.tr("studioConsent.x11-confirm-title"), I18n.tr("studioConsent.x11-confirm-body"), I18n.tr("studioConsent.x11-confirm-action"), true);
          } else {
            root.setAllowed(false);
          }
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.allowed && !root.external
        text: I18n.tr("studioConsent.x11-on-notice")
        color: HydraColor.mTertiary
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightMedium
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.AlertMessage
      }

      NText {
        Layout.fillWidth: true
        visible: root.external
        text: I18n.tr("studioConsent.x11-external")
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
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
          text: I18n.tr("studioConsent.x11-details")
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
    onConfirmed: root.setAllowed(true)
  }
}
