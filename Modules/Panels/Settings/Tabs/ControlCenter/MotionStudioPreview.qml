import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Media
import qs.Widgets
import "../../../ControlCenter/Cards"

// Preview-first stage for the Luminous effects studio. Uses the real control
// center visualizer and slider components against a minimal panelRoot adapter.
// Live SpectrumService audio wins whenever present; otherwise a clearly marked
// local synthetic demo can be played and paused without touching system audio.
ColumnLayout {
  id: root

  required property var options

  property bool demoPlaying: true
  property var demoValues: []
  property var staticValues: []
  property var frozenValues: []
  property real previewVolume: 0.68
  property real previewMic: 0.42

  readonly property string spectrumComponentId: "settings:effects-studio:" + Date.now() + ":" + Math.floor(Math.random() * 100000)
  readonly property bool previewLive: !SpectrumService.isIdle && SpectrumService.values !== undefined && SpectrumService.values.length > 0
  readonly property bool previewActive: root.previewLive || root.demoPlaying
  readonly property bool reducedMotion: !Luminous.motion
  readonly property bool shown: {
    let item = root;
    while (item) {
      if (item.visible === false)
        return false;
      item = item.parent ?? null;
    }
    return true;
  }
  readonly property var previewValues: {
    if (!Luminous.motion)
      return root.frozenValues.length > 0 ? root.frozenValues : root.staticValues;
    if (root.previewLive)
      return SpectrumService.values;
    return root.demoPlaying ? root.demoValues : root.staticValues;
  }
  readonly property real previewEnergy: {
    const value = Number(motionItem.energy);
    return isFinite(value) ? Math.max(0, Math.min(1, value)) : 0;
  }
  readonly property string sourceLabel: {
    if (!Luminous.motion)
      return root.dtr(root.previewLive ? "studioSourceLiveStill" : "studioSourceDemoStill");
    if (root.previewLive)
      return root.dtr("studioSourceLive");
    return root.demoPlaying ? root.dtr("studioSourceDemo") : root.dtr("studioSourceDemoPaused");
  }

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  function dtr(key) {
    return I18n.tr("panels.dashboard." + key);
  }

  function copyValues(values) {
    const out = [];
    if (!values || values.length === undefined)
      return out;
    for (let i = 0; i < values.length; i++) {
      const value = Number(values[i]);
      out.push(isFinite(value) ? Math.max(0, Math.min(1, value)) : 0);
    }
    return out;
  }

  function buildStaticValues() {
    const out = [];
    const bars = 64;
    for (let i = 0; i < bars; i++) {
      const p = i / Math.max(1, bars - 1);
      const low = Math.exp(-p * 6.5) * 0.62;
      const body = Math.exp(-Math.pow((p - 0.42) / 0.22, 2)) * 0.38;
      const air = Math.exp(-Math.pow((p - 0.8) / 0.2, 2)) * 0.26;
      out.push(Math.max(0.06, Math.min(0.92, 0.12 + low + body + air)));
    }
    return out;
  }

  function stepDemo() {
    const t = Date.now() / 1000;
    const out = [];
    const bars = 64;
    const beat = Math.pow(0.5 + 0.5 * Math.sin(t * 5.9), 8);
    for (let i = 0; i < bars; i++) {
      const p = i / Math.max(1, bars - 1);
      const bass = Math.exp(-p * 7) * (0.42 + 0.46 * beat);
      const mid = Math.exp(-Math.pow((p - 0.42) / 0.2, 2)) * (0.34 + 0.2 * Math.sin(t * 2.3 + i * 0.45));
      const high = Math.exp(-Math.pow((p - 0.8) / 0.22, 2)) * (0.24 + 0.18 * Math.sin(t * 4.1 + i * 0.92)) * (0.5 + 0.5 * Math.pow(0.5 + 0.5 * Math.sin(t * 11), 2));
      const shimmer = 0.08 * Math.abs(Math.sin(t * 1.7 + i * 0.55));
      out.push(Math.max(0.02, Math.min(0.96, bass + mid + high + shimmer)));
    }
    root.demoValues = out;
  }

  function freezeValues() {
    root.frozenValues = root.copyValues(SpectrumService.values);
  }

  function syncSpectrumRegistration() {
    if (root.shown && Luminous.motion)
      SpectrumService.registerComponent(root.spectrumComponentId);
    else
      SpectrumService.unregisterComponent(root.spectrumComponentId);
  }

  function syncFrozenValues() {
    if (Luminous.motion) {
      if (root.frozenValues.length > 0)
        root.frozenValues = [];
      return;
    }
    if (root.shown && root.previewLive)
      root.freezeValues();
  }

  Component.onCompleted: {
    root.staticValues = root.buildStaticValues();
    root.demoValues = root.staticValues;
    root.syncFrozenValues();
    root.syncSpectrumRegistration();
  }

  Component.onDestruction: SpectrumService.unregisterComponent(root.spectrumComponentId)

  onShownChanged: {
    root.syncFrozenValues();
    root.syncSpectrumRegistration();
  }

  onPreviewLiveChanged: root.syncFrozenValues()

  Connections {
    target: Luminous
    function onMotionChanged() {
      root.syncFrozenValues();
      root.syncSpectrumRegistration();
    }
  }

  Connections {
    target: SpectrumService
    function onValuesChanged() {
      if (!Luminous.motion && root.shown && root.previewLive && root.frozenValues.length === 0)
        root.freezeValues();
    }
  }

  QtObject {
    id: previewPanelRoot

    readonly property bool dashboardPerformanceMode: false
    readonly property real panelUnit: Style.uiScaleRatio
    readonly property color m3SurfaceContainerHighest: Style.materialFill(HydraColor.mSurfaceContainerHighest)
    readonly property bool musicActive: root.previewActive
    readonly property var motion: motionItem
    readonly property var motionOptions: root.options
    readonly property bool motionAllowed: Luminous.motion && root.shown
    readonly property real sliderEffectPhase: motionItem ? motionItem.phase : 0

    function clamp(value, minValue, maxValue) {
      return Math.max(minValue, Math.min(maxValue, value));
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.sourceLabel
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightSemiBold
      color: root.previewLive ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
    }

    NIconButton {
      visible: !root.previewLive
      enabled: Luminous.motion
      icon: root.demoPlaying ? "player-pause" : "player-play"
      tooltipText: root.demoPlaying ? root.dtr("studioDemoPause") : root.dtr("studioDemoPlay")
      baseSize: Style.baseWidgetSize * 0.78
      onClicked: root.demoPlaying = !root.demoPlaying
    }
  }

  Rectangle {
    id: stage
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.preferredHeight: Math.round(156 * Style.uiScaleRatio)
    color: HydraColor.mSurfaceContainer
    radius: Style.radiusM
    border.color: HydraColor.mOutline
    border.width: Style.borderS
    clip: true
    Accessible.ignored: true

    Rectangle {
      anchors.fill: parent
      color: HydraColor.mSurfaceContainerLow
    }

    LuminousMotion {
      id: motionItem
      anchors.fill: parent
      values: root.previewValues
      options: root.options
      enabledForAudio: root.previewActive
    }

    MusicVisualizer {
      panelRoot: previewPanelRoot
      anchors.fill: parent
      anchors.margins: Math.round(4 * Style.uiScaleRatio)
      effect: Settings.data.controlCenter.mediaVisualizerEffect
      active: root.previewActive
      values: root.previewValues
      motion: motionItem
      options: root.options
      clipRadius: Math.max(0, Style.radiusM - Math.round(4 * Style.uiScaleRatio))
    }
  }

  Timer {
    interval: 33
    repeat: true
    running: root.shown && Luminous.motion && !root.previewLive && root.demoPlaying
    onTriggered: root.stepDemo()
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginXS

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.dtr("studioPreviewVolume")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }

      NText {
        text: Math.round(root.previewVolume * 100) + "%"
        pointSize: Style.fontSizeS
        family: Settings.data.ui.fontFixed
        color: HydraColor.mOnSurfaceVariant
      }
    }

    ReactiveSlider {
      id: volumePreview
      panelRoot: previewPanelRoot
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      from: 0
      to: 1
      stepSize: 0.01
      value: root.previewVolume
      effect: Settings.data.controlCenter.audioSliderEffect
      effectActive: root.previewActive
      effectLevel: root.previewEnergy
      effectValues: root.previewValues
      overflowEffects: true
      motion: motionItem
      options: root.options
      Accessible.name: root.dtr("studioPreviewVolume")
      Accessible.description: root.dtr("studioPreviewSample")
      onMoved: root.previewVolume = volumePreview.value
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginXS

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.dtr("studioPreviewMic")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }

      NText {
        text: Math.round(root.previewMic * 100) + "%"
        pointSize: Style.fontSizeS
        family: Settings.data.ui.fontFixed
        color: HydraColor.mOnSurfaceVariant
      }
    }

    ReactiveSlider {
      id: micPreview
      panelRoot: previewPanelRoot
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      from: 0
      to: 1
      stepSize: 0.01
      value: root.previewMic
      effect: Settings.data.controlCenter.microphoneSliderEffect
      effectActive: root.previewActive
      effectLevel: root.previewEnergy
      effectValues: root.previewValues
      overflowEffects: true
      motion: motionItem
      options: root.options
      Accessible.name: root.dtr("studioPreviewMic")
      Accessible.description: root.dtr("studioPreviewSample")
      onMoved: root.previewMic = micPreview.value
    }
  }

  NText {
    Layout.fillWidth: true
    text: root.dtr("studioPreviewSample")
    pointSize: Style.fontSizeXS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
  }

  NText {
    Layout.fillWidth: true
    visible: root.reducedMotion
    text: root.dtr("studioMotionReduced")
    pointSize: Style.fontSizeXS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
  }
}
