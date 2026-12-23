import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Services.System
import qs.Widgets

ColumnLayout {
  id: root
  spacing: Style.marginL
  Layout.fillWidth: true

  property var addMonitor
  property var removeMonitor

  NToggle {
    label: I18n.tr("panels.osd.enabled-label")
    description: I18n.tr("panels.osd.enabled-description")
    checked: Settings.data.osd.enabled
    defaultValue: Settings.getDefaultValue("osd.enabled")
    onToggled: checked => Settings.data.osd.enabled = checked
  }
  NSettingsSection {
    title: I18n.tr("panels.osd.title")
    icon: "volume"
    NComboBox {
      label: I18n.tr("common.position")
      description: I18n.tr("panels.osd.location-description")
      model: [
        {
          "key": "top",
          "name": I18n.tr("positions.top-center")
        },
        {
          "key": "top_left",
          "name": I18n.tr("positions.top-left")
        },
        {
          "key": "top_right",
          "name": I18n.tr("positions.top-right")
        },
        {
          "key": "bottom",
          "name": I18n.tr("positions.bottom-center")
        },
        {
          "key": "bottom_left",
          "name": I18n.tr("positions.bottom-left")
        },
        {
          "key": "bottom_right",
          "name": I18n.tr("positions.bottom-right")
        },
        {
          "key": "left",
          "name": I18n.tr("positions.center-left")
        },
        {
          "key": "right",
          "name": I18n.tr("positions.center-right")
        }
      ]
      currentKey: Settings.data.osd.location || "top_right"
      defaultValue: Settings.getDefaultValue("osd.location")
      onSelected: key => Settings.data.osd.location = key
    }

    NToggle {
      label: I18n.tr("panels.osd.always-on-top-label")
      description: I18n.tr("panels.osd.always-on-top-description")
      checked: Settings.data.osd.overlayLayer
      defaultValue: Settings.getDefaultValue("osd.overlayLayer")
      onToggled: checked => Settings.data.osd.overlayLayer = checked
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.osd.background-opacity-label")
      description: I18n.tr("panels.osd.background-opacity-description")
      from: 0
      to: 100
      stepSize: 1
      showReset: true
      value: Settings.data.osd.backgroundOpacity * 100
      defaultValue: (Settings.getDefaultValue("osd.backgroundOpacity") || 1) * 100
      onMoved: value => Settings.data.osd.backgroundOpacity = value / 100
      text: Math.round(Settings.data.osd.backgroundOpacity * 100) + "%"
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.osd.duration-auto-hide-label")
      description: I18n.tr("panels.osd.duration-auto-hide-description")
      from: 500
      to: 5000
      stepSize: 100
      showReset: true
      value: Settings.data.osd.autoHideMs
      defaultValue: Settings.getDefaultValue("osd.autoHideMs")
      onMoved: value => Settings.data.osd.autoHideMs = value
      text: Math.round(Settings.data.osd.autoHideMs / 1000 * 10) / 10 + "s"
    }

    NToggle {
      label: I18n.tr("panels.umbriel.submap-indicator")
      description: I18n.tr("panels.umbriel.submap-indicator-description")
      visible: CompositorService.isUmbriel
      checked: Settings.data.umbriel.showSubmapIndicator
      defaultValue: Settings.getDefaultValue("umbriel.showSubmapIndicator")
      onToggled: value => Settings.data.umbriel.showSubmapIndicator = value
    }

    NText {
      text: I18n.tr("panels.osd.monitors-desc")
      wrapMode: Text.WordWrap
      Layout.fillWidth: true
    }

    Repeater {
      model: Quickshell.screens || []
      delegate: NCheckbox {
        Layout.fillWidth: true
        readonly property real compositorScale: {
          const info = CompositorService.displayScales[modelData.name];
          return (info && info.scale) ? info.scale : 1.0;
        }
        label: modelData.name || I18n.tr("common.unknown")
        description: {
          I18n.tr("system.monitor-description", {
                    "model": modelData.model,
                    "width": modelData.width * compositorScale,
                    "height": modelData.height * compositorScale,
                    "scale": compositorScale
                  });
        }
        checked: (Settings.data.osd.monitors || []).indexOf(modelData.name) !== -1
        onToggled: checked => {
          if (checked) {
            Settings.data.osd.monitors = root.addMonitor(Settings.data.osd.monitors, modelData.name);
          } else {
            Settings.data.osd.monitors = root.removeMonitor(Settings.data.osd.monitors, modelData.name);
          }
        }
      }
    }
  }
  NSettingsSection {
    title: I18n.tr("panels.osd.show-keys-enabled-label")
    icon: "keyboard"
    NToggle {
      label: I18n.tr("panels.osd.show-keys-enabled-label")
      description: I18n.tr("panels.osd.show-keys-enabled-description")
      checked: Settings.data.showKeys.captureEnabled
      defaultValue: Settings.getDefaultValue("showKeys.captureEnabled")
      onToggled: checked => ShowKeysService.setCaptureEnabled(checked)
    }

    NTextInput {
      Layout.fillWidth: true
      label: I18n.tr("panels.osd.show-keys-device-label")
      description: I18n.tr("panels.osd.show-keys-device-description")
      text: Settings.data.showKeys.evtestDevice
      defaultValue: Settings.getDefaultValue("showKeys.evtestDevice")
      onEditingFinished: Settings.data.showKeys.evtestDevice = text.trim()
    }

    NComboBox {
      Layout.fillWidth: true
      label: I18n.tr("panels.osd.show-keys-position-label")
      model: [
        {
          "key": "top",
          "name": I18n.tr("positions.top-center")
        },
        {
          "key": "bottom",
          "name": I18n.tr("positions.bottom-center")
        }
      ]
      currentKey: Settings.data.showKeys.position
      defaultValue: Settings.getDefaultValue("showKeys.position")
      onSelected: key => Settings.data.showKeys.position = key
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.osd.show-keys-hide-delay-label")
      from: 1
      to: 10
      stepSize: 1
      showReset: true
      value: Settings.data.showKeys.hideDelaySec
      defaultValue: Settings.getDefaultValue("showKeys.hideDelaySec")
      onMoved: value => Settings.data.showKeys.hideDelaySec = Math.round(value)
      text: Math.round(Settings.data.showKeys.hideDelaySec) + "s"
    }
  }
}
