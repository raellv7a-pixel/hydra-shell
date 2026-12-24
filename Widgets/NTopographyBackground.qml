// Concept: Animate UI - original implementation.
import QtQuick
import QtQuick.Window
import Quickshell
import qs.Commons

Item {
  id: root

  property color color: Luminous.accent
  property int density: 16
  property real speed: 1.0
  property real noiseScale: 1.0
  property real peakHeight: 1.0
  property bool interactive: true
  property real cornerRadius: Luminous.radius
  property bool forceCanvas: false

  readonly property int _levels: Math.max(1, Math.min(16, root.density))
  readonly property bool _motionAllowed: Luminous.motion
  readonly property real _deviceDpr: Math.max(1, Screen.devicePixelRatio || 1)
  readonly property bool _shaderLayer: root._deviceDpr > 2
  readonly property bool _softwareApi: GraphicsInfo.api === GraphicsInfo.Software
  readonly property bool _useCanvas: root.forceCanvas || root._softwareApi || root._shaderFailed
  readonly property real _introEase: 1 - Math.pow(1 - root._intro, 3)
  readonly property bool _windowVisible: !!Window.window && Window.window.visible
  readonly property var _flickable: {
    let node = root.parent;
    while (node) {
      if (node instanceof Flickable)
        return node;
      node = node.parent;
    }
    return null;
  }
  readonly property bool _inView: {
    const flick = root._flickable;
    if (!flick || !flick.contentItem)
      return true;
    const pos = root.mapToItem(flick.contentItem, 0, 0);
    return pos.x + root.width > flick.contentX && pos.x < flick.contentX + flick.width
        && pos.y + root.height > flick.contentY && pos.y < flick.contentY + flick.height;
  }
  readonly property bool _running: root.visible && root._windowVisible && root._inView && root._motionAllowed

  property bool _shaderFailed: false
  property real _time: 0
  property real _intro: root._motionAllowed ? 0 : 1
  property real _paintAccum: 0
  property real _peakX: 0.5
  property real _peakY: 0.5
  property real _peakVX: 0
  property real _peakVY: 0
  property real _peakEnergy: 0
  property real _peakVE: 0
  property real _peakTargetX: 0.5
  property real _peakTargetY: 0.5
  property real _peakTargetE: 0
  property var _waves: []
  property vector4d _wv0: Qt.vector4d(0, 0, -1, 0)
  property vector4d _wv1: Qt.vector4d(0, 0, -1, 0)
  property vector4d _wv2: Qt.vector4d(0, 0, -1, 0)
  property vector4d _wv3: Qt.vector4d(0, 0, -1, 0)
  property var _grid: null
  property var _crossX: null
  property var _crossY: null

  Accessible.ignored: true

  function _fract(x) {
    return x - Math.floor(x);
  }

  function _gradDot(ix, iy, fx, fy) {
    const qx = _fract(ix * 0.1031);
    const qy = _fract(iy * 0.1030);
    const qz = _fract(ix * 0.0973);
    const d = qx * (qy + 33.33) + qy * (qz + 33.33) + qz * (qx + 33.33);
    const rx = qx + d;
    const ry = qy + d;
    const rz = qz + d;
    const gx = _fract((rx + ry) * rz) * 2 - 1;
    const gy = _fract((rx + rz) * ry) * 2 - 1;
    return gx * fx + gy * fy;
  }

  function _gnoise(x, y) {
    const ix = Math.floor(x);
    const iy = Math.floor(y);
    const fx = x - ix;
    const fy = y - iy;
    const ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
    const uy = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
    const a = _gradDot(ix, iy, fx, fy);
    const b = _gradDot(ix + 1, iy, fx - 1, fy);
    const c = _gradDot(ix, iy + 1, fx, fy - 1);
    const d = _gradDot(ix + 1, iy + 1, fx - 1, fy - 1);
    const top = a + (b - a) * ux;
    const bottom = c + (d - c) * ux;
    return top + (bottom - top) * uy;
  }

  function _fieldAt(u, v, w, h) {
    const aspect = w / Math.max(h, 1);
    const ns = Math.max(0.05, root.noiseScale);
    const px = (u - 0.5) * aspect * 2 * ns;
    const py = (v - 0.5) * 2 * ns;
    const t = root._time * root.speed;
    const driftX = 0.045 * t;
    const driftY = -0.028 * t;
    let qx = px * 1.15 + driftX;
    let qy = py * 1.15 + driftY;
    const warpX = _gnoise(qx * 0.85, qy * 0.85 + 2.7);
    const warpY = _gnoise(qx * 0.85 + 5.3, qy * 0.85 + 1.1);
    qx += warpX * 0.55;
    qy += warpY * 0.55;

    let n = _gnoise(qx + driftX * 0.6, qy + driftY * 0.6) * 0.70;
    n += _gnoise(qx * 2.13 + 7.1 - driftX * 0.35, qy * 2.13 + 3.9 - driftY * 0.35) * 0.30;
    let field = 0.5 + n * 0.82;

    const energy = Math.max(0, root._peakEnergy);
    if (energy > 0.0001) {
      const ddx = (u - root._peakX) * aspect;
      const ddy = v - root._peakY;
      field += Math.exp(-(ddx * ddx + ddy * ddy) / (0.25 * 0.25))
          * energy * root.peakHeight * 0.18;
    }

    const waves = root._waves;
    for (let i = 0; i < waves.length; ++i) {
      const wave = waves[i];
      const phase = wave.age / 2.6;
      if (phase < 0 || phase >= 1)
        continue;
      const ddx = (u - wave.x) * aspect;
      const ddy = v - wave.y;
      const ring = (Math.sqrt(ddx * ddx + ddy * ddy) - phase * 0.62) / 0.055;
      const fall = 1 - phase;
      field += Math.exp(-ring * ring) * fall * fall * 0.13;
    }

    return Math.max(0, Math.min(1, field));
  }

  function _rgba(mixWhite, alpha) {
    const c = root.color;
    const k = Math.max(0, Math.min(1, mixWhite));
    const r = Math.round((c.r + (1 - c.r) * k) * 255);
    const g = Math.round((c.g + (1 - c.g) * k) * 255);
    const b = Math.round((c.b + (1 - c.b) * k) * 255);
    return "rgba(" + r + "," + g + "," + b + "," + Math.max(0, Math.min(1, alpha)) + ")";
  }

  function _paintCanvas(ctx, w, h) {
    if (w <= 0 || h <= 0)
      return;

    // Canvas applies DPR automatically; paint in logical coordinates.
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.clearRect(0, 0, w, h);

    const c = root.color;
    if (c.a <= 0)
      return;

    const fade = root._introEase * c.a;
    const reveal = root._introEase;
    const levels = root._levels;
    const lineScale = 1 / Math.min(2, root._deviceDpr);

    ctx.save();
    const radius = Math.max(0, Math.min(root.cornerRadius, Math.min(w, h) * 0.5));
    ctx.beginPath();
    if (radius > 0) {
      ctx.moveTo(radius, 0);
      ctx.lineTo(w - radius, 0);
      ctx.quadraticCurveTo(w, 0, w, radius);
      ctx.lineTo(w, h - radius);
      ctx.quadraticCurveTo(w, h, w - radius, h);
      ctx.lineTo(radius, h);
      ctx.quadraticCurveTo(0, h, 0, h - radius);
      ctx.lineTo(0, radius);
      ctx.quadraticCurveTo(0, 0, radius, 0);
      ctx.closePath();
    } else {
      ctx.rect(0, 0, w, h);
    }
    ctx.clip();

    const washGrad = ctx.createLinearGradient(0, 0, w, 0);
    washGrad.addColorStop(0.0, _rgba(0, 0.008));
    washGrad.addColorStop(0.55, _rgba(0, 0.015));
    washGrad.addColorStop(1.0, _rgba(0, 0.021));
    ctx.globalAlpha = reveal * c.a;
    ctx.fillStyle = washGrad;
    ctx.fillRect(0, 0, w, h);

    const minorGrad = ctx.createLinearGradient(0, 0, w, 0);
    minorGrad.addColorStop(0.0, _rgba(0.08, 0.26));
    minorGrad.addColorStop(0.55, _rgba(0.08, 0.70));
    minorGrad.addColorStop(1.0, _rgba(0.08, 1.0));
    const majorGrad = ctx.createLinearGradient(0, 0, w, 0);
    majorGrad.addColorStop(0.0, _rgba(0.32, 0.26));
    majorGrad.addColorStop(0.55, _rgba(0.32, 0.70));
    majorGrad.addColorStop(1.0, _rgba(0.32, 1.0));

    // Coarse, reused grid; crossing coordinates are fixed typed arrays (no per-point garbage).
    const cols = Math.max(10, Math.min(48, Math.ceil(w / 34) + 1));
    const rows = Math.max(8, Math.min(30, Math.ceil(h / 34) + 1));
    const count = cols * rows;
    if (!root._grid || root._grid.length !== count) {
      root._grid = new Float32Array(count);
      root._crossX = new Float32Array(4);
      root._crossY = new Float32Array(4);
    }
    const grid = root._grid;
    const cx = root._crossX;
    const cy = root._crossY;

    for (let row = 0; row < rows; ++row) {
      const v = row / (rows - 1);
      const offset = row * cols;
      for (let col = 0; col < cols; ++col)
        grid[offset + col] = _fieldAt(col / (cols - 1), v, w, h);
    }

    ctx.lineJoin = "round";
    ctx.lineCap = "round";
    const cellW = w / (cols - 1);
    const cellH = h / (rows - 1);

    for (let li = 0; li < levels; ++li) {
      const level = (li + 0.5) / levels;
      const major = (li + 1) % 5 === 0;
      ctx.beginPath();
      let hasPath = false;

      for (let row = 0; row < rows - 1; ++row) {
        const y0 = row * cellH;
        const y1 = y0 + cellH;
        const top = row * cols;
        const bottom = top + cols;

        for (let col = 0; col < cols - 1; ++col) {
          const a = grid[top + col];
          const b = grid[top + col + 1];
          const c2 = grid[bottom + col];
          const d = grid[bottom + col + 1];
          const ia = a > level;
          const ib = b > level;
          const ic = c2 > level;
          const id = d > level;
          if (ia === ib && ib === id && id === ic)
            continue;

          const x0 = col * cellW;
          const x1 = x0 + cellW;
          let n = 0;
          if (ia !== ib) {
            cx[n] = x0 + cellW * ((level - a) / (b - a));
            cy[n] = y0;
            ++n;
          }
          if (ib !== id) {
            cx[n] = x1;
            cy[n] = y0 + cellH * ((level - b) / (d - b));
            ++n;
          }
          if (id !== ic) {
            cx[n] = x0 + cellW * ((level - c2) / (d - c2));
            cy[n] = y1;
            ++n;
          }
          if (ic !== ia) {
            cx[n] = x0;
            cy[n] = y0 + cellH * ((level - a) / (c2 - a));
            ++n;
          }

          if (n === 2) {
            ctx.moveTo(cx[0], cy[0]);
            ctx.lineTo(cx[1], cy[1]);
            hasPath = true;
          } else if (n === 4) {
            if (ia === ((a + b + c2 + d) * 0.25 > level)) {
              ctx.moveTo(cx[0], cy[0]);
              ctx.lineTo(cx[1], cy[1]);
              ctx.moveTo(cx[2], cy[2]);
              ctx.lineTo(cx[3], cy[3]);
            } else {
              ctx.moveTo(cx[0], cy[0]);
              ctx.lineTo(cx[3], cy[3]);
              ctx.moveTo(cx[1], cy[1]);
              ctx.lineTo(cx[2], cy[2]);
            }
            hasPath = true;
          }
        }
      }

      if (!hasPath)
        continue;

      if (major) {
        ctx.strokeStyle = majorGrad;
        ctx.lineWidth = 4.2 * lineScale;
        ctx.globalAlpha = fade * 0.065;
        ctx.stroke();
        ctx.lineWidth = 1.8 * lineScale;
        ctx.globalAlpha = fade * 0.68;
        ctx.stroke();
      } else {
        ctx.strokeStyle = minorGrad;
        ctx.lineWidth = 0.85 * lineScale;
        ctx.globalAlpha = fade * 0.34;
        ctx.stroke();
      }
    }

    ctx.restore();
  }

  function _repaintIfCanvas() {
    if (root._useCanvas && root.visible && canvas.visible
        && root.width > 0 && root.height > 0)
      canvas.requestPaint();
  }

  function _noteMove(px, py) {
    if (!root._motionAllowed || !root.interactive || root.width <= 0 || root.height <= 0)
      return;
    root._peakTargetX = Math.max(0, Math.min(1, px / root.width));
    root._peakTargetY = Math.max(0, Math.min(1, py / root.height));
    root._peakTargetE = 1;
  }

  function _noteLeave() {
    root._peakTargetE = 0;
  }

  function _noteTap(px, py) {
    if (!root._motionAllowed || !root.interactive || root.width <= 0 || root.height <= 0)
      return;
    const waves = root._waves;
    if (waves.length >= 4)
      waves.shift();
    waves.push({
      x: Math.max(0, Math.min(1, px / root.width)),
      y: Math.max(0, Math.min(1, py / root.height)),
      age: 0
    });
    root._syncWaves();
    root._repaintIfCanvas();
  }

  function _syncWaves() {
    const waves = root._waves;
    root._wv0 = waves[0] ? Qt.vector4d(waves[0].x, waves[0].y, waves[0].age, 1) : Qt.vector4d(0, 0, -1, 0);
    root._wv1 = waves[1] ? Qt.vector4d(waves[1].x, waves[1].y, waves[1].age, 1) : Qt.vector4d(0, 0, -1, 0);
    root._wv2 = waves[2] ? Qt.vector4d(waves[2].x, waves[2].y, waves[2].age, 1) : Qt.vector4d(0, 0, -1, 0);
    root._wv3 = waves[3] ? Qt.vector4d(waves[3].x, waves[3].y, waves[3].age, 1) : Qt.vector4d(0, 0, -1, 0);
  }

  function _resetMotion() {
    root._time = 0;
    root._paintAccum = 0;
    root._intro = root._motionAllowed ? 0 : 1;
    root._peakX = 0.5;
    root._peakY = 0.5;
    root._peakVX = 0;
    root._peakVY = 0;
    root._peakEnergy = 0;
    root._peakVE = 0;
    root._peakTargetX = 0.5;
    root._peakTargetY = 0.5;
    root._peakTargetE = 0;
    root._waves = [];
    root._syncWaves();
    root._repaintIfCanvas();
  }

  function _step(delta) {
    const dt = Math.min(0.1, Math.max(0, delta));
    if (dt <= 0)
      return;

    root._time += dt;
    if (root._intro < 1)
      root._intro = Math.min(1, root._intro + dt / 1.8);

    // Elastic pointer peak: x'' = -120 * (x - target) - 20 * x'.
    const steps = Math.max(1, Math.min(16, Math.ceil(dt * 120)));
    const h = dt / steps;
    for (let i = 0; i < steps; ++i) {
      root._peakVX += (-120 * (root._peakX - root._peakTargetX) - 20 * root._peakVX) * h;
      root._peakX += root._peakVX * h;
      root._peakVY += (-120 * (root._peakY - root._peakTargetY) - 20 * root._peakVY) * h;
      root._peakY += root._peakVY * h;
      root._peakVE += (-120 * (root._peakEnergy - root._peakTargetE) - 20 * root._peakVE) * h;
      root._peakEnergy += root._peakVE * h;
    }

    const waves = root._waves;
    if (waves.length > 0) {
      let write = 0;
      for (let i = 0; i < waves.length; ++i) {
        const wave = waves[i];
        wave.age += dt;
        if (wave.age < 2.6)
          waves[write++] = wave;
      }
      if (write !== waves.length)
        waves.length = write;
      root._syncWaves();
    }

    if (root._useCanvas) {
      root._paintAccum += dt;
      if (root._paintAccum >= 1 / 30) {
        root._paintAccum = 0;
        root._repaintIfCanvas();
      }
    }
  }

  on_MotionAllowedChanged: root._resetMotion()
  onInteractiveChanged: {
    if (!root.interactive) {
      root._peakTargetE = 0;
      if (!root._motionAllowed)
        root._resetMotion();
    }
  }
  onWidthChanged: root._repaintIfCanvas()
  onHeightChanged: root._repaintIfCanvas()
  onColorChanged: root._repaintIfCanvas()
  onDensityChanged: root._repaintIfCanvas()
  onSpeedChanged: root._repaintIfCanvas()
  onNoiseScaleChanged: root._repaintIfCanvas()
  onPeakHeightChanged: root._repaintIfCanvas()
  onCornerRadiusChanged: root._repaintIfCanvas()
  on_UseCanvasChanged: root._repaintIfCanvas()
  on_RunningChanged: {
    if (root._running)
      root._repaintIfCanvas();
  }
  onVisibleChanged: {
    if (root.visible)
      root._repaintIfCanvas();
  }
  Component.onCompleted: root._resetMotion()

  FrameAnimation {
    id: clock
    running: root._running
    onTriggered: root._step(frameTime)
  }

  HoverHandler {
    id: hover
    enabled: root._motionAllowed && root.interactive
    blocking: false
    onPointChanged: {
      if (!hover.hovered || !hover.point)
        return;
      root._noteMove(hover.point.position.x, hover.point.position.y);
    }
    onHoveredChanged: {
      if (hover.hovered && hover.point)
        root._noteMove(hover.point.position.x, hover.point.position.y);
      else
        root._noteLeave();
    }
    onEnabledChanged: {
      if (enabled && hover.hovered && hover.point)
        root._noteMove(hover.point.position.x, hover.point.position.y);
      else if (!enabled)
        root._noteLeave();
    }
  }

  TapHandler {
    id: tap
    enabled: root._motionAllowed && root.interactive
    acceptedButtons: Qt.LeftButton
    gesturePolicy: TapHandler.DragThreshold
    onTapped: function(eventPoint) {
      root._noteTap(eventPoint.position.x, eventPoint.position.y);
    }
  }

  ShaderEffect {
    id: effect
    anchors.fill: parent
    visible: !root._useCanvas
    blending: true
    layer.enabled: root._shaderLayer
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(root.width * 2)),
                               Math.max(1, Math.ceil(root.height * 2)))

    property vector2d itemSize: Qt.vector2d(width, height)
    property real cornerRadius: root.cornerRadius
    property real time: root._time
    property real intro: root._introEase
    property real density: root._levels
    property real speed: root.speed
    property real noiseScale: Math.max(0.05, root.noiseScale)
    property real peakHeight: root.peakHeight
    property color tint: root.color
    property vector4d peak: Qt.vector4d(root._peakX, root._peakY, Math.max(0, root._peakEnergy), 0)
    property vector4d wave0: root._wv0
    property vector4d wave1: root._wv1
    property vector4d wave2: root._wv2
    property vector4d wave3: root._wv3

    fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/Shaders/qsb/topography.frag.qsb")

    onStatusChanged: {
      if (effect.status === ShaderEffect.Error)
        root._shaderFailed = true;
    }
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    visible: root._useCanvas
    antialiasing: true
    renderTarget: Canvas.Image
    renderStrategy: Canvas.Cooperative
    canvasSize: Qt.size(Math.max(1, width), Math.max(1, height))
    onCanvasSizeChanged: {
      if (visible)
        requestPaint();
    }
    onVisibleChanged: {
      if (visible)
        requestPaint();
    }
    onPaint: {
      const ctx = getContext("2d");
      if (ctx)
        root._paintCanvas(ctx, width, height);
    }
  }
}
