import QtQuick
import qs.Commons
import "../MotionStudio.js" as MotionStudio

// Single shared, time-based audio motion state for the Control Center.
// All visual consumers read `panelRoot.motion` instead of each running their
// own audio timers. Levels are normalized to 0..1; `phase` is in radians.
Item {
  id: root

  property var values: []
  property var options: ({})
  property bool enabledForAudio: false

  // Lifecycle helpers supplied by the host panel. `active` is false while
  // hidden, in performance mode, or when reduced motion is requested.
  property bool active: true
  property bool phaseRequested: false

  readonly property var opts: MotionStudio.normalize(root.options)
  readonly property bool driftActive: root.opts.ambient && root.opts.silence === "drift"
  readonly property bool treeAllowed: {
    let item = root.parent;
    while (item) {
      if (item.motionAllowed !== undefined && item.motionAllowed !== true)
        return false;
      if (item.visible === false)
        return false;
      item = item.parent ?? null;
    }
    return true;
  }

  readonly property bool hasSignal: {
    if (!root.active || !root.enabledForAudio || !root.values)
      return false;
    const length = root.values.length;
    if (length === undefined || length <= 0)
      return false;
    for (let i = 0; i < length; i++) {
      if (Number(root.values[i] || 0) > 0.003)
        return true;
    }
    return false;
  }

  readonly property bool running: root.active && root.treeAllowed && Luminous.motion && (root.driftActive || root.phaseRequested || root.hasSignal || !root._settled)

  property real _energy: 0
  property real _bass: 0
  property real _mid: 0
  property real _treble: 0
  property real _peak: 0
  property real _onset: 0
  property real _pulse: 0
  property real _activity: 0
  property real _phase: 0

  readonly property real energy: root._energy
  readonly property real bass: root._bass
  readonly property real mid: root._mid
  readonly property real treble: root._treble
  readonly property real peak: root._peak
  readonly property real onset: root._onset
  readonly property real pulse: root._pulse
  readonly property real activity: root._activity
  readonly property real phase: root._phase
  property var bands: []

  property bool _settled: true
  property real _lastTick: 0
  property real _prevRawEnergy: 0
  property real _fluxAvg: 0
  property real _cooldown: 0
  property real _peakHoldLeft: 0
  property var _bandLevels: []

  function clamp(value, minValue, maxValue) {
    return Math.max(minValue, Math.min(maxValue, value));
  }

  function alphaFor(milliseconds, dt) {
    if (!(milliseconds > 0) || !(dt > 0))
      return 1;
    return 1 - Math.exp(-dt / (milliseconds / 1000));
  }

  function syncBands() {
    const count = root.opts.bands;
    if (!root._bandLevels || root._bandLevels.length !== count) {
      root._bandLevels = new Array(count).fill(0);
      root.bands = new Array(count).fill(0);
    }
  }

  function restNow() {
    root._energy = 0;
    root._bass = 0;
    root._mid = 0;
    root._treble = 0;
    root._peak = 0;
    root._onset = 0;
    root._pulse = 0;
    root._activity = 0;
    root._prevRawEnergy = 0;
    root._fluxAvg = 0;
    root._cooldown = 0;
    root._peakHoldLeft = 0;
    root._settled = true;
    root._lastTick = 0;
    const count = root.opts.bands;
    root._bandLevels = new Array(count).fill(0);
    root.bands = new Array(count).fill(0);
  }

  function advancePhase(dt, audioInput) {
    const speed = root.opts.speed;
    if (!(speed > 0))
      return;
    if (!audioInput && !root.phaseRequested && !root.driftActive)
      return;
    let rate = 3.2 * speed;
    if (!audioInput && !root.phaseRequested)
      rate *= 0.35;
    const twoPi = Math.PI * 2;
    let next = (root._phase + dt * rate) % twoPi;
    if (next < 0)
      next += twoPi;
    root._phase = next;
  }

  function tick() {
    const now = Date.now();
    const last = root._lastTick;
    root._lastTick = now;
    let dt = last > 0 ? (now - last) / 1000 : 1 / 60;
    dt = Math.max(0.001, Math.min(0.1, dt));

    const opts = root.opts;
    const audioInput = root.active && root.enabledForAudio && root.hasSignal;

    // Settled with only phase drift/legacy animation requested: skip all
    // amplitude and band work, keep the timer cheap.
    if (!audioInput && root._settled) {
      root.advancePhase(dt, false);
      return;
    }

    const values = root.values;
    const valueCount = values && values.length !== undefined ? values.length : 0;

    let rawBass = 0;
    let rawMid = 0;
    let rawTreble = 0;
    let rawEnergy = 0;

    if (audioInput && valueCount > 0) {
      let bassEnd = Math.max(1, Math.floor(valueCount * 0.24));
      let midEnd = Math.max(bassEnd + 1, Math.floor(valueCount * 0.64));
      if (valueCount < 3) {
        bassEnd = valueCount;
        midEnd = valueCount;
      }

      let bassSum = 0;
      let bassCount = 0;
      let bassMax = 0;
      let midSum = 0;
      let midCount = 0;
      let midMax = 0;
      let trebleSum = 0;
      let trebleCount = 0;
      let trebleMax = 0;

      for (let i = 0; i < valueCount; i++) {
        const sample = root.clamp(Number(values[i] || 0), 0, 1);
        if (i < bassEnd) {
          bassSum += sample;
          bassCount++;
          if (sample > bassMax)
            bassMax = sample;
        } else if (i < midEnd) {
          midSum += sample;
          midCount++;
          if (sample > midMax)
            midMax = sample;
        } else {
          trebleSum += sample;
          trebleCount++;
          if (sample > trebleMax)
            trebleMax = sample;
        }
      }

      const bassBase = bassCount > 0 ? (bassSum / bassCount) * 0.62 + bassMax * 0.38 : 0;
      const midBase = midCount > 0 ? (midSum / midCount) * 0.62 + midMax * 0.38 : 0;
      const trebleBase = trebleCount > 0 ? (trebleSum / trebleCount) * 0.62 + trebleMax * 0.38 : 0;

      let bassBoost = 1;
      let midBoost = 1;
      let trebleBoost = 1;
      if (opts.frequency === "bass") {
        bassBoost = 1.35;
        midBoost = 0.9;
        trebleBoost = 0.68;
      } else if (opts.frequency === "treble") {
        bassBoost = 0.68;
        midBoost = 0.9;
        trebleBoost = 1.35;
      }

      const gain = opts.sensitivity;
      rawBass = root.clamp(bassBase * gain * opts.bassGain * bassBoost, 0, 1);
      rawMid = root.clamp(midBase * gain * opts.midGain * midBoost, 0, 1);
      rawTreble = root.clamp(trebleBase * gain * opts.trebleGain * trebleBoost, 0, 1);
      const mix = rawBass * 0.46 + rawMid * 0.34 + rawTreble * 0.2;
      const strongest = Math.max(rawBass, rawMid, rawTreble);
      rawEnergy = root.clamp(mix * 0.65 + strongest * 0.35, 0, 1);
    }

    const smoothing = Math.max(0, opts.smoothing);
    const attackMs = Math.max(0, opts.attack * smoothing);
    const releaseMs = Math.max(0, opts.release * smoothing);
    const attackAlpha = root.alphaFor(attackMs, dt);
    const releaseAlpha = root.alphaFor(releaseMs, dt);

    function smooth(current, target) {
      const alpha = target >= current ? attackAlpha : releaseAlpha;
      return current + (target - current) * alpha;
    }

    let energy = smooth(root._energy, rawEnergy);
    let bass = smooth(root._bass, rawBass);
    let mid = smooth(root._mid, rawMid);
    let treble = smooth(root._treble, rawTreble);

    // Adaptive transient detection with cooldown. The flux average adapts to
    // the loudness of the material so quiet music still produces beats.
    let prevRawEnergy = root._prevRawEnergy;
    let fluxAvg = root._fluxAvg;
    let cooldown = root._cooldown;
    let onset = root._onset;
    let pulse = root._pulse;

    if (audioInput) {
      const flux = Math.max(0, rawEnergy - prevRawEnergy);
      const threshold = Math.max(0.012, fluxAvg * 2.2 + 0.008);
      cooldown = Math.max(0, cooldown - dt);
      if (flux > threshold && cooldown <= 0) {
        const strength = root.clamp((flux - threshold) * 5.0 + 0.12, 0, 1);
        onset = Math.max(onset, strength);
        pulse = Math.max(pulse, strength);
        cooldown = 0.14;
      }
      fluxAvg += (flux - fluxAvg) * root.alphaFor(350, dt);
      prevRawEnergy = rawEnergy;
    } else {
      prevRawEnergy *= Math.max(0, 1 - dt * 12);
      fluxAvg *= Math.max(0, 1 - dt * 2.5);
      cooldown = Math.max(0, cooldown - dt);
    }

    onset = Math.max(0, onset - onset * root.alphaFor(90, dt));
    pulse = Math.max(0, pulse - pulse * root.alphaFor(300, dt));

    let activity = root._activity;
    const rawActivity = audioInput ? root.clamp(rawEnergy * 1.15 + pulse * 0.1, 0, 1) : 0;
    const activityAlpha = root.alphaFor(rawActivity >= activity ? 140 : 900, dt);
    activity += (rawActivity - activity) * activityAlpha;

    let peak = root._peak;
    let peakHoldLeft = root._peakHoldLeft;
    const rawPeak = Math.max(rawBass, rawMid, rawTreble, rawEnergy);
    if (rawPeak >= peak) {
      peak = rawPeak;
      peakHoldLeft = opts.peakHold / 1000;
    } else if (peakHoldLeft > 0) {
      peakHoldLeft = Math.max(0, peakHoldLeft - dt);
    } else {
      peak += (rawPeak - peak) * root.alphaFor(Math.max(60, opts.release), dt);
    }

    root.advancePhase(dt, audioInput);

    // Resample and smooth the output bands. The internal array is mutated in
    // place; the public array is replaced only when values actually change.
    const bandCount = opts.bands;
    if (!root._bandLevels || root._bandLevels.length !== bandCount) {
      root._bandLevels = new Array(bandCount).fill(0);
      root.bands = new Array(bandCount).fill(0);
    }
    const bandGain = opts.sensitivity;
    let bandsChanged = root.bands.length !== bandCount;
    let maxBand = 0;
    for (let i = 0; i < bandCount; i++) {
      let target = 0;
      if (audioInput && valueCount > 0) {
        const position = bandCount > 1 ? i / (bandCount - 1) : 0;
        const sourcePosition = position * (valueCount - 1);
        const low = Math.floor(sourcePosition);
        const high = Math.min(valueCount - 1, low + 1);
        const fraction = sourcePosition - low;
        const lowValue = root.clamp(Number(values[low] || 0), 0, 1);
        const highValue = root.clamp(Number(values[high] || 0), 0, 1);
        target = root.clamp((lowValue + (highValue - lowValue) * fraction) * bandGain, 0, 1);
      }
      const current = root._bandLevels[i] || 0;
      const alpha = target >= current ? attackAlpha : releaseAlpha;
      const next = current + (target - current) * alpha;
      if (Math.abs(next - current) > 0.00025)
        bandsChanged = true;
      root._bandLevels[i] = next;
      if (next > maxBand)
        maxBand = next;
    }
    if (bandsChanged)
      root.bands = root._bandLevels.slice();

    const epsilon = 0.0008;
    if (!audioInput) {
      if (energy < epsilon)
        energy = 0;
      if (bass < epsilon)
        bass = 0;
      if (mid < epsilon)
        mid = 0;
      if (treble < epsilon)
        treble = 0;
      if (peak < epsilon)
        peak = 0;
      if (onset < epsilon)
        onset = 0;
      if (pulse < epsilon)
        pulse = 0;
      if (activity < epsilon)
        activity = 0;
    }

    const settled = !audioInput && energy === 0 && bass === 0 && mid === 0 && treble === 0 && peak === 0 && onset === 0 && pulse === 0 && maxBand < epsilon;

    if (settled) {
      energy = 0;
      bass = 0;
      mid = 0;
      treble = 0;
      peak = 0;
      onset = 0;
      pulse = 0;
      activity = 0;
      prevRawEnergy = 0;
      fluxAvg = 0;
      cooldown = 0;
      peakHoldLeft = 0;
      root._bandLevels = new Array(bandCount).fill(0);
      root.bands = new Array(bandCount).fill(0);
    }

    root._energy = energy;
    root._bass = bass;
    root._mid = mid;
    root._treble = treble;
    root._peak = peak;
    root._onset = onset;
    root._pulse = pulse;
    root._activity = activity;
    root._prevRawEnergy = prevRawEnergy;
    root._fluxAvg = fluxAvg;
    root._cooldown = cooldown;
    root._peakHoldLeft = peakHoldLeft;
    root._settled = settled;
  }

  Component.onCompleted: {
    root.syncBands();
    if (!Luminous.motion)
      root.restNow();
  }

  onOptsChanged: root.syncBands()

  Connections {
    target: Luminous
    function onMotionChanged() {
      if (!Luminous.motion)
        root.restNow();
    }
  }

  Timer {
    id: ticker
    interval: root.hasSignal || !root._settled ? 16 : 40
    repeat: true
    running: root.running
    onRunningChanged: {
      if (running) {
        root._lastTick = Date.now();
      } else {
        root._lastTick = 0;
      }
    }
    onTriggered: root.tick()
  }
}
