import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielLiveGuides.js" as Guides

ColumnLayout {
  id: root
  readonly property var settings: UmbrielSettingsStore
  readonly property var overview: settings.draft.overview || ({})
  readonly property var spread: root.overview.spread || ({})
  readonly property string storedKeys: root.overview.shortcut_keys ?? "1234567890"
  readonly property string keyDraft: keyInput.text
  readonly property var keyCheck: Guides.validateShortcutKeys(root.keyDraft)
  Layout.fillWidth: true
  spacing: Style.marginXL
  enabled: settings.loaded && !settings.isOwned("overview") && !settings.busy

  function keyErrorText() {
    if (root.keyCheck.valid)
      return "";
    if (root.keyCheck.error === "short")
      return I18n.tr("panels.umbriel.visual-guides.overview-preview-key-error-short");
    if (root.keyCheck.error === "duplicate") {
      return I18n.tr("panels.umbriel.visual-guides.overview-preview-key-error-duplicate", {
                       "key": root.keyCheck.duplicate
                     });
    }
    return I18n.tr("panels.umbriel.visual-guides.overview-preview-key-error-printable");
  }

  UmbrielOverviewPreview {
    Layout.fillWidth: true
    overview: root.overview
    spread: root.spread
    keysText: root.keyDraft
  }

  NSettingsSection {
    title: I18n.tr("panels.umbriel.overview-group-scale")
    icon: "dimensions"
    NValueSlider {
      label: I18n.tr("panels.umbriel.overview-zoom")
      description: I18n.tr("panels.umbriel.overview-zoom-description")
      from: 0.1
      to: 0.75
      stepSize: 0.01
      value: root.overview.zoom ?? 0.5
      text: Number(value).toFixed(2)
      onMoved: value => root.settings.updateOverview("zoom", Number(value.toFixed(2)))
    }
    NValueSlider {
      label: I18n.tr("panels.umbriel.overview-horizontal")
      description: I18n.tr("panels.umbriel.overview-horizontal-description")
      from: 0.1
      to: 10
      stepSize: 0.1
      value: root.overview.scroll_factor_horizontal ?? 1
      text: Number(value).toFixed(1)
      onMoved: value => root.settings.updateOverview("scroll_factor_horizontal", Number(value.toFixed(1)))
    }
    NValueSlider {
      label: I18n.tr("panels.umbriel.overview-vertical")
      description: I18n.tr("panels.umbriel.overview-vertical-description")
      from: 0.1
      to: 10
      stepSize: 0.1
      value: root.overview.scroll_factor_vertical ?? 1
      text: Number(value).toFixed(1)
      onMoved: value => root.settings.updateOverview("scroll_factor_vertical", Number(value.toFixed(1)))
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.umbriel.overview-group-appearance")
    icon: "palette"
    NToggle {
      label: I18n.tr("panels.umbriel.overview-blur")
      description: I18n.tr("panels.umbriel.overview-blur-description")
      checked: root.overview.background_blur ?? true
      onToggled: checked => root.settings.updateOverview("background_blur", checked)
    }
    NToggle {
      label: I18n.tr("panels.umbriel.overview-wallpaper")
      description: I18n.tr("panels.umbriel.overview-wallpaper-description")
      checked: root.overview.workspace_wallpaper ?? true
      onToggled: checked => root.settings.updateOverview("workspace_wallpaper", checked)
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.umbriel.overview-group-navigation")
    icon: "keyboard"
    NToggle {
      label: I18n.tr("panels.umbriel.overview-shortcuts")
      description: I18n.tr("panels.umbriel.overview-shortcuts-description")
      checked: root.overview.shortcuts ?? true
      onToggled: checked => root.settings.updateOverview("shortcuts", checked)
    }
    NTextInput {
      id: keyInput
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-keys")
      description: I18n.tr("panels.umbriel.overview-keys-description")
      text: root.storedKeys
      onEditingFinished: root.settings.updateOverview("shortcut_keys", text)
    }
    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS

      NIcon {
        Layout.alignment: Qt.AlignTop
        visible: !root.keyCheck.valid
        icon: "alert-circle"
        pointSize: Style.fontSizeS
        color: HydraColor.mError
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.keyCheck.valid
          ? I18n.tr("panels.umbriel.visual-guides.overview-preview-key-valid-inline")
          : root.keyErrorText()
        pointSize: Style.fontSizeS
        color: root.keyCheck.valid ? HydraColor.mOnSurfaceVariant : HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.umbriel.overview-group-cards")
    icon: "app-window"
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-titles")
      description: I18n.tr("panels.umbriel.overview-titles-description")
      checked: root.overview.titles ?? true
      onToggled: checked => root.settings.updateOverview("titles", checked)
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-close-buttons")
      description: I18n.tr("panels.umbriel.overview-close-buttons-description")
      checked: root.overview.close_buttons ?? true
      onToggled: checked => root.settings.updateOverview("close_buttons", checked)
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-right-button-pan")
      description: I18n.tr("panels.umbriel.overview-right-button-pan-description")
      checked: root.overview.right_button_pan ?? false
      onToggled: checked => root.settings.updateOverview("right_button_pan", checked)
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.umbriel.overview-group-spread")
    icon: "layout-grid"
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-spread-workspace-strip")
      description: I18n.tr("panels.umbriel.overview-spread-workspace-strip-description")
      checked: root.spread.workspace_strip ?? true
      onToggled: checked => root.settings.updateOverviewSpread("workspace_strip", checked)
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-spread-all-workspaces")
      description: I18n.tr("panels.umbriel.overview-spread-all-workspaces-description")
      checked: root.spread.all_workspaces ?? true
      onToggled: checked => root.settings.updateOverviewSpread("all_workspaces", checked)
    }
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.overview-spread-all-outputs")
      description: I18n.tr("panels.umbriel.overview-spread-all-outputs-description")
      checked: root.spread.all_outputs ?? true
      onToggled: checked => root.settings.updateOverviewSpread("all_outputs", checked)
    }
  }
  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.native-overview-note")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
