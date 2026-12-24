import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets

ColumnLayout {
  id: root

  spacing: Style.marginM
  Layout.fillWidth: true

  NSettingsSection {
    title: I18n.tr("settings.content.availability")
    icon: "shield-lock"
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.security.polkit-agent-label")
      description: I18n.tr("panels.security.polkit-agent-description")
      checked: PolkitService.enabled
      onToggled: checked => {
        PolkitService.enabled = checked;
      }
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.placement")
    icon: "layout"
    visible: PolkitService.enabled

    NComboBox {
      Layout.fillWidth: true
      visible: PolkitService.enabled
      label: I18n.tr("panels.security.auth-position-label")
      description: I18n.tr("panels.security.auth-position-description")
      currentKey: PolkitService.position
      model: [
        {
          key: "center",
          name: I18n.tr("panels.security.auth-position-center")
        },
        {
          key: "attached",
          name: I18n.tr("panels.security.auth-position-attached")
        }
      ]
      onSelected: key => {
        PolkitService.position = key;
      }
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.feedback")
    icon: "keyboard"
    visible: PolkitService.enabled
    NToggle {
      Layout.fillWidth: true
      visible: PolkitService.enabled
      label: I18n.tr("panels.security.error-shake-label")
      description: I18n.tr("panels.security.error-shake-description")
      checked: PolkitService.errorShake
      onToggled: checked => {
        PolkitService.errorShake = checked;
      }
    }

    NToggle {
      Layout.fillWidth: true
      visible: PolkitService.enabled
      label: I18n.tr("panels.security.auto-focus-label")
      description: I18n.tr("panels.security.auto-focus-description")
      checked: PolkitService.autoFocus
      onToggled: checked => {
        PolkitService.autoFocus = checked;
      }
    }
  }
}
