import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../../../../Helpers/QtObj2JS.js" as QtObj2JS
import qs.Commons
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root

  Layout.fillWidth: true
  spacing: 0
  signal wallpaperRequested()
  signal colorsRequested()
  signal interfaceRequested()

  GeneralOverview {}

  NSettingsSection {
    title: I18n.tr("panels.general.overview-quick-access")
    icon: "bolt"
    GridLayout {
      Layout.fillWidth: true
      columns: width < 660 * Style.uiScaleRatio ? 1 : 3
      rowSpacing: Style.marginM
      columnSpacing: Style.marginL

      NButton {
        icon: "settings-wallpaper"
        text: I18n.tr("common.wallpaper")
        outlined: true
        Layout.fillWidth: true
        onClicked: root.wallpaperRequested()
      }

      NButton {
        icon: "settings-color-scheme"
        text: I18n.tr("panels.color-scheme.title")
        outlined: true
        Layout.fillWidth: true
        onClicked: root.colorsRequested()
      }

      NButton {
        icon: "settings-user-interface"
        text: I18n.tr("panels.user-interface.title")
        outlined: true
        Layout.fillWidth: true
        onClicked: root.interfaceRequested()
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.profile")
    icon: "user"
    NTextInputButton {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.profile-picture-label")
      description: I18n.tr("panels.general.profile-picture-description")
      text: Settings.data.general.avatarImage
      placeholderText: '~/.face' // don't translate path
      buttonIcon: "photo"
      buttonTooltip: I18n.tr("panels.general.profile-tooltip")
      onInputTextChanged: text => Settings.data.general.avatarImage = text
      onButtonClicked: {
        avatarPicker.openFilePicker();
      }
    }

    NFilePicker {
      id: avatarPicker
      title: I18n.tr("panels.general.profile-select-avatar")
      selectionMode: "files"
      initialPath: Settings.preprocessPath(Settings.data.general.avatarImage).substr(0, Settings.preprocessPath(Settings.data.general.avatarImage).lastIndexOf("/")) || Quickshell.env("HOME")
      nameFilters: ImageCacheService.basicImageFilters
      onAccepted: paths => {
        if (paths.length > 0) {
          Settings.data.general.avatarImage = paths[0];
        }
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.scrolling")
    icon: "mouse"
    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.reverse-scrolling-label")
      description: I18n.tr("panels.general.reverse-scrolling-description")
      checked: Settings.data.general.reverseScroll
      defaultValue: Settings.getDefaultValue("general.reverseScroll")
      onToggled: checked => Settings.data.general.reverseScroll = checked
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.smooth-scrolling-label")
      description: I18n.tr("panels.general.smooth-scrolling-description")
      checked: Settings.data.general.smoothScrollEnabled
      defaultValue: Settings.getDefaultValue("general.smoothScrollEnabled")
      onToggled: checked => Settings.data.general.smoothScrollEnabled = checked
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.resources")
    icon: "help"
    GridLayout {
      columns: width < 660 * Style.uiScaleRatio ? 1 : 3
      rowSpacing: Style.marginM
      columnSpacing: Style.marginL
      Layout.fillWidth: true

      NButton {
        icon: "wand"
        text: I18n.tr("panels.general.launch-setup-wizard")
        outlined: true
        Layout.fillWidth: true
        onClicked: {
          var targetScreen = PanelService.openedPanel ? PanelService.openedPanel.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
          if (!targetScreen) {
            return;
          }
          var setupPanel = PanelService.getPanel("setupWizardPanel", targetScreen);
          if (setupPanel) {
            setupPanel.telemetryOnlyMode = false;
            setupPanel.open();
          } else {
            Qt.callLater(() => {
              var sp = PanelService.getPanel("setupWizardPanel", targetScreen);
              if (sp) {
                sp.telemetryOnlyMode = false;
                sp.open();
              }
            });
          }
        }
      }

      NButton {
        icon: "external-link"
        text: I18n.tr("common.documentation")
        outlined: true
        Layout.fillWidth: true
        onClicked: {
          Qt.openUrlExternally("https://docs.noctalia.dev");
        }
      }

      NButton {
        icon: "json"
        text: I18n.tr("panels.general.copy-settings")
        outlined: true
        Layout.fillWidth: true
        onClicked: {
          var plainData = QtObj2JS.qtObjectToPlainObject(Settings.data);
          var json = JSON.stringify(plainData, null, 2);
          Quickshell.execDetached(["wl-copy", json]);
          ToastService.showNotice(I18n.tr("panels.general.settings-copied"));
        }
      }
    }
  }
}
