import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Theming
import qs.Services.UI
import qs.Widgets

// Themes page: framing, light/dark targets, palette extraction, solid colour,
// automation and the shared X-Wallpaper/native transition controls.
NBox {
  id: root

  property var screen: null

  signal settingsRequested

  color: HydraColor.mSurfaceContainerLow
  radius: Style.radiusL

  readonly property var schemeModel: Settings.data.colorSchemes.useWallpaperColors ? TemplateProcessor.schemeTypes : ColorSchemeService.schemes.map(s => ({
                                                                                                                                                                    "key": ColorSchemeService.getBasename(s),
                                                                                                                                                                    "name": ColorSchemeService.getBasename(s)
                                                                                                                                                                  }))
  readonly property string schemeKey: Settings.data.colorSchemes.useWallpaperColors ? Settings.data.colorSchemes.generationMethod : Settings.data.colorSchemes.predefinedScheme

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        text: I18n.tr("wallpaper.selector.themes")
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
        Layout.fillWidth: true
      }

      NIconButton {
        icon: "settings"
        tooltipText: I18n.tr("wallpaper.selector.settings")
        baseSize: Style.baseWidgetSize * 0.8
        colorBg: HydraColor.mSurfaceContainerHigh
        colorFg: HydraColor.mOnSurfaceVariant
        colorBorder: "transparent"
        colorBorderHover: "transparent"
        onClicked: root.settingsRequested()
      }
    }

    NScrollView {
      id: scroll

      Layout.fillWidth: true
      Layout.fillHeight: true
      horizontalPolicy: ScrollBar.AlwaysOff
      verticalPolicy: ScrollBar.AsNeeded
      gradientColor: HydraColor.mSurfaceContainerLow
      showGradientMasks: false
      reserveScrollbarSpace: false

      ColumnLayout {
        width: scroll.availableWidth
        spacing: Style.marginL

        NText {
          text: I18n.tr("wallpaper.selector.appearance")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mPrimary
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          NText {
            text: I18n.tr("wallpaper.selector.target-slot")
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurface
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginXS

            Repeater {
              model: [
                {
                  "slot": "light",
                  "label": I18n.tr("wallpaper.panel.appearance-light-tab")
                },
                {
                  "slot": "dark",
                  "label": I18n.tr("wallpaper.panel.appearance-dark-tab")
                }
              ]

              NButton {
                required property var modelData

                readonly property bool active: (WallpaperService.wallpaperSelectionAppearance === "dark") === (modelData.slot === "dark")

                text: modelData.label
                icon: modelData.slot === "dark" ? "moon" : "sun"
                fontSize: Style.fontSizeXS
                iconSize: Style.fontSizeS
                buttonRadius: Style.iRadiusM
                enabled: Settings.data.wallpaper.enabled
                backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
                textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                onClicked: WallpaperService.wallpaperSelectionAppearance = modelData.slot
              }
            }
          }

          NText {
            text: I18n.tr("wallpaper.selector.target-slot-note")
            pointSize: Style.fontSizeXXS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
          }
        }

        NToggle {
          Layout.fillWidth: true
          label: I18n.tr("wallpaper.selector.link-light-dark")
          description: I18n.tr("wallpaper.selector.link-light-dark-description")
          checked: Settings.data.wallpaper.linkLightAndDarkWallpapers
          onToggled: checked => Settings.data.wallpaper.linkLightAndDarkWallpapers = checked
        }

        NDivider {
          Layout.fillWidth: true
          opacity: 0.35
        }

        NText {
          text: I18n.tr("wallpaper.selector.framing")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mPrimary
        }

        NComboBox {
          Layout.fillWidth: true
          minimumWidth: Math.round(200 * Style.uiScaleRatio)
          label: I18n.tr("panels.wallpaper.look-feel-fill-mode-label")
          description: I18n.tr("panels.wallpaper.look-feel-fill-mode-description")
          model: WallpaperService.fillModeModel
          currentKey: Settings.data.wallpaper.fillMode
          onSelected: key => Settings.data.wallpaper.fillMode = key
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginM

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXXS

            NText {
              text: I18n.tr("panels.wallpaper.look-feel-fill-color-description")
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              Layout.fillWidth: true
            }
          }

          NColorPicker {
            screen: root.screen
            selectedColor: Settings.data.wallpaper.fillColor
            onColorSelected: color => Settings.data.wallpaper.fillColor = color
          }
        }

        NDivider {
          Layout.fillWidth: true
          opacity: 0.35
        }

        NText {
          text: I18n.tr("wallpaper.selector.color-and-solid")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mPrimary
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginM

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginXXS

            NText {
              text: I18n.tr("wallpaper.selector.solid-color")
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurface
            }

            NText {
              text: I18n.tr("wallpaper.selector.solid-color-description")
              pointSize: Style.fontSizeXXS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              Layout.fillWidth: true
            }
          }

          NColorPicker {
            screen: root.screen
            selectedColor: Settings.data.wallpaper.solidColor
            onColorSelected: color => WallpaperService.setSolidColor(color.toString())
          }
        }

        NToggle {
          Layout.fillWidth: true
          label: I18n.tr("wallpaper.selector.use-solid-color")
          checked: Settings.data.wallpaper.useSolidColor
          onToggled: checked => {
                       if (checked) {
                         WallpaperService.setSolidColor(Settings.data.wallpaper.solidColor.toString());
                       } else {
                         Settings.data.wallpaper.useSolidColor = false;
                       }
                     }
        }

        NToggle {
          Layout.fillWidth: true
          label: Settings.data.colorSchemes.useWallpaperColors ? I18n.tr("wallpaper.panel.color-extraction-enabled") : I18n.tr("wallpaper.panel.color-extraction-disabled")
          description: I18n.tr("wallpaper.selector.extraction-description")
          checked: Settings.data.colorSchemes.useWallpaperColors
          onToggled: checked => {
                       Settings.data.colorSchemes.useWallpaperColors = checked;
                       if (checked) {
                         AppThemeService.generate();
                       } else {
                         ColorSchemeService.setPredefinedScheme(Settings.data.colorSchemes.predefinedScheme);
                       }
                     }
        }

        NComboBox {
          Layout.fillWidth: true
          minimumWidth: Math.round(200 * Style.uiScaleRatio)
          label: I18n.tr("wallpaper.selector.scheme")
          model: root.schemeModel
          currentKey: root.schemeKey
          onSelected: key => {
                        if (Settings.data.colorSchemes.useWallpaperColors) {
                          Settings.data.colorSchemes.generationMethod = key;
                          AppThemeService.generate();
                        } else {
                          ColorSchemeService.setPredefinedScheme(key);
                        }
                      }
        }

        NDivider {
          Layout.fillWidth: true
          opacity: 0.35
        }

        NText {
          text: I18n.tr("wallpaper.selector.transitions")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mPrimary
        }

        XWallpaperControls {
          Layout.fillWidth: true
          showPause: true
        }

        NDivider {
          Layout.fillWidth: true
          opacity: 0.35
        }

        NText {
          text: I18n.tr("wallpaper.selector.automation")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mPrimary
        }

        NToggle {
          Layout.fillWidth: true
          label: I18n.tr("panels.wallpaper.automation-scheduled-change-label")
          description: I18n.tr("panels.wallpaper.automation-scheduled-change-description")
          checked: Settings.data.wallpaper.automationEnabled
          onToggled: checked => Settings.data.wallpaper.automationEnabled = checked
        }

        NValueSlider {
          Layout.fillWidth: true
          label: I18n.tr("panels.wallpaper.automation-interval-label")
          from: 30
          to: 3600
          stepSize: 30
          value: Settings.data.wallpaper.randomIntervalSec
          text: Math.round(Settings.data.wallpaper.randomIntervalSec / 60) + " min"
          onMoved: value => Settings.data.wallpaper.randomIntervalSec = Math.round(value)
        }

        Item {
          implicitHeight: Style.marginM
        }
      }
    }
  }
}
