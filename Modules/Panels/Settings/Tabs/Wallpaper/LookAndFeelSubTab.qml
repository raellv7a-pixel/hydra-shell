import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

ColumnLayout {
  id: root
  spacing: Style.marginM
  Layout.fillWidth: true
  enabled: Settings.data.wallpaper.enabled

  property var screen

  NSettingsSection {
    luminous: true
    title: I18n.tr("settings.content.framing")
    icon: "crop"
    NSettingsWallpaperPreview {
      screen: root.screen
    }
    NComboBox {
      luminous: true
      Layout.fillWidth: true
      label: I18n.tr("panels.wallpaper.look-feel-fill-mode-label")
      description: I18n.tr("panels.wallpaper.look-feel-fill-mode-description")
      model: WallpaperService.fillModeModel
      currentKey: Settings.data.wallpaper.fillMode
      onSelected: key => Settings.data.wallpaper.fillMode = key
      defaultValue: Settings.getDefaultValue("wallpaper.fillMode")
    }

    RowLayout {
      NLabel {
        label: I18n.tr("bar.audio-visualizer.color-name-label")
        description: I18n.tr("panels.wallpaper.look-feel-fill-color-description")
        Layout.alignment: Qt.AlignTop
      }

      NColorPicker {
        luminous: true
        screen: root.screen
        selectedColor: Settings.data.wallpaper.fillColor
        onColorSelected: color => Settings.data.wallpaper.fillColor = color
      }
    }
  }
  NSettingsSection {
    luminous: true
    title: I18n.tr("settings.content.transitions")
    icon: "player-play"
    ColumnLayout {
      spacing: Style.marginS
      Layout.fillWidth: true

      NLabel {
        label: I18n.tr("panels.wallpaper.look-feel-transition-type-label")
        description: I18n.tr("panels.wallpaper.look-feel-transition-type-description")
      }

      GridLayout {
        Layout.fillWidth: true
        columns: width >= 690 * Style.uiScaleRatio ? 3 : (width >= 430 * Style.uiScaleRatio ? 2 : 1)
        uniformCellWidths: true
        columnSpacing: Style.margin2L
        rowSpacing: Style.marginM

        Repeater {
          model: WallpaperService.allTransitions

          NCheckbox {
            luminous: true
            required property string modelData
            label: {
              var key = "wallpaper.transitions." + modelData;
              return I18n.tr(key);
            }
            labelSize: Style.fontSizeM
            checked: Settings.data.wallpaper.transitionType.includes(modelData)
            onToggled: checked => {
              var arr = Array.from(Settings.data.wallpaper.transitionType);
              if (checked) {
                if (!arr.includes(modelData))
                  arr.push(modelData);
              } else {
                arr = arr.filter(k => k !== modelData);
              }
              Settings.data.wallpaper.transitionType = arr;
            }
          }
        }
      }
    }

    NToggle {
      luminous: true
      label: I18n.tr("panels.wallpaper.look-feel-skip-startup-transition-label")
      description: I18n.tr("panels.wallpaper.look-feel-skip-startup-transition-description")
      checked: Settings.data.wallpaper.skipStartupTransition
      onToggled: Settings.data.wallpaper.skipStartupTransition = checked
    }

    NValueSlider {
      luminous: true
      Layout.fillWidth: true
      label: I18n.tr("panels.wallpaper.look-feel-transition-duration-label")
      description: I18n.tr("panels.wallpaper.look-feel-transition-duration-description")
      from: 500
      to: 10000
      stepSize: 100
      showReset: true
      value: Settings.data.wallpaper.transitionDuration
      onMoved: value => Settings.data.wallpaper.transitionDuration = value
      text: (Settings.data.wallpaper.transitionDuration / 1000).toFixed(1) + "s"
      defaultValue: Settings.getDefaultValue("wallpaper.transitionDuration")
    }

    NValueSlider {
      luminous: true
      Layout.fillWidth: true
      label: I18n.tr("panels.wallpaper.look-feel-edge-smoothness-label")
      description: I18n.tr("panels.wallpaper.look-feel-edge-smoothness-description")
      from: 0.0
      to: 1.0
      showReset: true
      value: Settings.data.wallpaper.transitionEdgeSmoothness
      onMoved: value => Settings.data.wallpaper.transitionEdgeSmoothness = value
      text: Math.round(Settings.data.wallpaper.transitionEdgeSmoothness * 100) + "%"
      defaultValue: Settings.getDefaultValue("wallpaper.transitionEdgeSmoothness")
    }
  }
}
