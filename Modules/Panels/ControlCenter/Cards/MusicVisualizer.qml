import QtQuick
import QtQuick.Window
import qs.Commons
import qs.Services.Media

// Canvas-drawn audio spectrum effects shared by MediaCard (compact bar
// player), MediaDetailsCard (expanded view) and the Luminous Effects Studio.
// Effects are driven by the shared `panelRoot.motion` model (LuminousMotion)
// and the flat `panelRoot.motionOptions` settings. `values` keeps the
// original input contract for callers that do not supply a motion model.
Item {
  id: visualizer

  required property var panelRoot

  property string effect: "bars"
  property bool active: false
  property var values: SpectrumService.values
  property var motion: panelRoot ? panelRoot.motion : null
  property var options: panelRoot ? panelRoot.motionOptions : null
  property color coverColor: HydraColor.mPrimary
  property real clipRadius: 0

  readonly property bool hasMotionModel: motion !== null && motion !== undefined && typeof motion === "object"
  readonly property bool motionAllowed: {
    if (panelRoot && panelRoot.motionAllowed !== undefined)
      return panelRoot.motionAllowed === true;
    return Luminous.motion;
  }
  readonly property bool windowVisible: !Window.window || Window.window.visible
  readonly property bool effectivelyVisible: {
    if (!visualizer.windowVisible)
      return false;
    let node = visualizer;
    while (node) {
      if (node.visible === false)
        return false;
      node = node.parent;
    }
    return true;
  }
  readonly property var _flickable: {
    let node = visualizer.parent;
    while (node) {
      if (node instanceof Flickable)
        return node;
      node = node.parent;
    }
    return null;
  }
  readonly property bool inView: {
    const flick = visualizer._flickable;
    if (!flick || !flick.contentItem)
      return true;
    const pos = visualizer.mapToItem(flick.contentItem, 0, 0);
    return !(pos.x + visualizer.width <= flick.contentX
             || pos.x >= flick.contentX + flick.width
             || pos.y + visualizer.height <= flick.contentY
             || pos.y >= flick.contentY + flick.height);
  }
  readonly property bool canPaint: visualizer.effectivelyVisible && visualizer.inView && visualizer.width > 0 && visualizer.height > 0 && visualizer.effect !== "none" && visualizer.opacityScale > 0.001

  readonly property var activeMotion: hasMotionModel ? motion : fallbackMotion
  readonly property real motionPhase: {
    const model = visualizer.activeMotion;
    if (!model)
      return 0;
    const value = Number(model.phase);
    return isFinite(value) ? value : 0;
  }
  readonly property bool motionRunning: visualizer.motionAllowed && visualizer.activeMotion !== null && visualizer.activeMotion !== undefined && visualizer.activeMotion.running === true
  readonly property bool driftEnabled: _optBool("ambient", true) && _optString("silence", "rest", ["rest", "drift"]) === "drift"
  readonly property bool hasLiveMotion: {
    const model = visualizer.activeMotion;
    if (!model)
      return false;
    return (Number(model.energy) || 0) > 0.0008
        || (Number(model.activity) || 0) > 0.0008
        || (Number(model.pulse) || 0) > 0.0008
        || (Number(model.onset) || 0) > 0.0008;
  }
  readonly property bool shouldAnimate: visualizer.motionRunning && (visualizer.active || visualizer.driftEnabled || visualizer.hasLiveMotion)

  readonly property string colorModeOption: _optString("colorMode", "theme", ["theme", "cover", "custom"])
  readonly property color customInk: {
    if (visualizer.colorModeOption !== "custom")
      return "transparent";
    const raw = visualizer.options && typeof visualizer.options === "object" ? visualizer.options.customColor : "";
    return visualizer._parseColor(raw);
  }
  readonly property color inkPrimary: {
    if (visualizer.colorModeOption === "custom" && visualizer.customInk.a > 0)
      return visualizer._ensureContrast(visualizer.customInk);
    if (visualizer.colorModeOption === "cover" && visualizer.coverColor && visualizer.coverColor.a > 0)
      return visualizer._ensureContrast(visualizer.coverColor);
    return HydraColor.mPrimary;
  }
  readonly property color inkSecondary: {
    if (visualizer.colorModeOption === "theme")
      return HydraColor.mSecondary;
    return visualizer._ensureContrast(HydraColor.blend(visualizer.inkPrimary, HydraColor.mSecondary, 0.46));
  }
  readonly property color inkTertiary: {
    if (visualizer.colorModeOption === "theme")
      return HydraColor.mTertiary;
    return visualizer._ensureContrast(HydraColor.blend(visualizer.inkPrimary, HydraColor.mTertiary, 0.58));
  }
  readonly property color inkMix: {
    if (visualizer.colorModeOption === "theme")
      return HydraColor.blend(HydraColor.mPrimary, HydraColor.mTertiary, 0.5);
    return visualizer._ensureContrast(HydraColor.blend(visualizer.inkPrimary, visualizer.inkTertiary, 0.5));
  }
  readonly property string inkPrimaryCss: _rgbCss(inkPrimary)
  readonly property string inkSecondaryCss: _rgbCss(inkSecondary)
  readonly property string inkTertiaryCss: _rgbCss(inkTertiary)
  readonly property string inkMixCss: _rgbCss(inkMix)
  readonly property var inkCssList: [visualizer.inkPrimaryCss, visualizer.inkSecondaryCss, visualizer.inkTertiaryCss, visualizer.inkMixCss]

  readonly property real opacityScale: _clamp(_optNumber("opacity", 1, 0, 2), 0, 2)
  readonly property bool pointerEnabled: _optBool("pointer", true)

  // Pointer and particle state used by the interactive effects.
  property real _pointerX: 0
  property real _pointerY: 0
  property real _pointerMix: 0
  property bool _pointerActive: false
  property real _pointerSpawnX: -9999
  property real _pointerSpawnY: -9999
  property real _pointerSpawnPhase: -10

  // Unwrapped animation phase: LuminousMotion.phase wraps to 0..2*pi, which
  // is continuous for sin/cos but not for fractional phase multipliers.
  property real _phaseContinuous: 0
  property real _phaseRawLast: 0
  property bool _phasePrimed: false

  // Cached geometry buffers (allocated once, rewritten in place).
  property var _silkTop: null
  property var _silkBottom: null
  property var _pulseX: null
  property var _pulseY: null
  property var _pulseAmp: null
  property var _constellation: null

  // Embers particle pool.
  property bool _embersReady: false
  readonly property int _emberCapacity: 96
  property var _emberX: null
  property var _emberY: null
  property var _emberVX: null
  property var _emberVY: null
  property var _emberAge: null
  property var _emberLife: null
  property var _emberSize: null
  property var _emberColor: null
  property var _emberActive: null
  property int _emberCursor: 0
  property real _emberSpawnAccum: 0
  property real _emberPrevOnset: 0
  property real _emberPrevPulse: 0

  visible: effect !== "none"
  Accessible.ignored: true

  LuminousMotion {
    id: fallbackMotion
    values: visualizer.values
    options: visualizer.options
    enabledForAudio: visualizer.active
    active: !visualizer.hasMotionModel && visualizer.motionAllowed
    phaseRequested: visualizer.active
  }

  Component.onCompleted: {
    if (visualizer.effect === "embers")
      visualizer._ensureEmberPool();
    Qt.callLater(visualizer._requestPaint);
  }

  onEffectChanged: {
    if (visualizer.effect === "embers") {
      visualizer._ensureEmberPool();
      visualizer._clearEmbers();
    }
    visualizer._pointerActive = false;
    visualizer._requestPaint();
  }
  onActiveChanged: visualizer._requestPaint()
  onVisibleChanged: {
    if (!visualizer.visible)
      visualizer._pointerActive = false;
    else
      visualizer._requestPaint();
  }
  onWindowVisibleChanged: if (visualizer.windowVisible) visualizer._requestPaint()
  onCanPaintChanged: if (visualizer.canPaint) visualizer._requestPaint()
  onMotionAllowedChanged: {
    if (!visualizer.motionAllowed) {
      visualizer._pointerActive = false;
      visualizer._pointerMix = 0;
    }
    visualizer._requestPaint();
  }
  onMotionChanged: {
    visualizer._phasePrimed = false;
    visualizer._syncPhase();
    visualizer._requestPaint();
  }
  onMotionRunningChanged: visualizer._requestPaint()
  onShouldAnimateChanged: visualizer._requestPaint()
  onDriftEnabledChanged: visualizer._requestPaint()
  onWidthChanged: visualizer._requestPaint()
  onHeightChanged: visualizer._requestPaint()
  onClipRadiusChanged: visualizer._requestPaint()
  onCoverColorChanged: visualizer._requestPaint()
  onOptionsChanged: visualizer._requestPaint()
  onOpacityScaleChanged: visualizer._requestPaint()
  onPointerEnabledChanged: {
    if (!visualizer.pointerEnabled) {
      visualizer._pointerActive = false;
      visualizer._pointerMix = 0;
    }
    visualizer._requestPaint();
  }
  onInkPrimaryCssChanged: visualizer._requestPaint()
  onInkSecondaryCssChanged: visualizer._requestPaint()
  onInkTertiaryCssChanged: visualizer._requestPaint()
  onInkMixCssChanged: visualizer._requestPaint()
  onColorModeOptionChanged: visualizer._requestPaint()
  onCustomInkChanged: visualizer._requestPaint()
  onValuesChanged: if (!visualizer.motionRunning && !visualizer.hasMotionModel) visualizer._requestPaint()

  Connections {
    target: visualizer.activeMotion
    function onRunningChanged() {
      visualizer._requestPaint();
    }
  }

  HoverHandler {
    id: pointerHover
    enabled: visualizer.motionAllowed && visualizer.shouldAnimate && visualizer.pointerEnabled && visualizer.effectivelyVisible && visualizer.inView
    blocking: false

    onPointChanged: {
      if (!pointerHover.hovered || !pointerHover.point)
        return;
      visualizer._notePointer(pointerHover.point.position.x, pointerHover.point.position.y);
    }
    onHoveredChanged: {
      if (pointerHover.hovered && pointerHover.point)
        visualizer._notePointer(pointerHover.point.position.x, pointerHover.point.position.y);
      else
        visualizer._notePointerLeave();
    }
    onEnabledChanged: {
      if (!pointerHover.enabled)
        visualizer._notePointerLeave();
    }
  }

  FrameAnimation {
    id: frameAnimation
    running: visualizer.shouldAnimate && visualizer.canPaint
    onTriggered: visualizer._onFrame(frameTime)
  }

  Canvas {
    id: visualCanvas

    anchors.fill: parent
    antialiasing: true
    opacity: Math.min(1, Math.max(0, (visualizer.active ? 1 : 0.24) * visualizer.opacityScale))

    Behavior on opacity {
      enabled: visualizer.motionAllowed && Style.animationNormal > 0
      NumberAnimation {
        duration: Math.max(0, Style.animationNormal)
        easing.type: Easing.OutCubic
      }
    }

    onOpacityChanged: {
      if (opacity > 0.001)
        visualizer._requestPaint();
    }
    onWidthChanged: visualizer._requestPaint()
    onHeightChanged: visualizer._requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      const w = width;
      const h = height;
      ctx.clearRect(0, 0, w, h);
      if (w <= 0 || h <= 0)
        return;

      const fx = visualizer.effect;
      if (fx === "none" || fx === "")
        return;

      const model = visualizer.activeMotion;
      visualizer._syncPhase();
      const phase = visualizer._phaseContinuous;
      const twoPi = Math.PI * 2;
      const energy = visualizer._clamp(Number(model && model.energy) || 0, 0, 1);
      const bass = visualizer._clamp(Number(model && model.bass) || 0, 0, 1);
      const mid = visualizer._clamp(Number(model && model.mid) || 0, 0, 1);
      const treble = visualizer._clamp(Number(model && model.treble) || 0, 0, 1);
      const peak = visualizer._clamp(Number(model && model.peak) || 0, 0, 1);
      const onset = visualizer._clamp(Number(model && model.onset) || 0, 0, 1);
      const pulse = visualizer._clamp(Number(model && model.pulse) || 0, 0, 1);
      const activity = visualizer._clamp(Number(model && model.activity) || 0, 0, 1);
      const bands = model && model.bands ? model.bands : null;
      const bandLen = bands && bands.length ? bands.length : 0;

      const density = visualizer._optNumber("density", 1, 0.25, 2.5);
      const thickness = visualizer._optNumber("thickness", 1, 0.25, 2.5);
      const glow = visualizer._optNumber("glow", 1, 0, 2.5);
      const profilePulse = visualizer._optBool("profilePulse", false);
      const breath = profilePulse ? (0.9 + 0.1 * (0.5 + 0.5 * Math.sin(phase))) : 1;
      const pointerMix = visualizer._pointerMix;
      const pointerX = visualizer._pointerX;
      const pointerY = visualizer._pointerY;
      const unit = visualizer._unit();
      const primaryCss = visualizer.inkPrimaryCss;
      const secondaryCss = visualizer.inkSecondaryCss;
      const tertiaryCss = visualizer.inkTertiaryCss;

      ctx.save();
      try {
        if (visualizer.clipRadius > 0) {
          visualizer._roundRectPath(ctx, 0, 0, w, h, visualizer.clipRadius);
          ctx.clip();
        }
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        if (fx === "bars") {
          const gap = Math.max(1 * unit, (4.2 * unit) / Math.max(0.55, Math.min(2.2, thickness)));
          let count = Math.max(8, Math.min(64, Math.round(24 * density)));
          count = Math.min(count, Math.max(6, Math.floor((w + gap) / (2 * unit + gap))));
          const barWidth = Math.max(2 * unit, (w - gap * (count - 1)) / count);
          const totalWidth = barWidth * count + gap * (count - 1);
          const offsetX = (w - totalWidth) * 0.5;
          const radius = Math.min(barWidth * 0.5, 7 * unit);
          const drive = 0.35 + energy * 1.15 + pulse * 0.25;
          for (let i = 0; i < count; i++) {
            const p = count > 1 ? i / (count - 1) : 0;
            const amp = visualizer._sampleAt(bands, bandLen, p);
            const level = visualizer._clamp(0.05 + amp * drive * 0.9 + onset * 0.06 * (0.35 + amp * 0.65), 0.04, 0.96);
            const barH = Math.max(2 * unit, h * level * breath * 0.92);
            const x = offsetX + i * (barWidth + gap);
            const y = h - barH;
            ctx.fillStyle = primaryCss;
            ctx.globalAlpha = visualizer._clamp(0.25 + amp * 0.55 + pulse * 0.12, 0, 0.95);
            visualizer._roundRectPath(ctx, x, y, barWidth, barH, radius);
            ctx.fill();

            const capH = Math.max(2 * unit, Math.min(barH * 0.28, (4 + thickness * 2) * unit));
            ctx.fillStyle = i % 4 === 0 ? tertiaryCss : secondaryCss;
            ctx.globalAlpha = visualizer._clamp(0.22 + amp * 0.5 + onset * 0.15, 0, 0.95);
            visualizer._roundRectPath(ctx, x, y, barWidth, Math.min(barH, capH), radius);
            ctx.fill();

            if (amp > 0.28 && glow > 0.05) {
              ctx.fillStyle = secondaryCss;
              ctx.globalAlpha = visualizer._clamp((amp * 0.3 + pulse * 0.16) * Math.min(1.5, glow), 0, 0.65);
              ctx.beginPath();
              ctx.arc(x + barWidth * 0.5, y + Math.min(barH, capH) * 0.5, Math.max(1.2 * unit, barWidth * 0.62), 0, twoPi);
              ctx.fill();
            }
          }
          return;
        }

        if (fx === "wave") {
          const centerY = h * 0.5;
          const step = Math.max(2 * unit, w / Math.max(24, 64 * Math.min(1.6, density)));
          const amp = h * (0.05 + energy * 0.2 + bass * 0.06 + mid * 0.03) * breath;
          const freq1 = 2.2 + density * 0.45;
          const freq2 = 3.4 + density * 0.5;

          ctx.strokeStyle = secondaryCss;
          ctx.beginPath();
          for (let x = 0; x <= w + step * 0.5; x += step) {
            const px = Math.min(x, w);
            const p = w > 0 ? px / w : 0;
            const s = visualizer._sampleAt(bands, bandLen, p);
            const carrier = Math.sin(p * Math.PI * freq1 + phase * 0.52) * 0.62;
            const crest = Math.sin(p * Math.PI * freq1 * 2.05 - phase * 0.31 + 1.1) * 0.28;
            const y = centerY + h * 0.055 + amp * (carrier + crest) * (0.45 + s * 0.9);
            if (x === 0)
              ctx.moveTo(px, y);
            else
              ctx.lineTo(px, y);
            if (x >= w)
              break;
          }
          if (glow > 0.05) {
            ctx.globalAlpha = visualizer._clamp((0.09 + energy * 0.12) * Math.min(1.45, glow), 0, 0.42);
            ctx.lineWidth = Math.max(2 * unit, (6 * unit + thickness * 2.4 * unit) * Math.min(1.6, thickness));
            ctx.stroke();
          }
          ctx.globalAlpha = visualizer._clamp(0.22 + energy * 0.28 + mid * 0.15, 0, 0.82);
          ctx.lineWidth = Math.max(1.2 * unit, 2 * unit * Math.min(2, thickness));
          ctx.stroke();

          ctx.strokeStyle = primaryCss;
          ctx.beginPath();
          for (let x = 0; x <= w + step * 0.5; x += step) {
            const px = Math.min(x, w);
            const p = w > 0 ? px / w : 0;
            const s = visualizer._sampleAt(bands, bandLen, p);
            const carrier = Math.sin(p * Math.PI * freq2 + phase * 0.78) * 0.62;
            const crest = Math.sin(p * Math.PI * freq2 * 2.1 - phase * 0.47 + 0.4) * 0.3;
            const y = centerY - amp * (carrier + crest) * (0.5 + s * 0.95);
            if (x === 0)
              ctx.moveTo(px, y);
            else
              ctx.lineTo(px, y);
            if (x >= w)
              break;
          }
          if (glow > 0.05) {
            ctx.globalAlpha = visualizer._clamp((0.12 + energy * 0.14) * Math.min(1.5, glow), 0, 0.45);
            ctx.lineWidth = Math.max(2 * unit, (7 * unit + thickness * 2.8 * unit) * Math.min(1.6, thickness));
            ctx.stroke();
          }
          ctx.globalAlpha = visualizer._clamp(0.34 + energy * 0.3 + mid * 0.16 + pulse * 0.1, 0, 0.9);
          ctx.lineWidth = Math.max(1.4 * unit, 2.4 * unit * Math.min(2, thickness));
          ctx.stroke();

          ctx.lineTo(w, h);
          ctx.lineTo(0, h);
          ctx.closePath();
          ctx.fillStyle = primaryCss;
          ctx.globalAlpha = visualizer._clamp(0.055 + energy * 0.075 + mid * 0.04, 0, 0.22);
          ctx.fill();
          return;
        }

        if (fx === "shock") {
          const cx = w * 0.5;
          const cy = h * 0.5;
          const maxR = Math.sqrt(w * w + h * h) * 0.56;
          const ringCount = Math.max(3, Math.min(6, Math.round(4 * Math.min(1.5, density))));
          const cycle = (phase / twoPi) * 2;
          const ringBaseAlpha = (0.22 + energy * 0.3 + pulse * 0.18) * breath;
          for (let i = 0; i < ringCount; i++) {
            let progress = (cycle + i / ringCount) % 1;
            if (progress < 0)
              progress += 1;
            const fade = 1 - progress;
            const radius = Math.max(2 * unit, 8 * unit + progress * maxR * (0.86 + energy * 0.14));
            const colorCss = i % 3 === 0 ? tertiaryCss : (i % 2 === 0 ? secondaryCss : primaryCss);
            const lw = Math.max(1.2 * unit, (1.4 + bass * 2.2 + pulse * 1.4) * unit * thickness * (0.5 + fade * 0.6));
            ctx.strokeStyle = colorCss;
            if (glow > 0.05) {
              ctx.globalAlpha = visualizer._clamp(fade * ringBaseAlpha * 0.28 * Math.min(2, glow), 0, 0.5);
              ctx.lineWidth = lw * (2.2 + glow * 1.4);
              ctx.beginPath();
              ctx.arc(cx, cy, radius, 0, twoPi);
              ctx.stroke();
            }
            ctx.globalAlpha = visualizer._clamp(fade * ringBaseAlpha, 0, 0.88);
            ctx.lineWidth = lw;
            ctx.beginPath();
            ctx.arc(cx, cy, radius, 0, twoPi);
            ctx.stroke();
          }
          const core = Math.min(w, h) * (0.06 + pulse * 0.07 + onset * 0.05);
          ctx.fillStyle = primaryCss;
          ctx.globalAlpha = visualizer._clamp(0.08 + pulse * 0.24 + onset * 0.14 + energy * 0.05, 0, 0.45);
          ctx.beginPath();
          ctx.arc(cx, cy, Math.max(2 * unit, core), 0, twoPi);
          ctx.fill();
          return;
        }

        if (fx === "pulse") {
          const count = Math.max(12, Math.min(48, Math.round(38 * density)));
          if (!visualizer._pulseX)
            visualizer._ensurePulseBuffers();
          const xs = visualizer._pulseX;
          const ys = visualizer._pulseY;
          const amps = visualizer._pulseAmp;
          const cx = w * 0.5;
          const cy = h * 0.5;
          const minDim = Math.min(w, h);
          for (let i = 0; i < count; i++) {
            const p = count > 1 ? i / (count - 1) : 0;
            const amp = visualizer._sampleAt(bands, bandLen, p);
            amps[i] = amp;
            const seed = i * 2.399;
            const orbit = phase * (0.08 + (i % 5) * 0.011) + seed;
            const radius = (0.1 + 0.32 * ((i * 37) % 100) / 100) * minDim * (0.78 + energy * 0.24);
            xs[i] = cx + Math.cos(orbit + (i % 3) * 2.1) * radius * 1.12;
            ys[i] = cy + Math.sin(orbit * 1.17 + i) * radius * 0.92;
          }

          const maxLink = minDim * 0.42;
          const maxLinkSq = maxLink * maxLink;
          ctx.strokeStyle = secondaryCss;
          ctx.lineWidth = Math.max(0.8 * unit, 1 * unit * thickness);
          for (let i = 0; i < count; i++) {
            const amp = amps[i];
            if (amp < 0.12 && energy < 0.05)
              continue;
            for (let n = 0; n < 3; n++) {
              const offset = n === 0 ? 1 : (n === 1 ? 4 : 9);
              const j = (i + offset) % count;
              if (j === i)
                continue;
              const dx = xs[j] - xs[i];
              const dy = ys[j] - ys[i];
              const d2 = dx * dx + dy * dy;
              if (d2 > maxLinkSq || d2 < 1)
                continue;
              const d = Math.sqrt(d2);
              const linkAmp = Math.max(amp, amps[j]);
              const alpha = visualizer._clamp((1 - d / maxLink) * (0.07 + linkAmp * 0.45 + energy * 0.12) * (0.65 + pulse * 0.35), 0, 0.65);
              if (alpha <= 0.015)
                continue;
              ctx.globalAlpha = alpha;
              ctx.beginPath();
              ctx.moveTo(xs[i], ys[i]);
              ctx.lineTo(xs[j], ys[j]);
              ctx.stroke();
            }
          }

          for (let i = 0; i < count; i++) {
            const amp = amps[i];
            const radius = Math.max(1.1 * unit, (1.1 + amp * 5.2 * (0.55 + bass * 0.5) + pulse * 0.9) * unit * 0.8 * breath);
            const colorCss = i % 3 === 0 ? tertiaryCss : (i % 2 === 0 ? primaryCss : secondaryCss);
            ctx.fillStyle = colorCss;
            if (glow > 0.05) {
              ctx.globalAlpha = visualizer._clamp((0.05 + amp * 0.14 + pulse * 0.08) * Math.min(1.5, glow), 0, 0.4);
              ctx.beginPath();
              ctx.arc(xs[i], ys[i], radius * 2.4, 0, twoPi);
              ctx.fill();
            }
            ctx.globalAlpha = visualizer._clamp(0.22 + amp * 0.56 + pulse * 0.14 + energy * 0.06, 0, 0.92);
            ctx.beginPath();
            ctx.arc(xs[i], ys[i], radius, 0, twoPi);
            ctx.fill();
          }
          return;
        }

        if (fx === "nebula") {
          const blobs = Math.max(3, Math.min(8, Math.round(6 * Math.min(1.5, density))));
          const minDim = Math.min(w, h);
          const drift = phase * 0.11;
          for (let i = 0; i < blobs; i++) {
            const p = blobs > 1 ? i / (blobs - 1) : 0;
            const amp = visualizer._sampleAt(bands, bandLen, p);
            const metric = i % 3 === 0 ? bass : (i % 3 === 1 ? mid : treble);
            const seed = i * 1.913 + 0.7;
            const px = w * 0.5 + Math.sin(drift * (0.7 + (i % 3) * 0.24) + seed) * w * 0.27;
            const py = h * 0.5 + Math.cos(drift * (0.55 + (i % 4) * 0.16) + seed * 1.7) * h * 0.25;
            const radius = Math.max(2 * unit, minDim * (0.17 + 0.15 * ((i * 29) % 10) / 10) * (0.62 + energy * 0.4 + metric * 0.32) * (0.86 + pulse * 0.18) * breath);
            const colorCss = i % 3 === 0 ? primaryCss : (i % 3 === 1 ? secondaryCss : tertiaryCss);
            const baseAlpha = (0.028 + amp * 0.065 + energy * 0.04 + pulse * 0.025) * Math.min(1.4, 0.8 + glow * 0.2);
            ctx.fillStyle = colorCss;
            for (let k = 3; k >= 0; k--) {
              ctx.globalAlpha = visualizer._clamp(baseAlpha * (1 - k * 0.16), 0, 0.32);
              ctx.beginPath();
              ctx.arc(px, py, Math.max(1.5 * unit, radius * (0.36 + k * 0.23)), 0, twoPi);
              ctx.fill();
            }
          }
          return;
        }

        if (fx === "aurora") {
          const layerCount = density >= 1.35 ? 4 : 3;
          const step = Math.max(3 * unit, w / Math.max(24, 52 * Math.min(1.5, density)));
          for (let b = 0; b < layerCount; b++) {
            const variant = b % 3;
            const metric = variant === 0 ? bass : (variant === 1 ? mid : treble);
            const colorCss = variant === 0 ? tertiaryCss : (variant === 1 ? secondaryCss : primaryCss);
            const baseY = h * (0.36 + b * 0.11);
            const amp = h * (0.065 + metric * 0.13 + energy * 0.11 + pulse * 0.025) * breath;
            const freq = 1.25 + b * 0.36 + density * 0.2;
            const speed = 0.4 + b * 0.1;
            ctx.beginPath();
            let first = true;
            for (let x = 0; x <= w + step * 0.5; x += step) {
              const px = Math.min(x, w);
              const p = w > 0 ? px / w : 0;
              const s = visualizer._sampleAt(bands, bandLen, p);
              const wave = Math.sin(p * Math.PI * freq + phase * speed + b * 1.7) * 0.62
                  + Math.sin(p * Math.PI * freq * 2.15 - phase * speed * 0.55 + b) * 0.3;
              const y = baseY + wave * amp * (0.45 + s * 0.8);
              if (first) {
                ctx.moveTo(px, y);
                first = false;
              } else {
                ctx.lineTo(px, y);
              }
              if (x >= w)
                break;
            }
            ctx.strokeStyle = colorCss;
            if (glow > 0.05) {
              ctx.globalAlpha = visualizer._clamp((0.1 + energy * 0.08 + metric * 0.05) * Math.min(1.5, glow), 0, 0.35);
              ctx.lineWidth = Math.max(2 * unit, (5 + b) * unit * thickness * 0.6);
              ctx.stroke();
            }
            ctx.globalAlpha = visualizer._clamp(0.2 + metric * 0.18 + energy * 0.12, 0, 0.55);
            ctx.lineWidth = Math.max(1 * unit, 1.4 * unit * thickness);
            ctx.stroke();

            ctx.lineTo(w, h);
            ctx.lineTo(0, h);
            ctx.closePath();
            ctx.fillStyle = colorCss;
            ctx.globalAlpha = visualizer._clamp((0.05 + metric * 0.055 + energy * 0.045) * (0.85 + 0.12 * Math.min(1.5, glow)), 0, 0.28);
            ctx.fill();
          }
          return;
        }

        if (fx === "constellation") {
          const nodeCount = Math.max(12, Math.min(44, Math.round(30 * density)));
          const con = visualizer._ensureConstellation(w, h, nodeCount);
          const xs = con.xs;
          const ys = con.ys;
          const bandPos = con.bp;
          const amps = con.amp;
          const count = con.count;
          for (let i = 0; i < count; i++) {
            const twinkle = 0.72 + 0.28 * Math.sin(phase * (0.75 + (i % 5) * 0.12) + i * 1.7);
            amps[i] = visualizer._sampleAt(bands, bandLen, bandPos[i]) * twinkle;
          }

          const edgesI = con.ei;
          const edgesJ = con.ej;
          const edgesW = con.ew;
          const edgeCount = con.edgeCount;
          ctx.strokeStyle = secondaryCss;
          ctx.lineWidth = Math.max(0.8 * unit, 0.95 * unit * thickness);
          for (let e = 0; e < edgeCount; e++) {
            const i = edgesI[e] | 0;
            const j = edgesJ[e] | 0;
            const amp = Math.max(amps[i], amps[j]);
            const alpha = visualizer._clamp((0.035 + amp * 0.5 + energy * 0.12 + pulse * 0.12) * edgesW[e] * (0.65 + glow * 0.12), 0, 0.65);
            if (alpha <= 0.012)
              continue;
            ctx.globalAlpha = alpha;
            ctx.beginPath();
            ctx.moveTo(xs[i], ys[i]);
            ctx.lineTo(xs[j], ys[j]);
            ctx.stroke();
          }

          for (let i = 0; i < count; i++) {
            const amp = amps[i];
            const radius = Math.max(1 * unit, (1 + amp * 4.2 * (0.65 + bass * 0.35) + peak * 0.8 + pulse * 0.6) * unit * 0.85 * breath);
            const colorCss = i % 3 === 0 ? tertiaryCss : (i % 2 === 0 ? primaryCss : secondaryCss);
            ctx.fillStyle = colorCss;
            if (glow > 0.05) {
              ctx.globalAlpha = visualizer._clamp((0.045 + amp * 0.14 + energy * 0.04) * Math.min(1.5, glow), 0, 0.38);
              ctx.beginPath();
              ctx.arc(xs[i], ys[i], radius * 2.5, 0, twoPi);
              ctx.fill();
            }
            ctx.globalAlpha = visualizer._clamp(0.23 + amp * 0.58 + pulse * 0.12 + energy * 0.05, 0, 0.92);
            ctx.beginPath();
            ctx.arc(xs[i], ys[i], radius, 0, twoPi);
            ctx.fill();
          }
          return;
        }

        if (fx === "radar") {
          const cx = w * 0.5;
          const cy = h + 6 * unit;
          const maxR = Math.sqrt(w * w * 0.25 + h * h) * 1.02;
          let sweepProgress = ((phase / twoPi) * 2) % 1;
          if (sweepProgress < 0)
            sweepProgress += 1;
          const sweepAngle = Math.PI + sweepProgress * Math.PI;

          ctx.strokeStyle = primaryCss;
          ctx.lineWidth = Math.max(0.9 * unit, 1 * unit * thickness);
          ctx.globalAlpha = visualizer._clamp(0.08 + energy * 0.05 + pulse * 0.03, 0, 0.2);
          for (let ring = 1; ring <= 3; ring++) {
            ctx.beginPath();
            ctx.arc(cx, cy, maxR * ring / 3, Math.PI, twoPi);
            ctx.stroke();
          }
          for (let spoke = 1; spoke <= 3; spoke++) {
            const angle = Math.PI + spoke * Math.PI * 0.25;
            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.lineTo(cx + Math.cos(angle) * maxR, cy + Math.sin(angle) * maxR);
            ctx.stroke();
          }

          const trail = 0.6;
          ctx.fillStyle = primaryCss;
          for (let k = 0; k < 4; k++) {
            const a0 = sweepAngle - trail * (k + 1) * 0.25;
            const a1 = sweepAngle - trail * k * 0.25;
            ctx.globalAlpha = visualizer._clamp(0.15 * (1 - k * 0.19) * (0.55 + energy * 0.45 + pulse * 0.25) * breath, 0, 0.42);
            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.arc(cx, cy, maxR, a0, a1);
            ctx.closePath();
            ctx.fill();
          }
          ctx.strokeStyle = secondaryCss;
          ctx.globalAlpha = visualizer._clamp(0.3 + energy * 0.28 + pulse * 0.18, 0, 0.8);
          ctx.lineWidth = Math.max(1.1 * unit, 1.5 * unit * thickness);
          ctx.beginPath();
          ctx.moveTo(cx, cy);
          ctx.lineTo(cx + Math.cos(sweepAngle) * maxR, cy + Math.sin(sweepAngle) * maxR);
          ctx.stroke();

          const blipCount = Math.max(12, Math.min(40, Math.round(30 * Math.min(1.5, density))));
          for (let i = 0; i < blipCount; i++) {
            const p = blipCount > 1 ? i / (blipCount - 1) : 0;
            const amp = visualizer._sampleAt(bands, bandLen, p);
            if (amp < 0.16)
              continue;
            let age = sweepProgress - p;
            if (age < 0)
              age += 1;
            if (age > 0.7)
              continue;
            const fade = 1 - age / 0.7;
            const angle = Math.PI + p * Math.PI;
            const dist = maxR * (0.18 + 0.62 * amp) * (0.85 + 0.15 * Math.sin(i * 2.3 + phase * 0.2));
            const bx = cx + Math.cos(angle) * dist;
            const by = cy + Math.sin(angle) * dist;
            const alpha = visualizer._clamp(fade * (0.32 + amp * 0.55 + energy * 0.12) * (0.72 + pulse * 0.28), 0, 0.9);
            if (alpha <= 0.012)
              continue;
            const radius = Math.max(1.1 * unit, (1.4 + amp * 3.4) * unit * (0.82 + thickness * 0.08) * breath);
            ctx.fillStyle = i % 3 === 0 ? tertiaryCss : (i % 2 === 0 ? secondaryCss : primaryCss);
            if (glow > 0.05) {
              ctx.globalAlpha = visualizer._clamp(alpha * 0.25 * Math.min(1.6, glow), 0, 0.4);
              ctx.beginPath();
              ctx.arc(bx, by, radius * 2.3, 0, twoPi);
              ctx.fill();
            }
            ctx.globalAlpha = alpha;
            ctx.beginPath();
            ctx.arc(bx, by, radius, 0, twoPi);
            ctx.fill();
          }
          return;
        }

        if (fx === "mirror") {
          const gap = Math.max(1 * unit, (3.8 * unit) / Math.max(0.55, Math.min(2.2, thickness)));
          let count = Math.max(8, Math.min(64, Math.round(28 * density)));
          count = Math.min(count, Math.max(6, Math.floor((w + gap) / (2 * unit + gap))));
          const barWidth = Math.max(2 * unit, (w - gap * (count - 1)) / count);
          const totalWidth = barWidth * count + gap * (count - 1);
          const offsetX = (w - totalWidth) * 0.5;
          const half = h * 0.5;
          const drive = 0.35 + energy * 1.15 + bass * 0.2 + pulse * 0.25;
          const radius = Math.min(barWidth * 0.5, 6 * unit);
          for (let i = 0; i < count; i++) {
            const p = count > 1 ? i / (count - 1) : 0;
            const amp = visualizer._sampleAt(bands, bandLen, p);
            const level = visualizer._clamp(0.035 + amp * drive * 0.95 + onset * 0.05 * amp, 0.03, 0.96);
            const barH = Math.max(1.5 * unit, half * level * 0.9 * breath);
            const x = offsetX + i * (barWidth + gap);
            const colorCss = level > 0.75 ? tertiaryCss : (level > 0.45 ? secondaryCss : primaryCss);

            ctx.fillStyle = colorCss;
            ctx.globalAlpha = visualizer._clamp(0.15 + level * 0.58, 0, 0.92);
            visualizer._roundRectPath(ctx, x, half - barH, barWidth, barH, radius);
            ctx.fill();

            ctx.globalAlpha = visualizer._clamp(0.09 + level * 0.4, 0, 0.8);
            visualizer._roundRectPath(ctx, x, half, barWidth, barH, radius);
            ctx.fill();

            if (amp > 0.32 && glow > 0.05) {
              ctx.fillStyle = colorCss;
              ctx.globalAlpha = visualizer._clamp((amp - 0.2) * 0.3 * Math.min(1.5, glow), 0, 0.5);
              ctx.beginPath();
              ctx.arc(x + barWidth * 0.5, half - barH, Math.max(1 * unit, barWidth * 0.55), 0, twoPi);
              ctx.fill();
            }
          }
          ctx.strokeStyle = primaryCss;
          ctx.lineWidth = Math.max(1 * unit, 1 * unit * thickness);
          ctx.globalAlpha = visualizer._clamp(0.12 + energy * 0.1, 0, 0.24);
          ctx.beginPath();
          ctx.moveTo(0, half);
          ctx.lineTo(w, half);
          ctx.stroke();
          return;
        }

        if (fx === "ribbon") {
          const centerY = h * 0.55;
          const step = Math.max(3 * unit, w / Math.max(24, 56 * Math.min(1.5, density)));
          const amp = h * (0.06 + energy * 0.17 + bass * 0.05 + mid * 0.025) * breath;
          for (let layer = 0; layer < 2; layer++) {
            const primaryLayer = layer === 1;
            const colorCss = primaryLayer ? primaryCss : secondaryCss;
            const freq = primaryLayer ? 3.2 + density * 0.45 : 2.5 + density * 0.35;
            const speed = primaryLayer ? 0.55 : 0.34;
            const offset = primaryLayer ? 0 : 1.1;
            const ampMul = primaryLayer ? 1 : 0.72;

            ctx.beginPath();
            let prevX = 0;
            let prevY = centerY;
            let started = false;
            for (let x = 0; x <= w + step * 0.5; x += step) {
              const px = Math.min(x, w);
              const p = w > 0 ? px / w : 0;
              const s = visualizer._sampleAt(bands, bandLen, p);
              const carrier = Math.sin(p * Math.PI * freq + phase * speed + offset) * 0.62;
              const crest = Math.sin(p * Math.PI * freq * 2.1 - phase * speed * 0.6 + offset * 1.7) * 0.3;
              let y = centerY + h * 0.02 + amp * ampMul * (carrier + crest) * (0.5 + s * 0.85);
              if (pointerMix > 0.001) {
                const q = (px - pointerX) / Math.max(1, w * 0.24);
                y += (pointerY - y) * pointerMix * (primaryLayer ? 0.2 : 0.12) / (1 + q * q * q * q);
              }
              if (!started) {
                ctx.moveTo(px, y);
                prevX = px;
                prevY = y;
                started = true;
              } else {
                const mx = (prevX + px) * 0.5;
                const my = (prevY + y) * 0.5;
                ctx.quadraticCurveTo(prevX, prevY, mx, my);
                prevX = px;
                prevY = y;
              }
              if (x >= w)
                break;
            }
            ctx.lineTo(prevX, prevY);
            ctx.strokeStyle = colorCss;
            if (glow > 0.05) {
              ctx.globalAlpha = visualizer._clamp((primaryLayer ? 0.12 : 0.08) + energy * 0.08, 0, 0.35);
              ctx.lineWidth = Math.max(2 * unit, (primaryLayer ? 8 : 11) * unit * thickness * (0.75 + glow * 0.3));
              ctx.stroke();
            }
            ctx.globalAlpha = primaryLayer
                ? visualizer._clamp(0.46 + energy * 0.22 + pulse * 0.12, 0, 0.9)
                : visualizer._clamp(0.18 + energy * 0.12 + mid * 0.08, 0, 0.48);
            ctx.lineWidth = Math.max(1 * unit, (primaryLayer ? 2.2 : 5) * unit * thickness);
            ctx.stroke();
          }
          return;
        }

        if (fx === "silk") {
          const ribbons = density >= 0.95 ? 4 : 3;
          const step = Math.max(4 * unit, w / Math.max(20, 36 * Math.min(1.35, density)));
          const css = visualizer.inkCssList;
          const segments = Math.max(16, Math.min(96, Math.ceil(w / step)));
          if (!visualizer._silkTop) {
            visualizer._silkTop = new Float32Array(128);
            visualizer._silkBottom = new Float32Array(128);
          }
          const tops = visualizer._silkTop;
          const bottoms = visualizer._silkBottom;
          const baseAmp = h * (0.04 + energy * 0.09 + bass * 0.03) * breath;

          for (let r = 0; r < ribbons; r++) {
            const metric = r % 3 === 0 ? bass : (r % 3 === 1 ? mid : treble);
            const lane = h * (ribbons === 4 ? (0.25 + r * 0.165) : (0.29 + r * 0.21));
            const freq = 1.15 + r * 0.33 + density * 0.18;
            const speed = 0.34 + r * 0.075;
            const twistFreq = 1.6 + r * 0.45;
            const twistSpeed = 0.28 + r * 0.06;
            const phaseOff = r * 1.73;
            const amp = baseAmp * (0.62 + 0.15 * r) * (0.8 + metric * 0.4);
            const baseWidth = Math.max(1.5 * unit, h * 0.03 * thickness * (0.8 + 0.1 * r));
            const colorCss = css[r & 3];

            for (let i = 0; i <= segments; i++) {
              const p = i / segments;
              const px = w * p;
              const s = visualizer._sampleAt(bands, bandLen, p);
              let cy = lane
                  + Math.sin(p * Math.PI * freq + phase * speed + phaseOff) * amp
                  + Math.sin(p * Math.PI * freq * 2.13 - phase * speed * 0.65 + phaseOff * 1.3) * amp * 0.34;
              cy += Math.sin(p * Math.PI * 3.1 + phase * 0.42 + r * 1.1) * amp * 0.22 * s;
              if (pointerMix > 0.001) {
                const q = (px - pointerX) / Math.max(1, w * 0.22);
                cy += (pointerY - cy) * pointerMix * 0.22 / (1 + q * q * q * q);
              }
              const twist = 0.5 + 0.5 * Math.sin(p * Math.PI * twistFreq + phase * twistSpeed + r * 2.1);
              const halfW = Math.max(0.8 * unit, baseWidth * (0.36 + 0.64 * twist) * (0.72 + s * 0.55 + energy * 0.3));
              tops[i] = cy - halfW;
              bottoms[i] = cy + halfW;
            }

            ctx.beginPath();
            for (let i = 0; i <= segments; i++) {
              const x = w * i / segments;
              if (i === 0)
                ctx.moveTo(x, tops[i]);
              else
                ctx.lineTo(x, tops[i]);
            }
            for (let i = segments; i >= 0; i--) {
              const x = w * i / segments;
              ctx.lineTo(x, bottoms[i]);
            }
            ctx.closePath();

            const fillAlpha = visualizer._clamp((0.065 + energy * 0.07 + metric * 0.055 + pulse * 0.03) * (0.85 + 0.12 * Math.min(1.5, glow)), 0, 0.3);
            ctx.fillStyle = colorCss;
            ctx.globalAlpha = fillAlpha;
            ctx.fill();

            if (glow > 0.05) {
              ctx.strokeStyle = colorCss;
              ctx.globalAlpha = visualizer._clamp(fillAlpha * 0.55 * Math.min(1.6, glow), 0, 0.28);
              ctx.lineWidth = Math.max(2 * unit, baseWidth * (1.1 + glow * 0.45));
              ctx.stroke();
            }
            ctx.strokeStyle = colorCss;
            ctx.globalAlpha = visualizer._clamp(fillAlpha * 1.5 + 0.035, 0, 0.52);
            ctx.lineWidth = Math.max(0.8 * unit, 1.05 * unit * thickness);
            ctx.stroke();
          }
          return;
        }

        if (fx === "halo") {
          const centerX = w * 0.5 + (pointerMix > 0.001 ? (pointerX - w * 0.5) * pointerMix * 0.05 : 0);
          const centerY = h * 0.5 + (pointerMix > 0.001 ? (pointerY - h * 0.5) * pointerMix * 0.05 : 0);
          const minDim = Math.min(w, h);
          const baseR = minDim * 0.235 * (1 + bass * 0.06 + pulse * 0.05) * (0.94 + 0.06 * breath);
          const outerRange = minDim * (0.095 + 0.075 * energy + 0.045 * pulse) * breath;
          const innerR = baseR * 0.76 * (1 + bass * 0.03 + pulse * 0.03);
          const segments = Math.max(48, Math.min(96, Math.round(64 * Math.min(1.5, density))));
          const angleOffset = -Math.PI * 0.5 + phase * 0.06;
          const pointerAngle = pointerMix > 0.001 ? Math.atan2(pointerY - centerY, pointerX - centerX) : 999;

          ctx.beginPath();
          for (let i = 0; i <= segments; i++) {
            const p = i / segments;
            const mirrored = p <= 0.5 ? p * 2 : (1 - p) * 2;
            const amp = visualizer._sampleAt(bands, bandLen, mirrored);
            const angle = angleOffset + p * twoPi;
            let boost = 1;
            if (pointerMix > 0.001) {
              let delta = angle - pointerAngle;
              while (delta > Math.PI)
                delta -= twoPi;
              while (delta < -Math.PI)
                delta += twoPi;
              const proximity = Math.max(0, 1 - Math.abs(delta) / 0.75);
              boost += proximity * proximity * pointerMix * 0.55;
            }
            const spectral = (amp * 0.78 + bass * 0.14 + energy * 0.1 + pulse * 0.12) * boost;
            const radius = baseR + outerRange * spectral;
            const x = centerX + Math.cos(angle) * radius;
            const y = centerY + Math.sin(angle) * radius;
            if (i === 0)
              ctx.moveTo(x, y);
            else
              ctx.lineTo(x, y);
          }
          for (let i = segments; i >= 0; i--) {
            const p = i / segments;
            const angle = angleOffset + p * twoPi;
            const radius = innerR * (1 + 0.025 * Math.sin(angle * 3 + phase * 0.4));
            ctx.lineTo(centerX + Math.cos(angle) * radius, centerY + Math.sin(angle) * radius);
          }
          ctx.closePath();

          ctx.fillStyle = primaryCss;
          ctx.globalAlpha = visualizer._clamp(0.065 + energy * 0.075 + bass * 0.055 + pulse * 0.065, 0, 0.3);
          ctx.fill();

          ctx.strokeStyle = secondaryCss;
          if (glow > 0.05) {
            ctx.globalAlpha = visualizer._clamp((0.09 + energy * 0.12 + pulse * 0.1) * Math.min(1.5, glow), 0, 0.36);
            ctx.lineWidth = Math.max(2 * unit, (4 + glow * 2.2) * unit * thickness);
            ctx.stroke();
          }
          ctx.globalAlpha = visualizer._clamp(0.36 + energy * 0.24 + pulse * 0.12, 0, 0.84);
          ctx.lineWidth = Math.max(1 * unit, 1.35 * unit * thickness);
          ctx.stroke();

          const coreR = baseR * (0.52 + energy * 0.16 + bass * 0.1 + pulse * 0.08);
          ctx.fillStyle = primaryCss;
          for (let k = 3; k >= 1; k--) {
            ctx.globalAlpha = visualizer._clamp((0.024 + energy * 0.028 + pulse * 0.034) * (1 - k * 0.1), 0, 0.16);
            ctx.beginPath();
            ctx.arc(centerX, centerY, Math.max(2 * unit, coreR * k / 3), 0, twoPi);
            ctx.fill();
          }

          const tickCount = Math.max(10, Math.min(28, Math.round(18 * Math.min(1.5, density))));
          ctx.strokeStyle = tertiaryCss;
          ctx.lineWidth = Math.max(1 * unit, 1.1 * unit * thickness);
          for (let t = 0; t < tickCount; t++) {
            const p = t / tickCount;
            const mirrored = p <= 0.5 ? p * 2 : (1 - p) * 2;
            const amp = visualizer._sampleAt(bands, bandLen, mirrored);
            if (amp < 0.2)
              continue;
            const angle = angleOffset + p * twoPi;
            const ca = Math.cos(angle);
            const sa = Math.sin(angle);
            const tickInner = baseR * 0.92;
            const tickOuter = baseR + outerRange * (amp * 0.88 + energy * 0.1 + pulse * 0.12);
            ctx.globalAlpha = visualizer._clamp((amp - 0.12) * 0.7 + pulse * 0.14, 0, 0.72);
            ctx.beginPath();
            ctx.moveTo(centerX + ca * tickInner, centerY + sa * tickInner);
            ctx.lineTo(centerX + ca * tickOuter, centerY + sa * tickOuter);
            ctx.stroke();
            if (glow > 0.05) {
              ctx.fillStyle = tertiaryCss;
              ctx.globalAlpha = visualizer._clamp((0.14 + amp * 0.3) * Math.min(1.5, glow), 0, 0.55);
              ctx.beginPath();
              ctx.arc(centerX + ca * tickOuter, centerY + sa * tickOuter, Math.max(1 * unit, (1.1 + amp * 1.1) * unit), 0, twoPi);
              ctx.fill();
            }
          }
          return;
        }

        if (fx === "field") {
          const minDim = Math.min(w, h);
          const loops = Math.max(3, Math.min(7, Math.round(3 + density * 1.5)));
          const points = Math.max(14, Math.min(36, Math.round(20 * Math.min(1.5, density))));
          const hillCount = 2 + (pointerMix > 0.01 ? 1 : 0);
          for (let hill = 0; hill < hillCount; hill++) {
            let cx, cy, scale, metric, colorCss, seed;
            if (hill === 0) {
              cx = w * (0.33 + 0.05 * Math.sin(phase * 0.16));
              cy = h * (0.47 + 0.06 * Math.cos(phase * 0.13));
              scale = 0.33;
              metric = bass;
              colorCss = primaryCss;
              seed = 0.4;
            } else if (hill === 1) {
              cx = w * (0.68 + 0.045 * Math.cos(phase * 0.12));
              cy = h * (0.54 + 0.05 * Math.sin(phase * 0.18));
              scale = 0.235;
              metric = mid;
              colorCss = secondaryCss;
              seed = 1.9;
            } else {
              cx = pointerX;
              cy = pointerY;
              scale = 0.17 * pointerMix;
              metric = treble;
              colorCss = tertiaryCss;
              seed = 2.8;
            }
            const hillLoops = hill === 2 ? 3 : (hill === 1 ? Math.max(2, loops - 1) : loops);
            for (let l = 0; l < hillLoops; l++) {
              const fraction = (l + 1) / hillLoops;
              const baseRadius = Math.max(2 * unit, minDim * scale * fraction * (0.82 + energy * 0.22 + metric * 0.24) * breath);
              ctx.beginPath();
              for (let i = 0; i <= points; i++) {
                const p = i / points;
                const angle = p * twoPi;
                const sampleP = (p + hill * 0.37) % 1;
                const s = visualizer._sampleAt(bands, bandLen, sampleP);
                const wobble = 1
                    + 0.16 * Math.sin(angle * 3 + phase * 0.35 + seed + l * 0.5)
                    + 0.1 * Math.sin(angle * 5 - phase * 0.27 + seed * 2.1 + l)
                    + 0.06 * Math.sin(angle * 2 + phase * 0.5 + l * 1.4);
                const radius = Math.max(1.5 * unit, baseRadius * wobble * (0.78 + s * 0.42) * (1 + pulse * 0.08 * fraction));
                const x = cx + Math.cos(angle) * radius;
                const y = cy + Math.sin(angle) * radius * 0.82;
                if (i === 0)
                  ctx.moveTo(x, y);
                else
                  ctx.lineTo(x, y);
              }
              ctx.closePath();
              const hillAlpha = hill === 2 ? pointerMix : 1;
              const levelAlpha = visualizer._clamp((0.085 + fraction * 0.2 + metric * 0.14 + energy * 0.1) * hillAlpha, 0, 0.65);
              const lw = Math.max(1 * unit, (l === 0 ? 1.45 : 0.95) * unit * thickness * (0.9 + 0.1 * l));
              ctx.strokeStyle = colorCss;
              if (glow > 0.05) {
                ctx.globalAlpha = visualizer._clamp(levelAlpha * 0.24 * Math.min(1.8, glow), 0, 0.32);
                ctx.lineWidth = lw * (2.1 + glow * 1.2);
                ctx.stroke();
              }
              ctx.globalAlpha = levelAlpha;
              ctx.lineWidth = lw;
              ctx.stroke();
            }
          }
          return;
        }

        if (fx === "embers") {
          if (!visualizer._embersReady)
            visualizer._ensureEmberPool();
          const cap = visualizer._emberCapacity;
          const xs = visualizer._emberX;
          const ys = visualizer._emberY;
          const vxs = visualizer._emberVX;
          const vys = visualizer._emberVY;
          const ages = visualizer._emberAge;
          const lives = visualizer._emberLife;
          const sizes = visualizer._emberSize;
          const colors = visualizer._emberColor;
          const actives = visualizer._emberActive;
          const css = visualizer.inkCssList;
          const intensityAlpha = visualizer._clamp((0.45 + energy * 0.3 + bass * 0.2 + pulse * 0.25 + onset * 0.15) * breath, 0, 1);
          for (let i = 0; i < cap; i++) {
            if (!actives[i])
              continue;
            const life = Math.max(0.0001, lives[i]);
            const t = visualizer._clamp(ages[i] / life, 0, 1);
            const fadeIn = Math.min(1, t * 9);
            const fadeOut = (1 - t) * (1 - t);
            const flicker = 0.65 + 0.35 * Math.sin(phase * 3.1 + i * 1.7);
            const alpha = visualizer._clamp(fadeIn * fadeOut * intensityAlpha * flicker, 0, 0.95);
            if (alpha <= 0.012)
              continue;
            const x = xs[i];
            const y = ys[i];
            const size = Math.max(0.8 * unit, sizes[i] * (1.12 - 0.45 * t) * (0.75 + 0.25 * Math.min(1.5, glow)));
            const colorCss = css[colors[i] & 3];
            const vx = vxs[i];
            const vy = vys[i];
            const tail = 0.045;
            ctx.strokeStyle = colorCss;
            ctx.globalAlpha = visualizer._clamp(alpha * 0.55, 0, 0.8);
            ctx.lineWidth = Math.max(1 * unit, size * 0.8);
            ctx.beginPath();
            ctx.moveTo(x - vx * tail, y - vy * tail);
            ctx.lineTo(x, y);
            ctx.stroke();
            if (glow > 0.05) {
              ctx.fillStyle = colorCss;
              ctx.globalAlpha = visualizer._clamp(alpha * 0.22 * Math.min(1.8, glow), 0, 0.48);
              ctx.beginPath();
              ctx.arc(x, y, size * (2 + glow * 0.4), 0, twoPi);
              ctx.fill();
            }
            ctx.fillStyle = colorCss;
            ctx.globalAlpha = alpha;
            ctx.beginPath();
            ctx.arc(x, y, size, 0, twoPi);
            ctx.fill();
          }
          return;
        }
      } finally {
        ctx.restore();
      }
    }
  }

  function _clamp(value, minValue, maxValue) {
    return value < minValue ? minValue : (value > maxValue ? maxValue : value);
  }

  function _sampleAt(data, len, p) {
    if (!data || len <= 0)
      return 0;
    const position = _clamp(p, 0, 1) * (len - 1);
    const low = Math.floor(position);
    const high = Math.min(len - 1, low + 1);
    const fraction = position - low;
    const a = Number(data[low]) || 0;
    const b = Number(data[high]) || 0;
    return _clamp(a + (b - a) * fraction, 0, 1);
  }

  function _optNumber(key, fallback, minValue, maxValue) {
    const source = visualizer.options;
    if (!source || typeof source !== "object")
      return fallback;
    const raw = source[key];
    if (raw === undefined || raw === null || raw === "")
      return fallback;
    const number = Number(raw);
    if (!isFinite(number))
      return fallback;
    return _clamp(number, minValue, maxValue);
  }

  function _optString(key, fallback, allowed) {
    const source = visualizer.options;
    if (!source || typeof source !== "object")
      return fallback;
    const value = source[key];
    if (typeof value !== "string" || allowed.indexOf(value) < 0)
      return fallback;
    return value;
  }

  function _optBool(key, fallback) {
    const source = visualizer.options;
    if (!source || typeof source !== "object")
      return fallback;
    const value = source[key];
    if (value === undefined || value === null)
      return fallback;
    if (typeof value === "boolean")
      return value;
    if (typeof value === "string")
      return value !== "" && value !== "false" && value !== "0";
    return !!value;
  }

  function _parseColor(raw) {
    if (typeof raw !== "string")
      return "transparent";
    const value = raw.trim();
    if (value === "")
      return "transparent";
    if (!/^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(value)
        && !/^rgba?\(/.test(value)
        && !/^hsla?\(/.test(value))
      return "transparent";
    try {
      return Qt.color(value);
    } catch (e) {
      return "transparent";
    }
  }

  function _ensureContrast(color) {
    const background = HydraColor.mSurfaceContainerHigh;
    const bgLum = 0.2126 * background.r + 0.7152 * background.g + 0.0722 * background.b;
    let fg = Qt.rgba(color.r, color.g, color.b, 1);
    const fgLum = 0.2126 * fg.r + 0.7152 * fg.g + 0.0722 * fg.b;
    const difference = Math.abs(fgLum - bgLum);
    if (difference < 0.24) {
      const mix = Math.min(0.55, 0.24 + (0.24 - difference) * 1.5);
      const ink = HydraColor.mOnSurface;
      fg = Qt.rgba(fg.r + (ink.r - fg.r) * mix,
                   fg.g + (ink.g - fg.g) * mix,
                   fg.b + (ink.b - fg.b) * mix,
                   1);
    }
    return fg;
  }

  function _rgbCss(color) {
    const r = Math.round(_clamp(color.r, 0, 1) * 255);
    const g = Math.round(_clamp(color.g, 0, 1) * 255);
    const b = Math.round(_clamp(color.b, 0, 1) * 255);
    return "rgb(" + r + "," + g + "," + b + ")";
  }

  function _unit() {
    const root = visualizer.panelRoot;
    const unitValue = root && root.panelUnit !== undefined ? Number(root.panelUnit) : Number(Style.uiScaleRatio);
    return isFinite(unitValue) && unitValue > 0 ? unitValue : 1;
  }

  function _roundRectPath(ctx, x, y, widthValue, heightValue, radiusValue) {
    const r = Math.max(0, Math.min(radiusValue, widthValue * 0.5, heightValue * 0.5));
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + widthValue - r, y);
    ctx.quadraticCurveTo(x + widthValue, y, x + widthValue, y + r);
    ctx.lineTo(x + widthValue, y + heightValue - r);
    ctx.quadraticCurveTo(x + widthValue, y + heightValue, x + widthValue - r, y + heightValue);
    ctx.lineTo(x + r, y + heightValue);
    ctx.quadraticCurveTo(x, y + heightValue, x, y + heightValue - r);
    ctx.lineTo(x, y + r);
    ctx.quadraticCurveTo(x, y, x + r, y);
    ctx.closePath();
  }

  function _ensurePulseBuffers() {
    if (!visualizer._pulseX) {
      visualizer._pulseX = new Float32Array(64);
      visualizer._pulseY = new Float32Array(64);
      visualizer._pulseAmp = new Float32Array(64);
    }
  }

  function _ensureConstellation(w, h, nodeCount) {
    const cached = visualizer._constellation;
    if (cached && cached.w === w && cached.h === h && cached.count === nodeCount)
      return cached;

    const xs = new Float32Array(nodeCount);
    const ys = new Float32Array(nodeCount);
    const bp = new Float32Array(nodeCount);
    const amp = new Float32Array(nodeCount);
    const safeW = Math.max(1, w);
    const safeH = Math.max(1, h);
    for (let i = 0; i < nodeCount; i++) {
      const s1 = Math.sin((i + 1) * 12.9898) * 43758.5453;
      const fx = s1 - Math.floor(s1);
      const s2 = Math.sin((i + 1) * 78.233) * 24634.6345;
      const fy = s2 - Math.floor(s2);
      xs[i] = (0.06 + 0.88 * fx) * safeW;
      ys[i] = (0.08 + 0.84 * fy) * safeH;
      bp[i] = nodeCount > 1 ? i / (nodeCount - 1) : 0;
    }

    const maxEdges = Math.min(120, Math.max(24, Math.round(nodeCount * 2.6)));
    const ei = new Float32Array(maxEdges);
    const ej = new Float32Array(maxEdges);
    const ew = new Float32Array(maxEdges);
    const reach = Math.min(safeW, safeH) * 0.36;
    let reachSq = reach * reach;
    if (reachSq < 4)
      reachSq = 4;
    let edgeCount = 0;
    for (let i = 0; i < nodeCount && edgeCount < maxEdges; i++) {
      for (let j = i + 1; j < nodeCount && edgeCount < maxEdges; j++) {
        const dx = xs[j] - xs[i];
        const dy = ys[j] - ys[i];
        const d2 = dx * dx + dy * dy;
        if (d2 <= 1 || d2 >= reachSq)
          continue;
        ei[edgeCount] = i;
        ej[edgeCount] = j;
        ew[edgeCount] = 1 - Math.sqrt(d2) / reach;
        edgeCount++;
      }
    }

    const result = {
      "w": w,
      "h": h,
      "count": nodeCount,
      "xs": xs,
      "ys": ys,
      "bp": bp,
      "amp": amp,
      "ei": ei,
      "ej": ej,
      "ew": ew,
      "edgeCount": edgeCount
    };
    visualizer._constellation = result;
    return result;
  }

  function _ensureEmberPool() {
    if (visualizer._embersReady)
      return;
    const cap = visualizer._emberCapacity;
    visualizer._emberX = new Float32Array(cap);
    visualizer._emberY = new Float32Array(cap);
    visualizer._emberVX = new Float32Array(cap);
    visualizer._emberVY = new Float32Array(cap);
    visualizer._emberAge = new Float32Array(cap);
    visualizer._emberLife = new Float32Array(cap);
    visualizer._emberSize = new Float32Array(cap);
    visualizer._emberColor = new Float32Array(cap);
    visualizer._emberActive = new Float32Array(cap);
    visualizer._embersReady = true;
  }

  function _clearEmbers() {
    if (!visualizer._embersReady)
      return;
    const active = visualizer._emberActive;
    for (let i = 0; i < visualizer._emberCapacity; i++)
      active[i] = 0;
    visualizer._emberCursor = 0;
    visualizer._emberSpawnAccum = 0;
    visualizer._emberPrevOnset = 0;
    visualizer._emberPrevPulse = 0;
    visualizer._pointerSpawnX = -9999;
    visualizer._pointerSpawnY = -9999;
    visualizer._pointerSpawnPhase = -10;
  }

  function _spawnEmber(x, y, vx, vy, life, size, colorIndex) {
    if (!visualizer._embersReady)
      visualizer._ensureEmberPool();
    const cap = visualizer._emberCapacity;
    const index = visualizer._emberCursor;
    visualizer._emberCursor = (index + 1) % cap;
    visualizer._emberX[index] = x;
    visualizer._emberY[index] = y;
    visualizer._emberVX[index] = vx;
    visualizer._emberVY[index] = vy;
    visualizer._emberAge[index] = 0;
    visualizer._emberLife[index] = Math.max(0.05, life);
    visualizer._emberSize[index] = Math.max(0.5, size);
    visualizer._emberColor[index] = colorIndex;
    visualizer._emberActive[index] = 1;
  }

  function _stepEmbers(frameDelta) {
    if (!visualizer._embersReady)
      visualizer._ensureEmberPool();
    const speed = _optNumber("speed", 1, 0, 8);
    const simDt = frameDelta * speed;
    if (!(simDt > 0) || !visualizer.motionRunning)
      return;

    const w = visualizer.width;
    const h = visualizer.height;
    if (w <= 0 || h <= 0)
      return;

    const unit = visualizer._unit();
    const density = _optNumber("density", 1, 0.25, 2.5);
    const thickness = _optNumber("thickness", 1, 0.25, 2.5);
    const model = visualizer.activeMotion;
    const energy = _clamp(Number(model && model.energy) || 0, 0, 1);
    const bass = _clamp(Number(model && model.bass) || 0, 0, 1);
    const onset = _clamp(Number(model && model.onset) || 0, 0, 1);
    const pulse = _clamp(Number(model && model.pulse) || 0, 0, 1);
    const ambientDrift = _optBool("ambient", true) && _optString("silence", "rest", ["rest", "drift"]) === "drift";

    const cap = visualizer._emberCapacity;
    const xs = visualizer._emberX;
    const ys = visualizer._emberY;
    const vxs = visualizer._emberVX;
    const vys = visualizer._emberVY;
    const ages = visualizer._emberAge;
    const lives = visualizer._emberLife;
    const actives = visualizer._emberActive;
    const drag = Math.exp(-simDt * 0.75);
    const buoyancy = h * 0.055;
    const minX = -8 * unit;
    const maxX = w + 8 * unit;
    const minY = -10 * unit;

    for (let i = 0; i < cap; i++) {
      if (!actives[i])
        continue;
      const age = ages[i] + simDt;
      if (age >= lives[i]) {
        actives[i] = 0;
        continue;
      }
      ages[i] = age;
      let vx = vxs[i] * drag;
      let vy = vys[i] * drag - buoyancy * simDt;
      vxs[i] = vx;
      vys[i] = vy;
      const x = xs[i] + vx * simDt;
      const y = ys[i] + vy * simDt;
      if (x < minX || x > maxX || y < minY) {
        actives[i] = 0;
        continue;
      }
      xs[i] = x;
      ys[i] = y;
    }

    let spawnCount = 0;
    const liveSignal = visualizer.active && (energy > 0.002 || bass > 0.002 || onset > 0.02 || pulse > 0.02);
    if (liveSignal) {
      const rate = (energy * 17 + bass * 13 + 2.2) * density;
      visualizer._emberSpawnAccum += rate * simDt;
      spawnCount = Math.floor(visualizer._emberSpawnAccum);
      visualizer._emberSpawnAccum -= spawnCount;
      if (spawnCount > 8) {
        visualizer._emberSpawnAccum = 0;
        spawnCount = 8;
      }
    } else if (ambientDrift && visualizer.motionRunning) {
      visualizer._emberSpawnAccum += 1.1 * density * simDt;
      spawnCount = Math.floor(visualizer._emberSpawnAccum);
      visualizer._emberSpawnAccum -= spawnCount;
      if (spawnCount > 2) {
        visualizer._emberSpawnAccum = 0;
        spawnCount = 2;
      }
    }

    const onsetTrigger = onset > 0.26 && visualizer._emberPrevOnset <= 0.26;
    const pulseTrigger = pulse > 0.4 && visualizer._emberPrevPulse <= 0.4;
    if (liveSignal && (onsetTrigger || pulseTrigger)) {
      const burst = Math.max(2, Math.round((3 + bass * 5) * Math.min(1.5, density) * (onsetTrigger ? onset : pulse)));
      spawnCount += Math.min(10, burst);
    }
    visualizer._emberPrevOnset = onset;
    visualizer._emberPrevPulse = pulse;

    if (spawnCount > 0) {
      const speedUp = h * (0.26 + bass * 0.2);
      for (let s = 0; s < spawnCount; s++) {
        const x = w * (0.07 + 0.86 * Math.random());
        const y = h * (0.8 + 0.18 * Math.random());
        const vy = -(speedUp * (0.55 + Math.random() * 0.8));
        const vx = (Math.random() - 0.5) * w * 0.12;
        const life = 0.85 + Math.random() * 1.1;
        const size = Math.max(1 * unit, (1.25 + Math.random() * 2.1) * unit * (0.82 + 0.16 * Math.min(1.5, thickness)));
        const colorIndex = Math.floor(Math.random() * 4);
        visualizer._spawnEmber(x, y, vx, vy, life, size, colorIndex);
      }
    }
  }

  function _spawnPointerSparks(x, y) {
    visualizer._ensureEmberPool();
    const unit = visualizer._unit();
    const h = Math.max(1, visualizer.height);
    const count = 1 + Math.floor(Math.random() * 2.4);
    for (let i = 0; i < count; i++) {
      const angle = -Math.PI * 0.5 + (Math.random() - 0.5) * Math.PI * 1.5;
      const speed = h * (0.14 + Math.random() * 0.24);
      visualizer._spawnEmber(x,
                             y,
                             Math.cos(angle) * speed,
                             Math.sin(angle) * speed - h * 0.06,
                             0.45 + Math.random() * 0.42,
                             Math.max(1 * unit, (1.15 + Math.random() * 1.75) * unit),
                             Math.floor(Math.random() * 4));
    }
  }

  function _notePointer(x, y) {
    if (!visualizer.motionAllowed || !visualizer.pointerEnabled || !visualizer.shouldAnimate)
      return;
    visualizer._pointerX = x;
    visualizer._pointerY = y;
    visualizer._pointerActive = true;
    if (visualizer.effect === "embers" && visualizer.motionRunning) {
      const phase = visualizer.motionPhase;
      let deltaPhase = phase - visualizer._pointerSpawnPhase;
      if (deltaPhase < 0)
        deltaPhase += Math.PI * 2;
      const moved = Math.abs(x - visualizer._pointerSpawnX) + Math.abs(y - visualizer._pointerSpawnY);
      if (deltaPhase > 0.11 || moved > 6) {
        visualizer._spawnPointerSparks(x, y);
        visualizer._pointerSpawnX = x;
        visualizer._pointerSpawnY = y;
        visualizer._pointerSpawnPhase = phase;
        visualizer._requestPaint();
      }
    }
  }

  function _notePointerLeave() {
    visualizer._pointerActive = false;
    visualizer._pointerSpawnX = -9999;
    visualizer._pointerSpawnY = -9999;
    visualizer._pointerSpawnPhase = -10;
  }

  function _syncPhase() {
    const raw = visualizer.motionPhase;
    if (!visualizer._phasePrimed) {
      visualizer._phaseContinuous = raw;
      visualizer._phaseRawLast = raw;
      visualizer._phasePrimed = true;
      return;
    }
    let delta = raw - visualizer._phaseRawLast;
    if (delta < -Math.PI)
      delta += Math.PI * 2;
    else if (delta > Math.PI)
      delta -= Math.PI * 2;
    visualizer._phaseContinuous += delta;
    visualizer._phaseRawLast = raw;
  }

  function _onFrame(frameDelta) {
    const dt = _clamp(Number(frameDelta) || 0, 0, 0.1);
    const ease = 1 - Math.exp(-dt * 10);
    const target = visualizer._pointerActive ? 1 : 0;
    visualizer._pointerMix += (target - visualizer._pointerMix) * ease;
    if (visualizer.effect === "embers")
      visualizer._stepEmbers(dt);
    visualizer._requestPaint();
  }

  function _requestPaint() {
    if (!visualizer.canPaint)
      return;
    if (visualCanvas.opacity <= 0.001)
      return;
    visualCanvas.requestPaint();
  }
}
