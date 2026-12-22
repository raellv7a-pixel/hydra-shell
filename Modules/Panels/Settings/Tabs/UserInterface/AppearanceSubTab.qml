import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets

ColumnLayout {
  id: root
  spacing: Style.marginL
  Layout.fillWidth: true

  function animationProfileDescription(profile) {
    switch (profile) {
    case "fluid":
      return I18n.tr("panels.user-interface.animation-profile-fluid-description");
    case "expressive":
      return I18n.tr("panels.user-interface.animation-profile-expressive-description");
    case "spring":
      return I18n.tr("panels.user-interface.animation-profile-spring-description");
    case "liquid":
      return I18n.tr("panels.user-interface.animation-profile-liquid-description");
    case "minimal":
      return I18n.tr("panels.user-interface.animation-profile-minimal-description");
    default:
      return I18n.tr("panels.user-interface.animation-profile-classic-description");
    }
  }

  NSettingsAppearancePreview {
    Layout.fillWidth: true
  }

  NSettingsSection {
    title: I18n.tr("settings.content.identity")
    icon: "eye"
    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.user-interface.settings-icon-style-label")
      description: I18n.tr("panels.user-interface.settings-icon-style-description")
      model: [
        {
          "key": "tabler",
          "name": I18n.tr("panels.user-interface.settings-icon-style-tabler")
        },
        {
          "key": "colored",
          "name": I18n.tr("panels.user-interface.settings-icon-style-colored")
        }
      ]
      currentKey: Settings.data.ui.settingsIconStyle
      defaultValue: Settings.getDefaultValue("ui.settingsIconStyle")
      onSelected: key => Settings.data.ui.settingsIconStyle = key
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.typography")
    icon: "text-size"
    NSearchableComboBox {
      label: I18n.tr("panels.general.fonts-default-label")
      description: I18n.tr("panels.general.fonts-default-description")
      model: FontService.availableFonts
      currentKey: Settings.data.ui.fontDefault
      placeholder: I18n.tr("panels.general.fonts-default-placeholder")
      searchPlaceholder: I18n.tr("panels.general.fonts-default-search-placeholder")
      popupHeight: 420
      defaultValue: Settings.getDefaultValue("ui.fontDefault")
      settingsPath: "ui.fontDefault"
      onSelected: key => Settings.data.ui.fontDefault = key
    }

    NSearchableComboBox {
      label: I18n.tr("panels.general.fonts-monospace-label")
      description: I18n.tr("panels.general.fonts-monospace-description")
      model: FontService.monospaceFonts
      currentKey: Settings.data.ui.fontFixed
      placeholder: I18n.tr("panels.general.fonts-monospace-placeholder")
      searchPlaceholder: I18n.tr("panels.general.fonts-monospace-search-placeholder")
      popupHeight: 320
      defaultValue: Settings.getDefaultValue("ui.fontFixed")
      settingsPath: "ui.fontFixed"
      onSelected: key => Settings.data.ui.fontFixed = key
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.fonts-default-scale-label")
      description: I18n.tr("panels.general.fonts-default-scale-description")
      from: 0.75
      to: 1.25
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.fontDefaultScale
      defaultValue: Settings.getDefaultValue("ui.fontDefaultScale")
      onMoved: value => Settings.data.ui.fontDefaultScale = value
      text: Math.floor(Settings.data.ui.fontDefaultScale * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.general.fonts-monospace-scale-label")
      description: I18n.tr("panels.general.fonts-monospace-scale-description")
      from: 0.75
      to: 1.25
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.fontFixedScale
      defaultValue: Settings.getDefaultValue("ui.fontFixedScale")
      onMoved: value => Settings.data.ui.fontFixedScale = value
      text: Math.floor(Settings.data.ui.fontFixedScale * 100) + "%"
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("settings.content.font-sample")
      pointSize: Style.fontSizeL
      wrapMode: Text.WordWrap
    }
    NText {
      Layout.fillWidth: true
      text: "Hydra 0123456789 · {} [] ()"
      family: Settings.data.ui.fontFixed
      wrapMode: Text.WordWrap
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.reading")
    icon: "text-size"
    NToggle {
      label: I18n.tr("panels.user-interface.tooltips-label")
      description: I18n.tr("panels.user-interface.tooltips-description")
      checked: Settings.data.ui.tooltipsEnabled
      defaultValue: Settings.getDefaultValue("ui.tooltipsEnabled")
      onToggled: checked => Settings.data.ui.tooltipsEnabled = checked
    }

    NToggle {
      label: I18n.tr("panels.user-interface.scrollbar-always-visible-label")
      description: I18n.tr("panels.user-interface.scrollbar-always-visible-description")
      checked: Settings.data.ui.scrollbarAlwaysVisible
      defaultValue: Settings.getDefaultValue("ui.scrollbarAlwaysVisible")
      onToggled: checked => Settings.data.ui.scrollbarAlwaysVisible = checked
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.surfaces")
    icon: "layers-intersect"

    NComboBox {
      id: visualVariant
      Layout.fillWidth: true
      minimumWidth: 180 * Style.uiScaleRatio
      label: I18n.tr("panels.user-interface.visual-variant-label")
      description: I18n.tr("panels.user-interface.visual-profile-description-" + Style.visualVariant)
      model: Style.visualProfileIds.map(id => ({
        "key": id,
        "name": I18n.tr("panels.user-interface.visual-variant-" + id)
      }))
      currentKey: Settings.data.ui.visualVariant
      defaultValue: Settings.getDefaultValue("ui.visualVariant")
      onSelected: key => Settings.data.ui.visualVariant = key
      Component.onCompleted: {
        comboBox.Accessible.name = Qt.binding(() => visualVariant.label);
        comboBox.Accessible.description = Qt.binding(() => visualVariant.description);
      }
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: Style.customMaterial
      label: I18n.tr("panels.user-interface.glass-tint-label")
      description: I18n.tr(Style.profileUsesGlass ? "panels.user-interface.glass-tint-description" : "panels.user-interface.material-tint-description")
      from: 0
      to: 1
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.glassTint
      defaultValue: Settings.getDefaultValue("ui.glassTint")
      onMoved: value => Settings.data.ui.glassTint = value
      text: Math.round(value * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: Style.profileUsesGlass
      enabled: Style.glassEffectsEnabled
      label: I18n.tr("panels.user-interface.glass-blur-label")
      description: I18n.tr("panels.user-interface.glass-blur-description")
      from: 0
      to: 1
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.glassBlur
      defaultValue: Settings.getDefaultValue("ui.glassBlur")
      onMoved: value => Settings.data.ui.glassBlur = value
      text: Math.round(value * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: Style.customMaterial
      label: I18n.tr("panels.user-interface.glass-edge-light-label")
      description: I18n.tr(Style.profileUsesGlass ? "panels.user-interface.glass-edge-light-description" : "panels.user-interface.material-edge-light-description")
      from: 0
      to: 0.3
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.glassEdgeLight
      defaultValue: Settings.getDefaultValue("ui.glassEdgeLight")
      onMoved: value => Settings.data.ui.glassEdgeLight = value
      text: Math.round(value * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: Style.customMaterial && (Style.materialProfile.light > 0 || Style.materialProfile.chrome > 0 || Style.materialProfile.bloom > 0)
      enabled: Style.materialEffectsEnabled
      label: I18n.tr("panels.user-interface.material-lighting-label")
      description: I18n.tr("panels.user-interface.material-lighting-description")
      from: 0
      to: 1
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.materialLighting
      defaultValue: Settings.getDefaultValue("ui.materialLighting")
      onMoved: value => Settings.data.ui.materialLighting = value
      text: Math.round(value * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: Style.customMaterial && Style.materialProfile.texture > 0
      enabled: Style.materialEffectsEnabled
      label: I18n.tr("panels.user-interface.material-texture-label")
      description: I18n.tr("panels.user-interface.material-texture-description")
      from: 0
      to: 1
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.materialTexture
      defaultValue: Settings.getDefaultValue("ui.materialTexture")
      onMoved: value => Settings.data.ui.materialTexture = value
      text: Math.round(value * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: Style.profileUsesGlass && Style.materialProfile.refraction > 0
      enabled: Style.glassEffectsEnabled
      label: I18n.tr("panels.user-interface.material-refraction-label")
      description: I18n.tr("panels.user-interface.material-refraction-description")
      from: 0
      to: 1
      stepSize: 0.01
      showReset: true
      value: Settings.data.ui.materialRefraction
      defaultValue: Settings.getDefaultValue("ui.materialRefraction")
      onMoved: value => Settings.data.ui.materialRefraction = value
      text: Math.round(value * 100) + "%"
    }

    NText {
      Layout.fillWidth: true
      visible: Style.profileUsesGlass
      text: I18n.tr("panels.user-interface.glass-fallback-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
    }

    NToggle {
      label: I18n.tr("panels.user-interface.box-border-label")
      description: I18n.tr("panels.user-interface.box-border-description")
      checked: Settings.data.ui.boxBorderEnabled
      defaultValue: Settings.getDefaultValue("ui.boxBorderEnabled")
      onToggled: checked => Settings.data.ui.boxBorderEnabled = checked
    }
    NToggle {
      label: I18n.tr("panels.user-interface.shadows-label")
      description: I18n.tr("panels.user-interface.shadows-description")
      checked: Settings.data.general.enableShadows
      defaultValue: Settings.getDefaultValue("general.enableShadows")
      onToggled: checked => Settings.data.general.enableShadows = checked
    }

    NComboBox {
      visible: Settings.data.general.enableShadows
      label: I18n.tr("panels.user-interface.shadows-direction-label")
      description: I18n.tr("panels.user-interface.shadows-direction-description")
      Layout.fillWidth: true

      readonly property var shadowOptionsMap: ({
                                                 "top_left": {
                                                   "name": I18n.tr("positions.top-left"),
                                                   "p": Qt.point(-2, -2)
                                                 },
                                                 "top": {
                                                   "name": I18n.tr("positions.top"),
                                                   "p": Qt.point(0, -3)
                                                 },
                                                 "top_right": {
                                                   "name": I18n.tr("positions.top-right"),
                                                   "p": Qt.point(2, -2)
                                                 },
                                                 "left": {
                                                   "name": I18n.tr("positions.left"),
                                                   "p": Qt.point(-3, 0)
                                                 },
                                                 "center": {
                                                   "name": I18n.tr("positions.center"),
                                                   "p": Qt.point(0, 0)
                                                 },
                                                 "right": {
                                                   "name": I18n.tr("positions.right"),
                                                   "p": Qt.point(3, 0)
                                                 },
                                                 "bottom_left": {
                                                   "name": I18n.tr("positions.bottom-left"),
                                                   "p": Qt.point(-2, 2)
                                                 },
                                                 "bottom": {
                                                   "name": I18n.tr("positions.bottom"),
                                                   "p": Qt.point(0, 3)
                                                 },
                                                 "bottom_right": {
                                                   "name": I18n.tr("positions.bottom-right"),
                                                   "p": Qt.point(2, 3)
                                                 }
                                               })

      model: Object.keys(shadowOptionsMap).map(function (k) {
        return {
          "key": k,
          "name": shadowOptionsMap[k].name
        };
      })

      currentKey: Settings.data.general.shadowDirection
      defaultValue: Settings.getDefaultValue("general.shadowDirection")

      onSelected: function (key) {
        var opt = shadowOptionsMap[key];
        if (opt) {
          Settings.data.general.shadowDirection = key;
          Settings.data.general.shadowOffsetX = opt.p.x;
          Settings.data.general.shadowOffsetY = opt.p.y;
        }
      }
    }
    NToggle {
      label: I18n.tr("panels.user-interface.blur-behind-label")
      description: I18n.tr("panels.user-interface.blur-behind-description")
      checked: Settings.data.general.enableBlurBehind
      defaultValue: Settings.getDefaultValue("general.enableBlurBehind")
      onToggled: checked => Settings.data.general.enableBlurBehind = checked
    }

    NToggle {
      label: I18n.tr("panels.user-interface.translucent-widgets-label")
      description: I18n.tr("panels.user-interface.translucent-widgets-description")
      checked: Settings.data.ui.translucentWidgets
      defaultValue: Settings.getDefaultValue("ui.translucentWidgets")
      onToggled: checked => Settings.data.ui.translucentWidgets = checked
    }
  }
  NSettingsSection {
    title: I18n.tr("settings.content.geometry")
    icon: "dimensions"

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.user-interface.scaling-label")
      description: I18n.tr("panels.user-interface.scaling-description")
      from: 0.8
      to: 1.2
      stepSize: 0.05
      showReset: true
      value: Settings.data.general.scaleRatio
      defaultValue: Settings.getDefaultValue("general.scaleRatio")
      onMoved: value => Settings.data.general.scaleRatio = value
      text: Math.floor(Settings.data.general.scaleRatio * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.user-interface.box-border-radius-label")
      description: I18n.tr("panels.user-interface.box-border-radius-description")
      from: 0
      to: 2
      stepSize: 0.01
      showReset: true
      value: Settings.data.general.radiusRatio
      defaultValue: Settings.getDefaultValue("general.radiusRatio")
      onMoved: value => Settings.data.general.radiusRatio = value
      text: Math.floor(Settings.data.general.radiusRatio * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.user-interface.control-border-radius-label")
      description: I18n.tr("panels.user-interface.control-border-radius-description")
      from: 0
      to: 2
      stepSize: 0.01
      showReset: true
      value: Settings.data.general.iRadiusRatio
      defaultValue: Settings.getDefaultValue("general.iRadiusRatio")
      onMoved: value => Settings.data.general.iRadiusRatio = value
      text: Math.floor(Settings.data.general.iRadiusRatio * 100) + "%"
    }
  }

  NSettingsSection {
    title: I18n.tr("settings.content.motion")
    icon: "player-play"

    NToggle {
      label: I18n.tr("panels.user-interface.animation-disable-label")
      description: I18n.tr("panels.user-interface.animation-disable-description")
      checked: Settings.data.general.animationDisabled
      defaultValue: Settings.getDefaultValue("general.animationDisabled")
      onToggled: checked => Settings.data.general.animationDisabled = checked
    }

    ColumnLayout {
      spacing: Style.marginM
      Layout.fillWidth: true
      visible: !Settings.data.general.animationDisabled

      NComboBox {
        Layout.fillWidth: true
        label: I18n.tr("panels.user-interface.animation-profile-label")
        description: root.animationProfileDescription(Style.motionProfile)
        model: [
          {
            "key": "classic",
            "name": I18n.tr("panels.user-interface.animation-profile-classic")
          },
          {
            "key": "fluid",
            "name": I18n.tr("panels.user-interface.animation-profile-fluid")
          },
          {
            "key": "expressive",
            "name": I18n.tr("panels.user-interface.animation-profile-expressive")
          },
          {
            "key": "spring",
            "name": I18n.tr("panels.user-interface.animation-profile-spring")
          },
          {
            "key": "liquid",
            "name": I18n.tr("panels.user-interface.animation-profile-liquid")
          },
          {
            "key": "minimal",
            "name": I18n.tr("panels.user-interface.animation-profile-minimal")
          }
        ]
        currentKey: Style.motionProfile
        defaultValue: Settings.getDefaultValue("general.animationProfile")
        onSelected: key => Settings.data.general.animationProfile = key
      }

      NValueSlider {
        Layout.fillWidth: true
        visible: Style.springMotion || Style.motionProfile === "expressive"
        label: I18n.tr("panels.user-interface.animation-intensity-label")
        description: I18n.tr("panels.user-interface.animation-intensity-description")
        from: 0
        to: 1
        stepSize: 0.01
        showReset: true
        value: Style.motionAmount
        defaultValue: Settings.getDefaultValue("general.animationIntensity")
        onMoved: value => Settings.data.general.animationIntensity = value
        text: Math.round(Style.motionAmount * 100) + "%"
      }

      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("panels.user-interface.animation-speed-label")
        description: I18n.tr("panels.user-interface.animation-speed-description")
        from: 0
        to: 2.0
        stepSize: 0.01
        showReset: true
        value: Settings.data.general.animationSpeed
        defaultValue: Settings.getDefaultValue("general.animationSpeed")
        onMoved: value => Settings.data.general.animationSpeed = Math.max(value, 0.05)
        text: Math.round(Settings.data.general.animationSpeed * 100) + "%"
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginL
        NButton {
          id: previewButton
          text: I18n.tr("panels.user-interface.animation-preview")
          icon: "player-play"
          outlined: true
          onClicked: sample.expanded = !sample.expanded
        }
        Item {
          Layout.fillWidth: true
          Layout.preferredHeight: previewButton.implicitHeight
          Rectangle {
            id: sample
            property bool expanded: false
            width: Math.min(parent.width / 2, height * 1.8)
            height: parent.height * 0.65
            radius: height / 2
            color: HydraColor.mPrimary
            anchors.verticalCenter: parent.verticalCenter
            x: expanded ? parent.width - width - Style.marginS : Style.marginS
            Behavior on x {
              NumberAnimation {
                duration: sample.expanded ? Style.panelEnterDuration : Style.panelExitDuration
                easing.type: sample.expanded ? Style.panelEnterCurve : Style.panelExitCurve
              }
            }
            transform: NMotionScale {
              surface: sample
              targetScale: sample.expanded ? 1.15 : 0.75
            }
          }
        }
      }
    }
  }
}
