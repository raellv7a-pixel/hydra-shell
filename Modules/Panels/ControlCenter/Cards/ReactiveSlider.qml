import QtQuick
import QtQuick.Window
import qs.Commons
import qs.Widgets

// Waveform-reactive slider used by every volume/microphone control across
// the dashboard. It inherits the luminous NSlider track, fill, ticks and
// handle; `effect` selects one of the canvas-drawn overlay styles;
// `effectActive`/`effectLevel`/`effectValues` feed live data in. Optional
// `motion`/`options` connect it to LuminousMotion and the shared motion
// settings; reduced motion renders the same state without animation.
NSlider {
  id: reactiveSlider

  luminous: true

  required property var panelRoot

  property string effect: "none"
  property bool effectActive: false
  property real effectLevel: 0
  property var effectValues: []
  property bool overflowEffects: false
  property var motion: panelRoot.motion
  property var options: panelRoot.motionOptions
  property color coverColor: "transparent"

  // Smoothed display state. Kept imperative so mute/decay and drag precision
  // can blend independently from the incoming signal.
  property real visualLevel: 0
  property real visualActivation: 0
  property real interactionGain: 1
  property real localPhase: 0
  property bool hoveredByPointer: false

  readonly property real unitValue: panelRoot && panelRoot.panelUnit !== undefined ? panelRoot.panelUnit : 1
  readonly property bool motionAllowed: panelRoot.motionAllowed !== undefined ? panelRoot.motionAllowed === true : Luminous.motion
  readonly property bool hasMotionModel: motion !== null && motion !== undefined
  readonly property real motionPhase: hasMotionModel ? (Number(motion.phase) || 0) : (motionAllowed ? localPhase : 0)
  readonly property color trackBaseColor: panelRoot && panelRoot.m3SurfaceContainerHighest !== undefined ? panelRoot.m3SurfaceContainerHighest : HydraColor.mSurfaceContainerHighest

  readonly property real intensityScale: _optNumber("intensity", 1, 0, 8)
  readonly property real speedScale: _optNumber("speed", 1, 0, 8)
  readonly property real smoothingScale: _optNumber("smoothing", 1, 0.05, 8)
  readonly property real densityScale: _optNumber("density", 1, 0.25, 8)
  readonly property real thicknessScale: _optNumber("thickness", 1, 0.25, 8)
  readonly property real glowScale: _optNumber("glow", 1, 0, 8)
  readonly property real opacityScale: _optNumber("opacity", 1, 0, 8)
  readonly property int attackMs: Math.round(_optNumber("attack", 45, 0, 4000))
  readonly property int releaseMs: Math.round(_optNumber("release", 260, 0, 4000))
  readonly property string colorModeOption: _optString("colorMode", "theme", ["theme", "cover", "custom"])
  readonly property color customEffectColor: {
    if (colorModeOption !== "custom")
      return "transparent";
    const raw = options && typeof options === "object" ? options.customColor : "";
    return _parseColor(raw);
  }
  readonly property color effectPrimary: {
    if (colorModeOption === "custom" && customEffectColor.a > 0)
      return customEffectColor;
    if (colorModeOption === "cover" && coverColor && coverColor.a > 0)
      return coverColor;
    return HydraColor.mPrimary;
  }
  readonly property color effectSecondary: colorModeOption === "theme" ? HydraColor.mSecondary : HydraColor.blend(effectPrimary, HydraColor.mTertiary, 0.42)
  readonly property color effectTertiary: colorModeOption === "theme" ? HydraColor.mTertiary : HydraColor.blend(effectSecondary, HydraColor.mOnSurface, 0.22)
  readonly property bool ambientDrift: _optBool("ambient", true) && _optString("silence", "rest", ["rest", "drift"]) === "drift"

  readonly property real baseTrackHeight: Math.max(4, Math.round(7 * unitValue * Math.min(thicknessScale, 2.2)))
  readonly property real activeTrackHeight: Math.max(baseTrackHeight, Math.round((8 + _clamp(visualLevel, 0, 1) * 8) * unitValue * Math.min(thicknessScale, 1.8)))
  readonly property bool effectOn: enabled && effect !== "none" && (effectActive || visualActivation > 0.004)
  readonly property real visualTrackHeight: effectOn ? activeTrackHeight : baseTrackHeight
  readonly property real trackCanvasHeight: Math.round(28 * unitValue)
  readonly property real effectCanvasHeight: overflowEffects ? Math.max(trackCanvasHeight, Math.round(42 * unitValue)) : trackCanvasHeight
  readonly property real fillRatio: _clamp(mirrored ? 1 - visualPosition : visualPosition, 0, 1)

  readonly property bool windowVisible: !Window.window || Window.window.visible
  readonly property bool activeEffect: enabled && effect !== "none" && (effectActive || visualActivation > 0.0015 || visualLevel > 0.0015)
  readonly property bool loopNeeded: motionAllowed && visible && windowVisible && activeEffect

  implicitHeight: trackCanvasHeight
  activeFocusOnTab: true

  function _clamp(value, lo, hi) {
    return value < lo ? lo : (value > hi ? hi : value);
  }

  function _optNumber(key, fallback, lo, hi) {
    const o = reactiveSlider.options;
    if (!o || typeof o !== "object")
      return fallback;
    const n = Number(o[key]);
    if (!Number.isFinite(n))
      return fallback;
    return _clamp(n, lo, hi);
  }

  function _optString(key, fallback, allowed) {
    const o = reactiveSlider.options;
    if (!o || typeof o !== "object")
      return fallback;
    const value = o[key];
    return typeof value === "string" && allowed.indexOf(value) >= 0 ? value : fallback;
  }

  function _optBool(key, fallback) {
    const o = reactiveSlider.options;
    if (!o || typeof o !== "object" || o[key] === undefined)
      return fallback;
    return o[key] === true;
  }

  function _parseColor(raw) {
    if (typeof raw !== "string")
      return "transparent";
    const s = raw.trim();
    if (!/^#([0-9a-fA-F]{3,8})$/.test(s) && !/^rgba?\(/.test(s) && !/^hsla?\(/.test(s))
      return "transparent";
    try {
      return Qt.color(s);
    } catch (e) {
      return "transparent";
    }
  }

  function _motionEnergy() {
    if (!reactiveSlider.hasMotionModel || reactiveSlider.motion.running !== true)
      return 0;
    const e = Number(reactiveSlider.motion.energy);
    return Number.isFinite(e) ? _clamp(e, 0, 1) : 0;
  }

  function _targetLevel() {
    if (!reactiveSlider.enabled || reactiveSlider.effect === "none" || !reactiveSlider.effectActive)
      return 0;
    let level = Number(reactiveSlider.effectLevel);
    if (!Number.isFinite(level))
      level = 0;
    level = _clamp(level, 0, 1);
    const motionEnergy = _motionEnergy();
    if (motionEnergy > level)
      level = motionEnergy;
    return level;
  }

  function _snapState() {
    const active = reactiveSlider.effectActive && reactiveSlider.effect !== "none" && reactiveSlider.enabled;
    visualLevel = _targetLevel();
    visualActivation = active ? 1 : 0;
    interactionGain = pressed ? 0.06 : 1;
    if (!motionAllowed)
      localPhase = 0;
    if (active || visualLevel > 0.0015 || visualActivation > 0.0015)
      trackCanvas.requestPaint();
  }

  function _requestPaint() {
    if (activeEffect)
      trackCanvas.requestPaint();
  }

  function _refresh() {
    if (!motionAllowed) {
      _snapState();
      return;
    }
    if (activeEffect || (effectActive && effect !== "none" && enabled))
      trackCanvas.requestPaint();
  }

  function _advance(frameTime) {
    if (!motionAllowed) {
      _snapState();
      return;
    }
    const dt = Math.max(0, Math.min(Number(frameTime) || 0, 0.1));
    if (dt <= 0)
      return;

    const active = effectActive && effect !== "none" && enabled;
    const targetLevel = _targetLevel();
    const targetActivation = active ? 1 : 0;
    const attack = Math.max(8, attackMs * smoothingScale);
    const release = Math.max(20, releaseMs * smoothingScale);
    const kLevel = 1 - Math.exp(-dt * 1000 / (targetLevel > visualLevel ? attack : release));
    visualLevel += (targetLevel - visualLevel) * kLevel;
    const kActivation = 1 - Math.exp(-dt * 1000 / (targetActivation > visualActivation ? attack : release));
    visualActivation += (targetActivation - visualActivation) * kActivation;
    if (!active && visualLevel < 0.0015 && visualActivation < 0.0015) {
      visualLevel = 0;
      visualActivation = 0;
    }
    if (active && visualActivation > 0.999)
      visualActivation = 1;

    // Precision drag suppresses the animated reaction, then it eases back.
    const gainTarget = pressed ? 0.06 : 1;
    const gainTau = pressed ? 70 : Math.max(release, 180);
    interactionGain += (gainTarget - interactionGain) * (1 - Math.exp(-dt * 1000 / gainTau));
    if (Math.abs(interactionGain - gainTarget) < 0.002)
      interactionGain = gainTarget;

    if (!hasMotionModel && (visualLevel > 0.002 || ambientDrift))
      localPhase = (localPhase + (1.8 + visualLevel * 1.6) * speedScale * dt) % (Math.PI * 2);

    if (activeEffect)
      trackCanvas.requestPaint();
  }

  onValueChanged: _requestPaint()
  onVisualPositionChanged: _requestPaint()
  onEffectChanged: _refresh()
  onEffectActiveChanged: _refresh()
  onEffectLevelChanged: _refresh()
  onEffectValuesChanged: _refresh()
  onOverflowEffectsChanged: _requestPaint()
  onEnabledChanged: _refresh()
  onWidthChanged: _requestPaint()
  onHeightChanged: _requestPaint()
  onMotionChanged: _refresh()
  onOptionsChanged: _refresh()
  onMotionAllowedChanged: _snapState()
  onPressedChanged: {
    if (pressed && !activeFocus)
      forceActiveFocus(Qt.MouseFocusReason);
    _refresh();
  }

  Component.onCompleted: {
    if (!motionAllowed)
      _snapState();
  }

  HoverHandler {
    blocking: false
    onHoveredChanged: reactiveSlider.hoveredByPointer = hovered
  }

  FrameAnimation {
    running: reactiveSlider.loopNeeded
    onTriggered: reactiveSlider._advance(frameTime)
  }

  Canvas {
    id: trackCanvas

    x: reactiveSlider.leftPadding + reactiveSlider.handleTouchWidth / 2
    y: reactiveSlider.topPadding + Style.pixelAlignCenter(reactiveSlider.availableHeight, height)
    width: Math.max(0, reactiveSlider.availableWidth - reactiveSlider.handleTouchWidth)
    height: reactiveSlider.effectCanvasHeight
    // Keep even opaque pulses behind the segmented track and its tick marks.
    z: reactiveSlider.background.z - 1
    visible: reactiveSlider.activeEffect
    transform: Scale {
      origin.x: trackCanvas.width / 2
      xScale: reactiveSlider.mirrored ? -1 : 1
    }
    antialiasing: true
    Accessible.ignored: true

    // Decaying peak-hold state for the spectrum style (classic VU caps).
    property var spectrumPeaks: []

    function rgba(c, alpha) {
      const a = alpha < 0 ? 0 : (alpha > 1 ? 1 : alpha);
      return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")";
    }

    function roundedPath(ctx, x, y, w, h, r) {
      const radius = Math.max(0, Math.min(r, w / 2, h / 2));
      ctx.moveTo(x + radius, y);
      ctx.lineTo(x + w - radius, y);
      ctx.quadraticCurveTo(x + w, y, x + w, y + radius);
      ctx.lineTo(x + w, y + h - radius);
      ctx.quadraticCurveTo(x + w, y + h, x + w - radius, y + h);
      ctx.lineTo(x + radius, y + h);
      ctx.quadraticCurveTo(x, y + h, x, y + h - radius);
      ctx.lineTo(x, y + radius);
      ctx.quadraticCurveTo(x, y, x + radius, y);
    }

    function fillRounded(ctx, x, y, w, h, r, style) {
      if (w <= 0 || h <= 0)
        return;
      ctx.beginPath();
      roundedPath(ctx, x, y, w, h, r);
      ctx.fillStyle = style;
      ctx.fill();
    }

    function sampleAt(values, len, p) {
      if (!values || len <= 0)
        return 0;
      const index = Math.max(0, Math.min(len - 1, Math.round(p * (len - 1))));
      const value = Number(values[index] || 0);
      return value < 0 ? 0 : (value > 1 ? 1 : value);
    }

    onPaint: {
      const ctx = getContext("2d");
      const w = width;
      const h = height;
      ctx.clearRect(0, 0, w, h);
      const slider = reactiveSlider;
      if (!slider.activeEffect || w <= 0 || h <= 0)
        return;

      const unit = slider.unitValue;
      const centerY = h / 2;
      const baseH = slider.baseTrackHeight;
      const effectH = slider.visualTrackHeight;
      const activeW = w * slider.fillRatio;
      const level = slider._clamp(slider.visualLevel, 0, 1);
      const activation = slider._clamp(slider.visualActivation, 0, 1);
      const gain = slider._clamp(slider.interactionGain, 0, 1);
      const intensity = slider._clamp(slider.intensityScale, 0, 4);
      const density = slider._clamp(slider.densityScale, 0.25, 4);
      const glow = slider._clamp(slider.glowScale, 0, 4);
      const dim = slider.enabled ? 1 : 0.5;
      const alphaMul = dim * slider._clamp(slider.opacityScale, 0, 2);
      const primary = slider.effectPrimary;
      const secondary = slider.effectSecondary;
      const tertiary = slider.effectTertiary;
      const m = slider.hasMotionModel ? slider.motion : null;
      const useMotion = !!m && m.running === true;
      const data = useMotion && m.bands && m.bands.length ? m.bands : slider.effectValues;
      const dataLen = data && data.length ? data.length : 0;
      const mEnergy = useMotion ? slider._clamp(Number(m.energy) || 0, 0, 1) : level;
      const bass = useMotion ? slider._clamp(Number(m.bass) || 0, 0, 1) : level;
      const mid = useMotion ? slider._clamp(Number(m.mid) || 0, 0, 1) : level;
      const treble = useMotion ? slider._clamp(Number(m.treble) || 0, 0, 1) : level;
      const peak = useMotion ? slider._clamp(Number(m.peak) || 0, 0, 1) : level;
      const onset = useMotion ? slider._clamp(Number(m.onset) || 0, 0, 1) : 0;
      const pulse = useMotion ? slider._clamp(Number(m.pulse) || 0, 0, 1) : 0;
      const phase = slider.motionPhase;
      const twoPi = Math.PI * 2;
      const fade = activation * gain;
      const energy = slider._clamp((level * 0.65 + mEnergy * 0.35) * intensity, 0, 1.6);

      function sample(p) {
        if (dataLen > 0)
          return sampleAt(data, dataLen, p);
        return slider._clamp(level * (0.35 + 0.65 * Math.abs(Math.sin(p * Math.PI * 3 + phase))), 0, 1);
      }

      const effectActiveNow = slider.effect !== "none" && slider.enabled && activation > 0.004;

      if (activeW > 0.5) {
        // Reactive overlay only: NSlider owns the track, fill, ticks and handle.
        if (effectActiveNow) {
          ctx.save();
          ctx.beginPath();
          if (slider.effect === "halo" || slider.effect === "embers")
            ctx.rect(0, 0, w, h);
          else if (slider.overflowEffects && slider.effect === "ripple")
            ctx.rect(0, 0, w, h);
          else if (slider.overflowEffects)
            ctx.rect(0, 0, activeW, h);
          else
            roundedPath(ctx, 0, centerY - effectH / 2, activeW, effectH, effectH / 2);
          ctx.clip();

          const effect = slider.effect;

          if (effect === "spectrum") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.2 + level * 0.14) * fade * alphaMul));
            const count = Math.max(8, Math.min(64, Math.round(24 * density)));
            if (trackCanvas.spectrumPeaks.length !== count)
              trackCanvas.spectrumPeaks = new Array(count).fill(0);
            const slot = activeW / count;
            const maxBandH = Math.max(baseH, effectH * 1.9);
            if (glow > 1.05) {
              ctx.shadowBlur = (5 + glow * 3) * unit;
              ctx.shadowColor = rgba(secondary, 0.24 * alphaMul);
            }
            for (let i = 0; i < count; i++) {
              const p = count > 1 ? i / (count - 1) : 0;
              const s = sample(p);
              const bandH = slider._clamp(baseH + s * maxBandH * (0.28 + level * 0.42) * intensity * gain, baseH, maxBandH);
              const bandW = Math.max(1.5 * unit, slot * 0.42 * Math.min(1.5, thicknessScale));
              const x = i * slot + (slot - bandW) / 2;
              const color = i % 3 === 0 ? secondary : primary;
              fillRounded(ctx, x, centerY - bandH / 2, bandW, bandH, bandW / 2, rgba(color, (0.4 + s * 0.46) * fade * alphaMul));
              const held = Math.max(s, trackCanvas.spectrumPeaks[i] - 0.045);
              trackCanvas.spectrumPeaks[i] = held;
              if (held > 0.05 && fade > 0.02) {
                const peakH = slider._clamp(baseH + held * maxBandH * (0.3 + level * 0.4) * intensity * gain, baseH, maxBandH);
                const capH = Math.max(1.2 * unit, 2 * unit * Math.min(2, thicknessScale));
                fillRounded(ctx, x, centerY - peakH / 2 - capH, bandW, capH, capH / 2, rgba(held > 0.7 ? tertiary : secondary, (0.5 + held * 0.35) * fade * alphaMul));
              }
            }
          } else if (effect === "filament") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(slider.trackBaseColor, 0.7 * fade * alphaMul));
            const step = Math.max(2 * unit, activeW / 64);
            function traceFilament(lineWidth, alpha, useShadow, amplitude) {
              ctx.lineCap = "round";
              ctx.lineJoin = "round";
              ctx.lineWidth = lineWidth;
              ctx.strokeStyle = rgba(primary, alpha);
              if (useShadow) {
                ctx.shadowBlur = (6 + glow * 5 + level * 4) * unit;
                ctx.shadowColor = rgba(secondary, 0.42 * alphaMul);
              } else {
                ctx.shadowBlur = 0;
                ctx.shadowColor = "transparent";
              }
              ctx.beginPath();
              for (let x = 0; x <= activeW + step; x += step) {
                const p = x / Math.max(1, activeW);
                const s = sample(p);
                const carrier = Math.sin(p * Math.PI * 7 + phase * 1.8);
                const detail = Math.sin(p * Math.PI * 17 - phase * 1.15) * 0.34;
                const y = centerY + (carrier + detail) * (amplitude + s * effectH * 0.3 * intensity * gain * (0.4 + 0.6 * activation));
                if (x === 0)
                  ctx.moveTo(x, y);
                else
                  ctx.lineTo(x, y);
              }
              ctx.stroke();
            }
            traceFilament(Math.max(4 * unit, 6.5 * unit * Math.min(2, thicknessScale)), (0.14 + level * 0.08) * fade * alphaMul, glow > 0.3, 1.6 * unit);
            traceFilament(Math.max(1.4 * unit, 2 * unit * Math.min(2, thicknessScale)), (0.68 + level * 0.2) * fade * alphaMul, false, 1.6 * unit);
            ctx.shadowBlur = 0;
            ctx.shadowColor = "transparent";
          } else if (effect === "ripple") {
            const grad = ctx.createLinearGradient(0, 0, Math.max(1, activeW), 0);
            grad.addColorStop(0, rgba(primary, 0.82 * fade * alphaMul));
            grad.addColorStop(0.64, rgba(secondary, 0.76 * fade * alphaMul));
            grad.addColorStop(1, rgba(primary, 0.9 * fade * alphaMul));
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, grad);
            const originX = Math.max(1, Math.min(w - 1, activeW));
            const rings = Math.max(2, Math.min(7, Math.round(4 * density)));
            const ringPhase = phase / twoPi;
            for (let i = 0; i < rings; i++) {
              const progress = ((ringPhase * 0.85 + i / rings) % 1 + 1) % 1;
              const radius = (3 + progress * (14 + level * 7)) * unit * Math.min(1.6, thicknessScale);
              ctx.lineWidth = Math.max(1, (2.2 - progress * 1.2) * unit);
              ctx.strokeStyle = rgba(i % 2 === 0 ? primary : secondary, (1 - progress) * (0.22 + level * 0.42 + pulse * 0.14) * fade * alphaMul);
              ctx.beginPath();
              ctx.arc(originX, centerY, radius, 0, twoPi);
              ctx.stroke();
            }
          } else if (effect === "bars") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.2 + level * 0.14) * fade * alphaMul));
            const bars = Math.max(10, Math.min(64, Math.round(30 * density)));
            const slot = activeW / bars;
            for (let i = 0; i < bars; i++) {
              const p = bars > 1 ? i / (bars - 1) : 0;
              const s = sample(p);
              const barH = slider._clamp(baseH * 0.55 + s * effectH * (0.85 + 0.5 * intensity) * gain, baseH * 0.5, effectH * 1.6);
              const barW = Math.max(1.6 * unit, slot * 0.46 * Math.min(1.5, thicknessScale));
              const x = i * slot + (slot - barW) / 2;
              fillRounded(ctx, x, centerY - barH / 2, barW, barH, barW / 2, rgba(i % 2 === 0 ? primary : secondary, (0.26 + s * 0.5) * fade * alphaMul));
            }
          } else if (effect === "blocks") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.18 + level * 0.1) * fade * alphaMul));
            const blocks = Math.max(12, Math.min(72, Math.round(40 * density)));
            const slot = activeW / blocks;
            const blockW = Math.max(2 * unit, slot * 0.75);
            for (let i = 0; i < blocks; i++) {
              const p = blocks > 1 ? i / (blocks - 1) : 0;
              const s = sample(p);
              const opacity = slider._clamp(0.25 + (s * 0.65 + level * 0.14) * (0.4 + 0.6 * gain), 0.2, 1) * activation * alphaMul;
              const x = i * slot + slot * 0.125;
              const blockH = baseH * (0.85 + 0.3 * (i % 2 === 0 ? s : 1 - s) * gain);
              fillRounded(ctx, x, centerY - blockH / 2, blockW, blockH, blockH / 2, rgba(i % 4 === 0 ? secondary : primary, opacity));
            }
          } else if (effect === "dots") {
            const count = Math.max(8, Math.min(48, Math.round(24 * density)));
            const slot = activeW / count;
            for (let i = 0; i < count; i++) {
              const p = count > 1 ? i / (count - 1) : 0;
              const s = sample(p);
              const radius = Math.max(1 * unit, (baseH * 0.3 + s * effectH * 0.35 * intensity) * (0.55 + 0.45 * gain) + onset * 2 * unit * gain);
              const x = i * slot + slot * 0.5;
              ctx.fillStyle = rgba(i % 2 === 0 ? primary : secondary, (0.45 + s * 0.5) * fade * alphaMul);
              ctx.beginPath();
              ctx.arc(x, centerY, radius, 0, twoPi);
              ctx.fill();
            }
          } else if (effect === "zigzag") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.18 + level * 0.1) * fade * alphaMul));
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.lineWidth = Math.max(baseH * 0.72, effectH * 0.58 * Math.min(1.8, thicknessScale));
            const zigGrad = ctx.createLinearGradient(0, 0, Math.max(1, activeW), 0);
            zigGrad.addColorStop(0, rgba(primary, 0.9 * alphaMul * fade));
            zigGrad.addColorStop(0.55, rgba(secondary, 0.85 * alphaMul * fade));
            zigGrad.addColorStop(1, rgba(tertiary, 0.9 * alphaMul * fade));
            ctx.strokeStyle = zigGrad;
            ctx.beginPath();
            const steps = Math.max(12, Math.round(24 * Math.min(1.6, density)));
            const zigAmp = Math.max(1.5 * unit, effectH * (0.22 + mid * 0.4 + level * 0.22) * intensity * gain);
            for (let i = 0; i <= steps; i++) {
              const x = (i / steps) * activeW;
              const y = centerY + Math.sin(phase * 2 + i * 0.55) * zigAmp;
              if (i === 0)
                ctx.moveTo(x, y);
              else
                ctx.lineTo(x, y);
            }
            ctx.stroke();
          } else if (effect === "pulse") {
            const pv = slider._clamp(pulse * 0.75 + peak * 0.25, 0, 1);
            const hPulse = slider._clamp(baseH + effectH * (0.15 + level * 0.55 + pv * 0.3) * intensity * gain, baseH, effectH * 1.25);
            const pGrad = ctx.createLinearGradient(0, 0, Math.max(1, activeW), 0);
            pGrad.addColorStop(0, rgba(primary, 0.86 * fade * alphaMul));
            pGrad.addColorStop(0.6, rgba(secondary, 0.8 * fade * alphaMul));
            pGrad.addColorStop(1, rgba(primary, 0.92 * fade * alphaMul));
            fillRounded(ctx, 0, centerY - hPulse / 2, activeW, hPulse, hPulse / 2, pGrad);
            fillRounded(ctx, 0, centerY - hPulse / 2, activeW, hPulse * 0.44, hPulse * 0.22, rgba(HydraColor.mOnPrimary, (0.12 + pv * 0.16) * fade * alphaMul));
            if (glow > 1.05) {
              ctx.shadowBlur = (8 + glow * 5 + pv * 6) * unit;
              ctx.shadowColor = rgba(primary, 0.32 * fade * alphaMul);
              fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, 0.3 * fade * alphaMul));
            }
          } else if (effect === "glow") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, 0.18 * fade * alphaMul));
            ctx.shadowBlur = (10 + level * 6 + bass * 8) * Math.max(0.25, glow) * unit * gain;
            ctx.shadowColor = rgba(primary, 0.62 * fade * alphaMul);
            const gGrad = ctx.createLinearGradient(0, 0, Math.max(1, activeW), 0);
            gGrad.addColorStop(0, rgba(primary, 0.88 * fade * alphaMul));
            gGrad.addColorStop(0.55, rgba(secondary, 0.84 * fade * alphaMul));
            gGrad.addColorStop(1, rgba(tertiary, 0.9 * fade * alphaMul));
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, gGrad);
            ctx.shadowBlur = 0;
            ctx.shadowColor = "transparent";
            fillRounded(ctx, 0, centerY - baseH * 0.19, activeW, baseH * 0.32, baseH * 0.16, rgba(HydraColor.mOnPrimary, 0.24 * fade * alphaMul));
          } else if (effect === "wavy_fill") {
            const steps = Math.max(16, Math.round(40 * Math.min(1.6, density)));
            const waveAmp = effectH * (0.2 + mid * 0.44 + level * 0.26) * intensity * gain;
            ctx.beginPath();
            ctx.moveTo(0, centerY + baseH / 2);
            for (let i = 0; i <= steps; i++) {
              const p = i / steps;
              const x = p * activeW;
              const s = sample(p);
              const y = centerY - baseH / 2 - Math.sin(p * Math.PI * 6 + phase * 2.2) * waveAmp * (0.35 + s * 0.75) - baseH * 0.16;
              ctx.lineTo(x, y);
            }
            ctx.lineTo(activeW, centerY + baseH / 2);
            ctx.closePath();
            const wfGrad = ctx.createLinearGradient(0, centerY - effectH * 0.7, 0, centerY + baseH / 2);
            wfGrad.addColorStop(0, rgba(primary, 0.7 * fade * alphaMul));
            wfGrad.addColorStop(0.55, rgba(secondary, 0.5 * fade * alphaMul));
            wfGrad.addColorStop(1, rgba(primary, 0.24 * fade * alphaMul));
            ctx.fillStyle = wfGrad;
            ctx.fill();
          } else if (effect === "comet") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(slider.trackBaseColor, 0.62 * fade * alphaMul));
            const travel = Math.max(8 * unit, activeW);
            const progress = ((phase / twoPi) % 1 + 1) % 1;
            const cometX = progress * travel;
            const cometR = Math.max(3 * unit, effectH * 0.32 * Math.min(1.8, thicknessScale)) * (0.7 + 0.45 * intensity * gain);
            const tailLen = Math.max(18 * unit, travel * 0.3);
            const tailStart = Math.max(0, cometX - tailLen);
            const tailGrad = ctx.createLinearGradient(tailStart, 0, Math.max(tailStart + 1, cometX), 0);
            tailGrad.addColorStop(0, rgba(secondary, 0));
            tailGrad.addColorStop(1, rgba(secondary, (0.5 + level * 0.32) * fade * alphaMul));
            fillRounded(ctx, tailStart, centerY - baseH / 2, Math.max(0, cometX - tailStart), baseH, baseH / 2, tailGrad);
            ctx.shadowBlur = (9 + level * 8) * Math.max(0.25, glow) * unit * gain;
            ctx.shadowColor = rgba(primary, 0.66 * fade * alphaMul);
            ctx.fillStyle = rgba(primary, 0.94 * fade * alphaMul);
            ctx.beginPath();
            ctx.arc(cometX, centerY, cometR, 0, twoPi);
            ctx.fill();
            ctx.shadowBlur = 0;
            ctx.shadowColor = "transparent";
          } else if (effect === "aurora") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(slider.trackBaseColor, 0.52 * fade * alphaMul));
            const bands = density >= 1.5 ? 4 : 3;
            const layerMetrics = [bass, mid, treble, bass * 0.7 + mid * 0.3];
            const layerColors = [tertiary, secondary, primary, secondary];
            const bandStep = Math.max(2 * unit, activeW / (32 * Math.min(1.6, density)));
            for (let b = 0; b < bands; b++) {
              const metric = layerMetrics[b];
              ctx.beginPath();
              ctx.moveTo(0, centerY + baseH / 2);
              for (let x = 0; x <= activeW + bandStep; x += bandStep) {
                const p = x / Math.max(1, activeW);
                const s = sample(p);
                const wobble = 0.5 + 0.5 * Math.sin(p * Math.PI * (2.2 + b * 0.7) + phase * (0.7 + b * 0.22) + b * 1.9);
                const y = centerY + baseH / 2 - effectH * (0.14 + metric * 0.45 + s * 0.28 + level * 0.18) * intensity * gain * wobble;
                ctx.lineTo(x, y);
              }
              ctx.lineTo(activeW, centerY + baseH / 2);
              ctx.closePath();
              const bandGrad = ctx.createLinearGradient(0, centerY - effectH * 0.8, 0, centerY + baseH / 2);
              bandGrad.addColorStop(0, rgba(layerColors[b % layerColors.length], 0));
              bandGrad.addColorStop(0.55, rgba(layerColors[b % layerColors.length], (0.18 + metric * 0.16) * fade * alphaMul));
              bandGrad.addColorStop(1, rgba(layerColors[b % layerColors.length], (0.08 + metric * 0.1) * fade * alphaMul));
              ctx.fillStyle = bandGrad;
              ctx.fill();
            }
          } else if (effect === "silk") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.18 + level * 0.1) * fade * alphaMul));
            const strands = Math.max(2, Math.min(9, Math.round(4 * density)));
            const silkStep = Math.max(2 * unit, activeW / (36 * Math.min(1.6, density)));
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            for (let s = 0; s < strands; s++) {
              const strandColor = s % 3 === 0 ? tertiary : (s % 2 === 0 ? secondary : primary);
              const strandGrad = ctx.createLinearGradient(0, 0, Math.max(1, activeW), 0);
              strandGrad.addColorStop(0, rgba(primary, 0.1 * fade * alphaMul));
              strandGrad.addColorStop(0.45, rgba(secondary, (0.26 + level * 0.16) * fade * alphaMul));
              strandGrad.addColorStop(1, rgba(strandColor, (0.32 + level * 0.18) * fade * alphaMul));
              ctx.strokeStyle = strandGrad;
              ctx.lineWidth = Math.max(0.8 * unit, (1.0 + (s % 3) * 0.55) * Math.min(1.8, thicknessScale) * unit * (0.7 + level * 0.5));
              if (s === strands - 1 && glow > 0.35) {
                ctx.shadowBlur = (4 + glow * 4) * unit;
                ctx.shadowColor = rgba(tertiary, 0.34 * fade * alphaMul);
              } else {
                ctx.shadowBlur = 0;
                ctx.shadowColor = "transparent";
              }
              ctx.beginPath();
              for (let x = 0; x <= activeW + silkStep; x += silkStep) {
                const p = x / Math.max(1, activeW);
                const sAmp = sample(p);
                const strandAmp = effectH * (0.16 + energy * 0.38) * intensity * gain * (0.45 + 0.55 * sAmp) * (0.55 + 0.45 * Math.sin(phase * 0.7 + s * 1.31));
                const y = centerY + Math.sin(p * Math.PI * (2.4 + s * 0.45) + phase * (0.85 + s * 0.13) + s * 1.7) * strandAmp
                  + Math.sin(p * Math.PI * (5.1 + s * 0.3) - phase * 0.6) * strandAmp * 0.28;
                if (x === 0)
                  ctx.moveTo(x, y);
                else
                  ctx.lineTo(x, y);
              }
              ctx.stroke();
            }
            ctx.shadowBlur = 0;
            ctx.shadowColor = "transparent";
          } else if (effect === "halo") {
            const hx = slider._clamp(activeW, 2 * unit, Math.max(2 * unit, w - 2 * unit));
            const bassPulse = slider._clamp(bass * 0.7 + pulse * 0.45 + onset * 0.3, 0, 1);
            const radius = Math.max(baseH * 1.6, effectH * (1.1 + bassPulse * 1.15 * intensity * gain));
            const haloGrad = ctx.createRadialGradient(hx, centerY, 0, hx, centerY, radius);
            haloGrad.addColorStop(0, rgba(primary, (0.4 + 0.25 * bassPulse) * fade * alphaMul));
            haloGrad.addColorStop(0.38, rgba(secondary, (0.26 + 0.2 * bassPulse) * fade * alphaMul));
            haloGrad.addColorStop(0.76, rgba(tertiary, 0.1 * fade * alphaMul));
            haloGrad.addColorStop(1, rgba(tertiary, 0));
            ctx.fillStyle = haloGrad;
            ctx.beginPath();
            ctx.arc(hx, centerY, radius, 0, twoPi);
            ctx.fill();

            const coreGrad = ctx.createLinearGradient(0, 0, Math.max(1, hx), 0);
            coreGrad.addColorStop(0, rgba(primary, 0.5 * fade * alphaMul));
            coreGrad.addColorStop(1, rgba(tertiary, 0.82 * fade * alphaMul));
            fillRounded(ctx, 0, centerY - baseH / 2, hx, baseH, baseH / 2, coreGrad);
            ctx.fillStyle = rgba(HydraColor.mOnPrimary, (0.45 + 0.35 * bassPulse) * fade * alphaMul);
            ctx.beginPath();
            ctx.arc(hx, centerY, Math.max(1.5 * unit, baseH * 0.26), 0, twoPi);
            ctx.fill();

            ctx.strokeStyle = rgba(primary, (0.32 + 0.4 * bassPulse) * fade * alphaMul);
            ctx.lineWidth = Math.max(1.2 * unit, 2 * unit * Math.min(1.8, thicknessScale));
            ctx.shadowBlur = (7 + glow * 5) * unit;
            ctx.shadowColor = rgba(primary, 0.42 * fade * alphaMul);
            ctx.beginPath();
            ctx.arc(hx, centerY, radius * 0.72, 0, twoPi);
            ctx.stroke();
            ctx.shadowBlur = 0;
            ctx.shadowColor = "transparent";
          } else if (effect === "field") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.16 + level * 0.1) * fade * alphaMul));
            const layers = Math.max(3, Math.min(10, Math.round(6 * density)));
            const fieldStep = Math.max(3 * unit, activeW / (24 * Math.min(1.6, density)));
            const layerMetrics = [bass, mid, treble];
            const layerColors = [primary, secondary, tertiary];
            ctx.lineCap = "round";
            for (let l = 0; l < layers; l++) {
              const metric = layerMetrics[l % 3];
              const lane = layers > 1 ? l / (layers - 1) - 0.5 : 0;
              const color = layerColors[l % 3];
              const ampLine = effectH * (0.12 + metric * 0.45 + level * 0.22) * intensity * gain;
              const frequency = 2.5 + (l % 3);
              ctx.strokeStyle = rgba(color, (0.18 + metric * 0.32) * fade * alphaMul);
              ctx.lineWidth = Math.max(0.8 * unit, (0.9 + (l % 2) * 0.5) * Math.min(1.8, thicknessScale) * unit);
              ctx.beginPath();
              for (let x = 0; x <= activeW + fieldStep * 0.5; x += fieldStep) {
                const p = x / Math.max(1, activeW);
                const sAmp = sample(p);
                const y = centerY + lane * baseH * 1.4 + Math.sin(p * Math.PI * frequency + phase * (0.8 + (l % 3) * 0.25) + l * 1.4) * ampLine * (0.45 + sAmp * 0.8);
                if (x === 0)
                  ctx.moveTo(x, y);
                else
                  ctx.lineTo(x, y);
              }
              ctx.stroke();

              const nodeP = ((phase / twoPi) * 0.28 + l * 0.137) % 1;
              const nodeX = (nodeP + 1) % 1 * activeW;
              const nodeY = centerY + lane * baseH * 1.4 + Math.sin(nodeP * Math.PI * frequency + phase * (0.8 + (l % 3) * 0.25) + l * 1.4) * ampLine * (0.45 + sample(nodeP) * 0.8);
              ctx.fillStyle = rgba(color, (0.4 + onset * 0.35) * fade * alphaMul);
              ctx.beginPath();
              ctx.arc(nodeX, nodeY, Math.max(1.2 * unit, 1.8 * unit * Math.min(1.8, thicknessScale)), 0, twoPi);
              ctx.fill();
            }
          } else if (effect === "embers") {
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.16 + level * 0.1) * fade * alphaMul));
            const count = Math.max(4, Math.min(48, Math.round(18 * density)));
            ctx.shadowBlur = (3 + glow * 3) * unit * gain;
            ctx.shadowColor = rgba(secondary, 0.3 * fade * alphaMul);
            const cycle = phase / twoPi;
            for (let i = 0; i < count; i++) {
              const seed = (i + 1) * 12.9898;
              const rnd1 = Math.abs(Math.sin(seed) * 43758.5453) % 1;
              const rnd2 = Math.abs(Math.sin(seed * 1.73) * 24634.6345) % 1;
              const rnd3 = Math.abs(Math.sin(seed * 2.91) * 15731.743) % 1;
              const speed = 0.35 + rnd1 * 0.65;
              const life = ((cycle * 0.55 * speed + rnd2) % 1 + 1) % 1;
              const ex = rnd3 * activeW + Math.sin(phase * 0.7 + i * 1.9) * 2 * unit * life;
              const ey = centerY + baseH / 2 - life * effectH * 1.75 * (0.6 + 0.4 * gain);
              const alpha = Math.sin(life * Math.PI) * (0.3 + 0.42 * bass + 0.28 * onset) * fade * alphaMul;
              if (alpha <= 0.01)
                continue;
              const size = Math.max(1 * unit, (1.1 + rnd2 * 1.8 * (0.5 + level)) * Math.min(1.8, thicknessScale) * unit * (0.7 + 0.3 * gain));
              ctx.fillStyle = rgba(i % 5 === 0 ? tertiary : (i % 2 === 0 ? secondary : primary), alpha);
              ctx.beginPath();
              ctx.arc(ex, ey, size, 0, twoPi);
              ctx.fill();
            }
            ctx.shadowBlur = 0;
            ctx.shadowColor = "transparent";
          } else {
            // Default "wave" style.
            fillRounded(ctx, 0, centerY - baseH / 2, activeW, baseH, baseH / 2, rgba(primary, (0.18 + level * 0.1) * fade * alphaMul));
            const step = Math.max(2 * unit, activeW / (64 * Math.min(1.6, density)));
            const waveAmp = effectH * (0.16 + mid * 0.46 + level * 0.28) * intensity * gain;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            const waveGrad = ctx.createLinearGradient(0, 0, Math.max(1, activeW), 0);
            waveGrad.addColorStop(0, rgba(primary, 0.86 * fade * alphaMul));
            waveGrad.addColorStop(0.55, rgba(secondary, 0.8 * fade * alphaMul));
            waveGrad.addColorStop(1, rgba(tertiary, 0.86 * fade * alphaMul));
            const baseLineY = centerY + baseH * 0.12;
            ctx.beginPath();
            for (let x = 0; x <= activeW + step; x += step) {
              const p = x / Math.max(1, activeW);
              const sAmp = sample(p);
              const y = baseLineY + Math.sin(p * Math.PI * 4 + phase * 1.8) * waveAmp * (0.35 + sAmp * 0.85);
              if (x === 0)
                ctx.moveTo(x, y);
              else
                ctx.lineTo(x, y);
            }
            ctx.strokeStyle = waveGrad;
            ctx.lineWidth = Math.max(1.2 * unit, 1.8 * unit * Math.min(1.8, thicknessScale));
            ctx.stroke();

            ctx.lineTo(activeW, centerY + baseH / 2);
            ctx.lineTo(0, centerY + baseH / 2);
            ctx.closePath();
            const fillGrad = ctx.createLinearGradient(0, centerY - effectH * 0.7, 0, centerY + baseH / 2);
            fillGrad.addColorStop(0, rgba(primary, 0.3 * fade * alphaMul));
            fillGrad.addColorStop(1, rgba(primary, 0));
            ctx.fillStyle = fillGrad;
            ctx.fill();
          }

          ctx.restore();
        }
      }
    }
  }
}
