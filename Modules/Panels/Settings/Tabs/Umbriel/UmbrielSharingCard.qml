import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root
  Layout.fillWidth: true
  spacing: Style.marginM
  Component.onCompleted: PortalPickerSettingsStore.refresh()
  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.umbriel.sharing-use-hydra-label")
    description: I18n.tr("panels.umbriel.sharing-use-hydra-description")
    checked: PortalPickerSettingsStore.enabled
    enabled: PortalPickerSettingsStore.loaded && !PortalPickerSettingsStore.busy && !PortalPickerSettingsStore.externallyChanged
    onToggled: checked => PortalPickerSettingsStore.setEnabled(checked)
  }
  NText {
    Layout.fillWidth: true
    visible: PortalPickerSettingsStore.externallyChanged
    text: I18n.tr("panels.umbriel.sharing-external-changed", {
                    "chooser": PortalPickerSettingsStore.chooser
                  })
    color: HydraColor.mError
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
  NText {
    Layout.fillWidth: true
    visible: PortalPickerSettingsStore.error !== ""
    text: PortalPickerSettingsStore.error
    color: HydraColor.mError
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.umbriel.sharing-indicator-label")
    description: I18n.tr("panels.umbriel.sharing-indicator-description")
    checked: Settings.data.umbriel.showSharingControls
    onToggled: checked => Settings.data.umbriel.showSharingControls = checked
  }
  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.umbriel.sharing-confirm-label")
    description: I18n.tr("panels.umbriel.sharing-confirm-description")
    checked: !(UmbrielSettingsStore.draft.screencast?.disable_dynamic_confirmation ?? false)
    enabled: UmbrielSettingsStore.loaded && !UmbrielSettingsStore.busy && !UmbrielSettingsStore.isOwned("screencast")
    onToggled: checked => UmbrielSettingsStore.updateSharingConfirmation(checked)
  }
  NButton {
    text: I18n.tr("panels.umbriel.sharing-reload-portal")
    enabled: !PortalPickerSettingsStore.busy
    onClicked: PortalPickerSettingsStore.refresh()
  }
  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.sharing-scope-note")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
