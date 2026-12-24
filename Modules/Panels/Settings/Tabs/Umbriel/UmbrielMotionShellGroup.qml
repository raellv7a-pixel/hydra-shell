import QtQuick
import QtQuick.Layouts
import qs.Commons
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

  NSettingsSection {
    Layout.fillWidth: true
    title: I18n.tr("settings.content.motion")
    description: I18n.tr("settings.sidebar.immediate")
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
