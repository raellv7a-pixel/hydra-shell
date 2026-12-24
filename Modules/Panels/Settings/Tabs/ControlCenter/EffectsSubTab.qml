pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "../../../ControlCenter/MotionStudio.js" as MotionStudio

ColumnLayout {
  id: root

  readonly property var options: MotionStudio.normalize(Settings.data.controlCenter.motionOptions)

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginL

  function dtr(key) {
    return I18n.tr("panels.dashboard." + key);
  }

  function visualizerModel() {
    return [
      { "key": "none", "name": root.dtr("visualizerNone") },
      { "key": "silk", "name": root.dtr("effectSilk") },
      { "key": "bars", "name": root.dtr("visualizerBars") },
      { "key": "mirror", "name": root.dtr("settingsVisualizerMirror") },
      { "key": "wave", "name": root.dtr("visualizerWave") },
      { "key": "ribbon", "name": root.dtr("settingsVisualizerRibbon") },
      { "key": "halo", "name": root.dtr("effectHalo") },
      { "key": "field", "name": root.dtr("effectField") },
      { "key": "embers", "name": root.dtr("effectEmbers") },
      { "key": "shock", "name": root.dtr("visualizerShock") },
      { "key": "pulse", "name": root.dtr("visualizerPulse") },
      { "key": "nebula", "name": root.dtr("visualizerNebula") },
      { "key": "aurora", "name": root.dtr("visualizerAurora") },
      { "key": "constellation", "name": root.dtr("visualizerConstellation") },
      { "key": "radar", "name": root.dtr("visualizerRadar") }
    ];
  }

  function sliderEffectModel() {
    return [
      { "key": "none", "name": root.dtr("sliderEffectNone") },
      { "key": "silk", "name": root.dtr("effectSilk") },
      { "key": "wave", "name": root.dtr("sliderEffectWave") },
      { "key": "zigzag", "name": root.dtr("sliderEffectZigzag") },
      { "key": "pulse", "name": root.dtr("sliderEffectPulse") },
      { "key": "bars", "name": root.dtr("sliderEffectBars") },
      { "key": "spectrum", "name": root.dtr("sliderEffectSpectrum") },
      { "key": "filament", "name": root.dtr("sliderEffectFilament") },
      { "key": "ripple", "name": root.dtr("sliderEffectRipple") },
      { "key": "glow", "name": root.dtr("sliderEffectGlow") },
      { "key": "wavy_fill", "name": root.dtr("sliderEffectWavyFill") },
      { "key": "blocks", "name": root.dtr("sliderEffectBlocks") },
      { "key": "dots", "name": root.dtr("sliderEffectDots") },
      { "key": "halo", "name": root.dtr("effectHalo") },
      { "key": "field", "name": root.dtr("effectField") },
      { "key": "embers", "name": root.dtr("effectEmbers") },
      { "key": "comet", "name": root.dtr("settingsSliderEffectComet") },
      { "key": "aurora", "name": root.dtr("settingsSliderEffectAurora") }
    ];
  }

  function colorModeModel() {
    return [
      { "key": "theme", "name": root.dtr("studioColorModeTheme") },
      { "key": "cover", "name": root.dtr("studioColorModeCover") },
      { "key": "custom", "name": root.dtr("studioColorModeCustom") }
    ];
  }

  function frequencyModel() {
    return [
      { "key": "balanced", "name": root.dtr("studioFrequencyBalanced") },
      { "key": "bass", "name": root.dtr("studioFrequencyBass") },
      { "key": "treble", "name": root.dtr("studioFrequencyTreble") }
    ];
  }

  function silenceModel() {
    return [
      { "key": "rest", "name": root.dtr("studioSilenceRest") },
      { "key": "drift", "name": root.dtr("studioSilenceDrift") }
    ];
  }

  function presetModel() {
    const keys = MotionStudio.PRESET_KEYS;
    const model = [];
    for (let i = 0; i < keys.length; i++) {
      model.push({
                   "key": keys[i],
                   "name": root.presetName(keys[i])
                 });
    }
    return model;
  }

  function presetName(key) {
    switch (key) {
    case "luminous":
      return root.dtr("presetLuminous");
    case "ambient":
      return root.dtr("presetAmbient");
    case "rhythm":
      return root.dtr("presetRhythm");
    case "studio":
      return root.dtr("presetStudio");
    case "cinema":
      return root.dtr("presetCinema");
    case "minimal":
      return root.dtr("presetMinimal");
    default:
      return root.dtr("presetCustom");
    }
  }

  function updateOption(key, value) {
    Settings.setControlCenterMotionOptions(MotionStudio.withOption(Settings.data.controlCenter.motionOptions, key, value));
  }

  function applyPreset(key) {
    Settings.setControlCenterMotionOptions(MotionStudio.withPreset(Settings.data.controlCenter.motionOptions, key));
  }

  function resetOptions(keys) {
    Settings.setControlCenterMotionOptions(MotionStudio.resetKeys(Settings.data.controlCenter.motionOptions, keys));
  }

  function resetVisualizerSection() {
    Settings.data.controlCenter.mediaVisualizerEffect = MotionStudio.DEFAULT_MEDIA_EFFECT;
    root.resetOptions(["intensity", "speed", "smoothing", "colorMode", "customColor", "density", "thickness", "glow", "opacity"]);
  }

  function resetVolumeSection() {
    Settings.data.controlCenter.audioSliderEffect = MotionStudio.DEFAULT_AUDIO_EFFECT;
    root.resetOptions(["sensitivity", "attack", "release", "bassGain", "midGain", "trebleGain"]);
  }

  function resetMicSection() {
    Settings.data.controlCenter.microphoneSliderEffect = MotionStudio.DEFAULT_MIC_EFFECT;
    Settings.data.controlCenter.microphoneVisualizerEnabled = false;
    root.resetOptions(["peakHold"]);
  }

  function resetAtmosphereSection() {
    root.resetOptions(["frequency", "bands", "ambient", "pointer", "silence", "profilePulse"]);
  }

  function hex2(value) {
    const h = Math.max(0, Math.min(255, Math.round(value))).toString(16);
    return h.length < 2 ? "0" + h : h;
  }

  function colorToHex(color) {
    if (color === undefined || color === null)
      return MotionStudio.DEFAULTS.customColor;
    return "#" + root.hex2(Number(color.r) * 255) + root.hex2(Number(color.g) * 255) + root.hex2(Number(color.b) * 255);
  }

  // Preview first: the real control center components respond to every change.
  NSettingsSection {
    title: root.dtr("studioTitle")
    icon: "sparkles"
    description: root.dtr("studioPreviewDesc")

    MotionStudioPreview {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      options: root.options
    }
  }

  NSettingsSection {
    title: root.dtr("studioPresetsTitle")
    icon: "sparkles"
    description: root.dtr("studioPresetDesc")

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioPresetLabel")
      currentKey: root.options.preset
      model: root.presetModel()
      onSelected: key => root.applyPreset(key)
      defaultValue: MotionStudio.DEFAULT_PRESET
    }
  }

  NSettingsSection {
    title: root.dtr("studioSectionVisualizer")
    icon: "music"
    description: root.dtr("studioSectionVisualizerDesc")

    headerAction: Component {
      NIconButton {
        icon: "restore"
        tooltipText: root.dtr("studioResetSection")
        baseSize: Style.baseWidgetSize * 0.82
        onClicked: root.resetVisualizerSection()
      }
    }

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioStyle")
      description: root.dtr("studioStyleDesc")
      currentKey: Settings.data.controlCenter.mediaVisualizerEffect
      model: root.visualizerModel()
      onSelected: key => Settings.data.controlCenter.mediaVisualizerEffect = key
      defaultValue: MotionStudio.DEFAULT_MEDIA_EFFECT
    }

    NValueSlider {
      Layout.fillWidth: true
      label: root.dtr("studioIntensity")
      description: root.dtr("studioIntensityDesc")
      from: MotionStudio.RANGES.intensity[0]
      to: MotionStudio.RANGES.intensity[1]
      stepSize: MotionStudio.RANGES.intensity[2]
      value: root.options.intensity
      text: MotionStudio.formatMultiplier(root.options.intensity)
      defaultValue: MotionStudio.DEFAULTS.intensity
      showReset: true
      onMoved: val => root.updateOption("intensity", val)
    }

    NValueSlider {
      Layout.fillWidth: true
      label: root.dtr("studioSpeed")
      description: root.dtr("studioSpeedDesc")
      from: MotionStudio.RANGES.speed[0]
      to: MotionStudio.RANGES.speed[1]
      stepSize: MotionStudio.RANGES.speed[2]
      value: root.options.speed
      text: MotionStudio.formatMultiplier(root.options.speed)
      defaultValue: MotionStudio.DEFAULTS.speed
      showReset: true
      onMoved: val => root.updateOption("speed", val)
    }

    NValueSlider {
      Layout.fillWidth: true
      label: root.dtr("studioSmoothing")
      description: root.dtr("studioSmoothingDesc")
      from: MotionStudio.RANGES.smoothing[0]
      to: MotionStudio.RANGES.smoothing[1]
      stepSize: MotionStudio.RANGES.smoothing[2]
      value: root.options.smoothing
      text: MotionStudio.formatMultiplier(root.options.smoothing)
      defaultValue: MotionStudio.DEFAULTS.smoothing
      showReset: true
      onMoved: val => root.updateOption("smoothing", val)
    }

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioColors")
      description: root.dtr("studioColorsDesc")
      currentKey: root.options.colorMode
      model: root.colorModeModel()
      onSelected: key => root.updateOption("colorMode", key)
      defaultValue: MotionStudio.DEFAULTS.colorMode
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.options.colorMode === "custom"
      spacing: Style.marginS

      NLabel {
        Layout.fillWidth: true
        label: root.dtr("studioCustomColor")
        description: root.dtr("studioCustomColorDesc")
      }

      NColorPicker {
        Layout.preferredWidth: Style.sliderWidth
        Layout.preferredHeight: Style.baseWidgetSize
        selectedColor: root.options.customColor
        onColorSelected: color => root.updateOption("customColor", root.colorToHex(color))
      }
    }

    MotionStudioAdvanced {
      Layout.fillWidth: true
      label: root.dtr("studioAdvanced")
      description: root.dtr("studioAdvancedDesc")

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioDensity")
        description: root.dtr("studioDensityDesc")
        from: MotionStudio.RANGES.density[0]
        to: MotionStudio.RANGES.density[1]
        stepSize: MotionStudio.RANGES.density[2]
        value: root.options.density
        text: MotionStudio.formatMultiplier(root.options.density)
        defaultValue: MotionStudio.DEFAULTS.density
        showReset: true
        onMoved: val => root.updateOption("density", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioThickness")
        description: root.dtr("studioThicknessDesc")
        from: MotionStudio.RANGES.thickness[0]
        to: MotionStudio.RANGES.thickness[1]
        stepSize: MotionStudio.RANGES.thickness[2]
        value: root.options.thickness
        text: MotionStudio.formatMultiplier(root.options.thickness)
        defaultValue: MotionStudio.DEFAULTS.thickness
        showReset: true
        onMoved: val => root.updateOption("thickness", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioGlow")
        description: root.dtr("studioGlowDesc")
        from: MotionStudio.RANGES.glow[0]
        to: MotionStudio.RANGES.glow[1]
        stepSize: MotionStudio.RANGES.glow[2]
        value: root.options.glow
        text: MotionStudio.formatMultiplier(root.options.glow)
        defaultValue: MotionStudio.DEFAULTS.glow
        showReset: true
        onMoved: val => root.updateOption("glow", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioOpacity")
        description: root.dtr("studioOpacityDesc")
        from: MotionStudio.RANGES.opacity[0]
        to: MotionStudio.RANGES.opacity[1]
        stepSize: MotionStudio.RANGES.opacity[2]
        value: root.options.opacity
        text: MotionStudio.formatMultiplier(root.options.opacity)
        defaultValue: MotionStudio.DEFAULTS.opacity
        showReset: true
        onMoved: val => root.updateOption("opacity", val)
      }
    }
  }

  NSettingsSection {
    title: root.dtr("studioSectionVolume")
    icon: "volume"
    description: root.dtr("studioSectionVolumeDesc")

    headerAction: Component {
      NIconButton {
        icon: "restore"
        tooltipText: root.dtr("studioResetSection")
        baseSize: Style.baseWidgetSize * 0.82
        onClicked: root.resetVolumeSection()
      }
    }

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioStyle")
      description: root.dtr("studioStyleDesc")
      currentKey: Settings.data.controlCenter.audioSliderEffect
      model: root.sliderEffectModel()
      onSelected: key => Settings.data.controlCenter.audioSliderEffect = key
      defaultValue: MotionStudio.DEFAULT_AUDIO_EFFECT
    }

    MotionStudioAdvanced {
      Layout.fillWidth: true
      label: root.dtr("studioAdvanced")
      description: root.dtr("studioAdvancedDesc")

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioSensitivity")
        description: root.dtr("studioSensitivityDesc")
        from: MotionStudio.RANGES.sensitivity[0]
        to: MotionStudio.RANGES.sensitivity[1]
        stepSize: MotionStudio.RANGES.sensitivity[2]
        value: root.options.sensitivity
        text: MotionStudio.formatMultiplier(root.options.sensitivity)
        defaultValue: MotionStudio.DEFAULTS.sensitivity
        showReset: true
        onMoved: val => root.updateOption("sensitivity", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioAttack")
        description: root.dtr("studioAttackDesc")
        from: MotionStudio.RANGES.attack[0]
        to: MotionStudio.RANGES.attack[1]
        stepSize: MotionStudio.RANGES.attack[2]
        value: root.options.attack
        text: MotionStudio.formatMs(root.options.attack)
        defaultValue: MotionStudio.DEFAULTS.attack
        showReset: true
        onMoved: val => root.updateOption("attack", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioRelease")
        description: root.dtr("studioReleaseDesc")
        from: MotionStudio.RANGES.release[0]
        to: MotionStudio.RANGES.release[1]
        stepSize: MotionStudio.RANGES.release[2]
        value: root.options.release
        text: MotionStudio.formatMs(root.options.release)
        defaultValue: MotionStudio.DEFAULTS.release
        showReset: true
        onMoved: val => root.updateOption("release", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioBassGain")
        description: root.dtr("studioBassGainDesc")
        from: MotionStudio.RANGES.bassGain[0]
        to: MotionStudio.RANGES.bassGain[1]
        stepSize: MotionStudio.RANGES.bassGain[2]
        value: root.options.bassGain
        text: MotionStudio.formatMultiplier(root.options.bassGain)
        defaultValue: MotionStudio.DEFAULTS.bassGain
        showReset: true
        onMoved: val => root.updateOption("bassGain", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioMidGain")
        description: root.dtr("studioMidGainDesc")
        from: MotionStudio.RANGES.midGain[0]
        to: MotionStudio.RANGES.midGain[1]
        stepSize: MotionStudio.RANGES.midGain[2]
        value: root.options.midGain
        text: MotionStudio.formatMultiplier(root.options.midGain)
        defaultValue: MotionStudio.DEFAULTS.midGain
        showReset: true
        onMoved: val => root.updateOption("midGain", val)
      }

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioTrebleGain")
        description: root.dtr("studioTrebleGainDesc")
        from: MotionStudio.RANGES.trebleGain[0]
        to: MotionStudio.RANGES.trebleGain[1]
        stepSize: MotionStudio.RANGES.trebleGain[2]
        value: root.options.trebleGain
        text: MotionStudio.formatMultiplier(root.options.trebleGain)
        defaultValue: MotionStudio.DEFAULTS.trebleGain
        showReset: true
        onMoved: val => root.updateOption("trebleGain", val)
      }
    }
  }

  NSettingsSection {
    title: root.dtr("studioSectionMic")
    icon: "microphone"
    description: root.dtr("studioSectionMicDesc")

    headerAction: Component {
      NIconButton {
        icon: "restore"
        tooltipText: root.dtr("studioResetSection")
        baseSize: Style.baseWidgetSize * 0.82
        onClicked: root.resetMicSection()
      }
    }

    NToggle {
      Layout.fillWidth: true
      label: root.dtr("micVisualizerEnabled")
      description: root.dtr("micVisualizerPrivacy")
      checked: Settings.data.controlCenter.microphoneVisualizerEnabled
      onToggled: checked => Settings.data.controlCenter.microphoneVisualizerEnabled = checked
      defaultValue: false
    }

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioStyle")
      description: root.dtr("studioStyleDesc")
      currentKey: Settings.data.controlCenter.microphoneSliderEffect
      model: root.sliderEffectModel()
      onSelected: key => Settings.data.controlCenter.microphoneSliderEffect = key
      defaultValue: MotionStudio.DEFAULT_MIC_EFFECT
    }

    MotionStudioAdvanced {
      Layout.fillWidth: true
      label: root.dtr("studioAdvanced")
      description: root.dtr("studioAdvancedDesc")

      NValueSlider {
        Layout.fillWidth: true
        label: root.dtr("studioPeakHold")
        description: root.dtr("studioPeakHoldDesc")
        from: MotionStudio.RANGES.peakHold[0]
        to: MotionStudio.RANGES.peakHold[1]
        stepSize: MotionStudio.RANGES.peakHold[2]
        value: root.options.peakHold
        text: MotionStudio.formatMs(root.options.peakHold)
        defaultValue: MotionStudio.DEFAULTS.peakHold
        showReset: true
        onMoved: val => root.updateOption("peakHold", val)
      }
    }
  }

  NSettingsSection {
    title: root.dtr("studioSectionAtmosphere")
    icon: "sparkles"
    description: root.dtr("studioSectionAtmosphereDesc")

    headerAction: Component {
      NIconButton {
        icon: "restore"
        tooltipText: root.dtr("studioResetSection")
        baseSize: Style.baseWidgetSize * 0.82
        onClicked: root.resetAtmosphereSection()
      }
    }

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioFrequency")
      description: root.dtr("studioFrequencyDesc")
      currentKey: root.options.frequency
      model: root.frequencyModel()
      onSelected: key => root.updateOption("frequency", key)
      defaultValue: MotionStudio.DEFAULTS.frequency
    }

    NValueSlider {
      Layout.fillWidth: true
      label: root.dtr("studioBands")
      description: root.dtr("studioBandsDesc")
      from: MotionStudio.RANGES.bands[0]
      to: MotionStudio.RANGES.bands[1]
      stepSize: MotionStudio.RANGES.bands[2]
      value: root.options.bands
      text: MotionStudio.formatCount(root.options.bands)
      defaultValue: MotionStudio.DEFAULTS.bands
      showReset: true
      onMoved: val => root.updateOption("bands", Math.round(val))
    }

    NToggle {
      Layout.fillWidth: true
      label: root.dtr("studioAmbient")
      description: root.dtr("studioAmbientDesc")
      checked: root.options.ambient
      onToggled: checked => root.updateOption("ambient", checked)
      defaultValue: MotionStudio.DEFAULTS.ambient
    }

    NToggle {
      Layout.fillWidth: true
      label: root.dtr("studioPointer")
      description: root.dtr("studioPointerDesc")
      checked: root.options.pointer
      onToggled: checked => root.updateOption("pointer", checked)
      defaultValue: MotionStudio.DEFAULTS.pointer
    }

    NToggle {
      Layout.fillWidth: true
      label: root.dtr("studioProfilePulse")
      description: root.dtr("studioProfilePulseDesc")
      checked: root.options.profilePulse
      onToggled: checked => root.updateOption("profilePulse", checked)
      defaultValue: MotionStudio.DEFAULTS.profilePulse
    }

    NComboBox {
      Layout.fillWidth: true
      label: root.dtr("studioSilence")
      description: root.dtr("studioSilenceDesc")
      currentKey: root.options.silence
      model: root.silenceModel()
      onSelected: key => root.updateOption("silence", key)
      defaultValue: MotionStudio.DEFAULTS.silence
    }
  }

  NSettingsSection {
    title: root.dtr("settingsPerformanceEnergy")
    icon: "battery"

    NToggle {
      Layout.fillWidth: true
      label: root.dtr("settingsFollowShellPerf")
      description: root.dtr("settingsFollowShellPerfDesc")
      checked: Settings.data.controlCenter.followHydraPerformanceMode
      onToggled: checked => Settings.data.controlCenter.followHydraPerformanceMode = checked
      defaultValue: Settings.getDefaultValue("controlCenter.followHydraPerformanceMode")
    }

    NToggle {
      Layout.fillWidth: true
      label: root.dtr("settingsPowerSaver")
      description: root.dtr("settingsPowerSaverDesc")
      checked: Settings.data.controlCenter.powerSaverPerformanceMode
      onToggled: checked => Settings.data.controlCenter.powerSaverPerformanceMode = checked
      defaultValue: Settings.getDefaultValue("controlCenter.powerSaverPerformanceMode")
    }
  }

  Rectangle {
    Layout.fillHeight: true
  }
}
