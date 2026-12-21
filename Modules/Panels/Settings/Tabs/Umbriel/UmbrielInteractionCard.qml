import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root
  spacing: Style.marginL
  Layout.fillWidth: true

  readonly property string captureHint: {
    if (UmbrielSettingsStore.error)
      return I18n.tr("panels.umbriel.interaction-capture-suspended", {
                       "error": UmbrielSettingsStore.error
                     });
    if (UmbrielSettingsStore.dirty)
      return I18n.tr("panels.umbriel.interaction-dirty-hint");
    if (!UmbrielSettingsStore.loaded || UmbrielSettingsStore.busy)
      return I18n.tr("panels.umbriel.interaction-checking");
    if (UmbrielSettingsStore.isOwned("overview"))
      return I18n.tr("panels.umbriel.interaction-external-hint");
    if (UmbrielSettingsStore.committed.overview?.shortcuts ?? true)
      return I18n.tr("panels.umbriel.interaction-shortcuts-priority");
    return I18n.tr("panels.umbriel.interaction-available-hint");
  }

  NSettingsSection {
    title: I18n.tr("settings.content.input")
    icon: "keyboard"
    NToggle {
      label: I18n.tr("panels.umbriel.type-to-launch")
      description: I18n.tr("panels.umbriel.type-to-launch-description")
      checked: Settings.data.umbriel.typeToLaunch
      onToggled: value => Settings.data.umbriel.typeToLaunch = value
    }
    NText {
      Layout.fillWidth: true
      text: root.captureHint
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      pointSize: Style.fontSizeS
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.feedback")
    icon: "info"
    NToggle {
      label: I18n.tr("panels.umbriel.submap-indicator")
      description: I18n.tr("panels.umbriel.submap-indicator-description")
      checked: Settings.data.umbriel.showSubmapIndicator
      onToggled: value => Settings.data.umbriel.showSubmapIndicator = value
    }
  }
  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.interaction-scope-note")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
