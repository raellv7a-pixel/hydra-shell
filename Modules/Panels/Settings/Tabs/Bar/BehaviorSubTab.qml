import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root
  spacing: Style.marginL
  Layout.fillWidth: true

  readonly property string effectiveWheelAction: Settings.data.bar.mouseWheelAction || "none"
  readonly property string effectiveMiddleClickAction: Settings.data.bar.middleClickAction || "none"
  readonly property string effectiveRightClickAction: Settings.data.bar.rightClickAction || "controlCenter"

  NSettingsSection {
    title: I18n.tr("settings.content.visibility")
    icon: "eye"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("common.display-mode")
      description: I18n.tr("panels.bar.appearance-display-mode-description")
      model: [
        {
          "key": "always_visible",
          "name": I18n.tr("hide-modes.visible")
        },
        {
          "key": "non_exclusive",
          "name": I18n.tr("hide-modes.non-exclusive")
        },
        {
          "key": "auto_hide",
          "name": I18n.tr("hide-modes.auto-hide")
        }
      ]
      currentKey: Settings.data.bar.displayMode
      defaultValue: Settings.getDefaultValue("bar.displayMode")
      onSelected: key => Settings.data.bar.displayMode = key
    }
    ColumnLayout {
      visible: Settings.data.bar.displayMode === "auto_hide"
      spacing: Style.marginS
      Layout.fillWidth: true

      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("panels.bar.appearance-auto-hide-delay-label")
        description: I18n.tr("panels.bar.appearance-auto-hide-delay-description")
        from: 100
        to: 2000
        stepSize: 100
        showReset: true
        value: Settings.data.bar.autoHideDelay
        defaultValue: Settings.getDefaultValue("bar.autoHideDelay")
        onMoved: value => Settings.data.bar.autoHideDelay = value
        text: Settings.data.bar.autoHideDelay + "ms"
      }

      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("panels.bar.appearance-auto-show-delay-label")
        description: I18n.tr("panels.bar.appearance-auto-show-delay-description")
        from: 0
        to: 500
        stepSize: 50
        showReset: true
        value: Settings.data.bar.autoShowDelay
        defaultValue: Settings.getDefaultValue("bar.autoShowDelay")
        onMoved: value => Settings.data.bar.autoShowDelay = value
        text: Settings.data.bar.autoShowDelay + "ms"
      }

      NToggle {
        Layout.fillWidth: true
        label: I18n.tr("panels.bar.appearance-show-on-workspace-switch-label")
        description: I18n.tr("panels.bar.appearance-show-on-workspace-switch-description")
        checked: Settings.data.bar.showOnWorkspaceSwitch
        defaultValue: Settings.getDefaultValue("bar.showOnWorkspaceSwitch")
        onToggled: checked => Settings.data.bar.showOnWorkspaceSwitch = checked
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.scrolling")
    icon: "mouse"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-workspace-scroll-label")
      description: I18n.tr("panels.bar.behavior-workspace-scroll-description")
      model: {
        var items = [
              {
                "key": "none",
                "name": I18n.tr("common.none")
              },
              {
                "key": "volume",
                "name": I18n.tr("common.volume")
              },
              {
                "key": "workspace",
                "name": I18n.tr("panels.bar.behavior-workspace-scroll-option-workspace")
              }
            ];
        return items;
      }
      currentKey: root.effectiveWheelAction
      defaultValue: Settings.getDefaultValue("bar.mouseWheelAction")
      onSelected: key => Settings.data.bar.mouseWheelAction = key
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.reverse-scrolling-label")
      description: I18n.tr("panels.general.reverse-scrolling-description")
      checked: Settings.data.bar.reverseScroll
      defaultValue: Settings.getDefaultValue("bar.reverseScroll")
      onToggled: checked => Settings.data.bar.reverseScroll = checked
      visible: Settings.data.bar.mouseWheelAction !== "none"
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-wheel-wrap-label")
      description: I18n.tr("panels.bar.behavior-wheel-wrap-description")
      checked: Settings.data.bar.mouseWheelWrap
      defaultValue: Settings.getDefaultValue("bar.mouseWheelWrap")
      onToggled: checked => Settings.data.bar.mouseWheelWrap = checked
      visible: Settings.data.bar.mouseWheelAction === "workspace"
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.bar.behavior-middle-click-label")
    icon: "click"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-middle-click-label")
      description: I18n.tr("panels.bar.behavior-middle-click-description")
      model: [
        {
          "key": "none",
          "name": I18n.tr("common.none")
        },
        {
          "key": "controlCenter",
          "name": I18n.tr("tooltips.open-control-center")
        },
        {
          "key": "settings",
          "name": I18n.tr("tooltips.open-settings")
        },
        {
          "key": "launcherPanel",
          "name": I18n.tr("actions.open-launcher")
        },
        {
          "key": "command",
          "name": I18n.tr("actions.run-custom-command")
        }
      ]
      currentKey: root.effectiveMiddleClickAction
      defaultValue: Settings.getDefaultValue("bar.middleClickAction")
      onSelected: key => Settings.data.bar.middleClickAction = key
    }

    NTextInput {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-middle-click-command-label")
      description: I18n.tr("panels.bar.behavior-middle-click-command-description")
      placeholderText: I18n.tr("panels.bar.behavior-middle-click-command-placeholder")
      text: Settings.data.bar.middleClickCommand
      fontFamily: Settings.data.ui.fontFixed
      onTextChanged: Settings.data.bar.middleClickCommand = text
      visible: Settings.data.bar.middleClickAction === "command"
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-middle-click-follow-mouse-label")
      description: I18n.tr("panels.bar.behavior-middle-click-follow-mouse-description")
      checked: Settings.data.bar.middleClickFollowMouse
      defaultValue: Settings.getDefaultValue("bar.middleClickFollowMouse")
      onToggled: checked => Settings.data.bar.middleClickFollowMouse = checked
      visible: Settings.data.bar.middleClickAction !== "none" && Settings.data.bar.middleClickAction !== "command" && !(Settings.data.bar.middleClickAction === "settings" && Settings.data.ui.settingsPanelMode === "window")
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.bar.behavior-right-click-label")
    icon: "click"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-right-click-label")
      description: I18n.tr("panels.bar.behavior-right-click-description")
      model: [
        {
          "key": "none",
          "name": I18n.tr("common.none")
        },
        {
          "key": "controlCenter",
          "name": I18n.tr("tooltips.open-control-center")
        },
        {
          "key": "settings",
          "name": I18n.tr("tooltips.open-settings")
        },
        {
          "key": "launcherPanel",
          "name": I18n.tr("actions.open-launcher")
        },
        {
          "key": "command",
          "name": I18n.tr("actions.run-custom-command")
        }
      ]
      currentKey: root.effectiveRightClickAction
      defaultValue: Settings.getDefaultValue("bar.rightClickAction")
      onSelected: key => Settings.data.bar.rightClickAction = key
    }

    NTextInput {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-right-click-command-label")
      description: I18n.tr("panels.bar.behavior-right-click-command-description")
      placeholderText: I18n.tr("panels.bar.behavior-right-click-command-placeholder")
      text: Settings.data.bar.rightClickCommand
      fontFamily: Settings.data.ui.fontFixed
      onTextChanged: Settings.data.bar.rightClickCommand = text
      visible: Settings.data.bar.rightClickAction === "command"
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.bar.behavior-right-click-follow-mouse-label")
      description: I18n.tr("panels.bar.behavior-right-click-follow-mouse-description")
      checked: Settings.data.bar.rightClickFollowMouse
      defaultValue: Settings.getDefaultValue("bar.rightClickFollowMouse")
      onToggled: checked => Settings.data.bar.rightClickFollowMouse = checked
      visible: Settings.data.bar.rightClickAction !== "none" && Settings.data.bar.rightClickAction !== "command" && !(Settings.data.bar.rightClickAction === "settings" && Settings.data.ui.settingsPanelMode === "window")
    }
  }
}
