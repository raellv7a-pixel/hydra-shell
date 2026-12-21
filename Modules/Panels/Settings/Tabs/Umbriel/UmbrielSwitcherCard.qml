import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  readonly property var options: Settings.data.umbriel.windowSwitcher
  spacing: Style.marginL
  Layout.fillWidth: true
  NSettingsSection {
    title: I18n.tr("settings.content.identity")
    icon: "layout-dashboard"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.switcher-style")
      description: I18n.tr("panels.umbriel.switcher-style-description")
      model: [
        {
          key: "compact",
          name: I18n.tr("panels.umbriel.switcher-style-compact")
        },
        {
          key: "carousel",
          name: I18n.tr("panels.umbriel.switcher-style-carousel")
        }
      ]
      currentKey: root.options.style
      onSelected: key => root.options.style = key
    }
    NToggle {
      label: I18n.tr("panels.umbriel.switcher-title")
      checked: root.options.showTitle
      onToggled: value => root.options.showTitle = value
    }
    NToggle {
      label: I18n.tr("panels.umbriel.switcher-icon")
      checked: root.options.showIcon
      onToggled: value => root.options.showIcon = value
    }
    NToggle {
      label: I18n.tr("panels.umbriel.switcher-count")
      checked: root.options.showCount
      onToggled: value => root.options.showCount = value
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.applications")
    icon: "apps"
    NToggle {
      label: I18n.tr("panels.umbriel.switcher-mru")
      description: I18n.tr("panels.umbriel.switcher-mru-description")
      checked: root.options.mru
      onToggled: value => root.options.mru = value
    }
    NToggle {
      label: I18n.tr("panels.umbriel.switcher-workspace")
      checked: root.options.currentWorkspaceOnly
      onToggled: value => root.options.currentWorkspaceOnly = value
    }
    NToggle {
      label: I18n.tr("panels.umbriel.switcher-outputs")
      checked: root.options.showAllOutputs
      onToggled: value => root.options.showAllOutputs = value
    }
    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.switcher-hint")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.switcher-scope-note")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
