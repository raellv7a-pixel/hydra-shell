pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Native.Spectrum
import qs.Services.UI

Singleton {
  id: root

  // Register a component that needs audio data, call this when a visualizer becomes active.
  // Pass a unique identifier (e.g., "lockscreen", "controlcenter:screen1", "plugin:fancy-audiovisualizer")
  function registerComponent(componentId) {
    if (!componentId || root._registeredComponents[componentId] === true)
      return;
    const next = Object.assign({}, root._registeredComponents);
    next[componentId] = true;
    root._registeredComponents = next;
    Logger.d("Spectrum", "Component registered:", componentId, "- total:", root._registeredCount);
  }

  // Unregister a component when it no longer needs audio data.
  function unregisterComponent(componentId) {
    if (!componentId || root._registeredComponents[componentId] !== true)
      return;
    const next = Object.assign({}, root._registeredComponents);
    delete next[componentId];
    root._registeredComponents = next;
    Logger.d("Spectrum", "Component unregistered:", componentId, "- total:", root._registeredCount);
  }

  // Check if a component is registered
  function isRegistered(componentId) {
    return root._registeredComponents[componentId] === true;
  }

  function _clearValues() {
    const count = Settings.data && Settings.data.audio ? (Settings.data.audio.spectrumMirrored ? 32 : 64) : 32;
    if (!root.values || root.values.length !== count)
      root.values = new Array(count).fill(0);
    else {
      let nonzero = false;
      for (let i = 0; i < count; i++) {
        if (Number(root.values[i] || 0) !== 0) {
          nonzero = true;
          break;
        }
      }
      if (nonzero)
        root.values = new Array(count).fill(0);
    }
    root.isIdle = true;
  }

  // Component registration - any component needing audio data registers here
  property var _registeredComponents: ({})
  readonly property int _registeredCount: Object.keys(_registeredComponents).length
  property bool _shouldRun: _registeredCount > 0

  property var values: []
  property bool isIdle: true

  // Follow PipeWire late startup and default-sink replacement. The binding is
  // re-evaluated when ready or defaultAudioSink changes, and HydraSpectrum
  // rebuilds its stream whenever the target node changes.
  readonly property var sinkNode: Pipewire.ready ? Pipewire.defaultAudioSink : null
  readonly property bool _sinkReady: root.sinkNode !== null && root.sinkNode !== undefined
  readonly property bool spectrumActive: root._shouldRun && root._sinkReady

  onSinkNodeChanged: root._clearValues()

  onSpectrumActiveChanged: {
    if (!root.spectrumActive)
      root._clearValues();
  }

  HydraSpectrum {
    id: spectrum
    node: root.sinkNode
    enabled: root.spectrumActive
    bandCount: Settings.data.audio.spectrumMirrored ? 32 : 64
    frameRate: Settings.data.audio.spectrumFrameRate
    lowerCutoff: 50
    upperCutoff: 12000
    noiseReduction: 0.77
    smoothing: true

    onValuesChanged: {
      if (!root.spectrumActive) {
        root._clearValues();
        return;
      }
      root.values = spectrum.values;
      root.isIdle = spectrum.idle;
    }

    onIdleChanged: {
      root.isIdle = !root.spectrumActive || spectrum.idle;
      if (!root.spectrumActive)
        root._clearValues();
    }
  }
}
