import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root
  readonly property var settings: UmbrielSettingsStore
  readonly property var workspaces: settings.draft.workspaces || ({})
  Layout.fillWidth: true
  spacing: Style.marginXL
  enabled: settings.loaded && !settings.isOwned("workspaces") && !settings.busy

  UmbrielWorkspaceBehaviorPreview {
    Layout.fillWidth: true
    workspaces: root.workspaces
  }

  NSettingsSection {
    title: I18n.tr("panels.umbriel.workspaces-group-behavior")
    icon: "layout-grid"
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.workspaces-empty-above")
      description: I18n.tr("panels.umbriel.workspaces-empty-above-description")
      checked: root.workspaces.empty_above ?? false
      onToggled: checked => root.settings.updateWorkspaces("empty_above", checked)
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.workspaces-back-and-forth")
      description: I18n.tr("panels.umbriel.workspaces-back-and-forth-description")
      checked: root.workspaces.back_and_forth ?? false
      onToggled: checked => root.settings.updateWorkspaces("back_and_forth", checked)
    }
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.workspaces-cross-output")
      description: I18n.tr("panels.umbriel.workspaces-cross-output-description")
      model: [
        {
          key: "focus",
          name: I18n.tr("panels.umbriel.workspaces-cross-output-focus")
        },
        {
          key: "pull",
          name: I18n.tr("panels.umbriel.workspaces-cross-output-pull")
        }
      ]
      currentKey: root.workspaces.cross_output_switch ?? "focus"
      onSelected: key => root.settings.updateWorkspaces("cross_output_switch", key)
    }
  }
}
