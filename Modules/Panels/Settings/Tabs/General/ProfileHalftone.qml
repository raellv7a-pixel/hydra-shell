// Halftone Background (Printed in dots) by @dorianbaffier, KokonutUI, https://github.com/kokonut-labs/kokonutui MIT Copyright (c) 2026 Dorian Baffier.

import QtQuick
import qs.Commons

Item {
  id: root

  implicitWidth: 970 * Style.uiScaleRatio
  implicitHeight: 245 * Style.uiScaleRatio
  Accessible.ignored: true

  readonly property bool darkTheme: HydraColor.previewDarkMode !== null ? !!HydraColor.previewDarkMode : Settings.data.colorSchemes.darkMode
  readonly property color inkColor: HydraColor.blend(HydraColor.mOnSurface, Luminous.accent, 0.3)
  readonly property color paperColor: Luminous.surface
  readonly property real inkOpacity: 0.88
  readonly property real lensFineFactor: 2.2
  readonly property int revealDuration: 900
  readonly property real lensDiameter: Math.max(1, Math.min(Math.min(width, height) * 0.46, 112 * Style.uiScaleRatio))
  readonly property real lensRadius: lensDiameter / 2
  readonly property real lensTargetX: {
    const half = lensRadius;
    const max = Math.max(half, width - half);
    return Math.max(half, Math.min(max, pointerX));
  }
  readonly property real lensTargetY: {
    const half = lensRadius;
    const max = Math.max(half, height - half);
    return Math.max(half, Math.min(max, pointerY));
  }

  property real reveal: 0
  property real pointerX: 0
  property real pointerY: 0
  property bool pointerHovered: false

  onRevealChanged: fieldCanvas.requestPaint()
  onDarkThemeChanged: root.repaintTexture()
  onInkColorChanged: root.repaintTexture()
  onPaperColorChanged: {
    if (lensCanvas.visible)
      lensCanvas.requestPaint();
  }

  function repaintTexture() {
    fieldCanvas.requestPaint();
    if (lensCanvas.visible)
      lensCanvas.requestPaint();
  }

  function rgba(color, alpha) {
    const a = Math.max(0, Math.min(1, alpha));
    return "rgba(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + "," + a + ")";
  }

  function inkGradient(ctx, offsetX) {
    const gradient = ctx.createLinearGradient(-offsetX, 0, root.width - offsetX, 0);
    const quiet = root.inkOpacity * 0.6;
    gradient.addColorStop(0, rgba(root.inkColor, quiet));
    gradient.addColorStop(0.6, rgba(root.inkColor, quiet));
    gradient.addColorStop(0.7, rgba(root.inkColor, root.inkOpacity));
    gradient.addColorStop(1, rgba(root.inkColor, root.inkOpacity));
    return gradient;
  }

  function drawFloorShadow(ctx, w, h, ink, strength) {
    if (strength <= 0)
      return;
    const cx = w * 0.79;
    const cy = h * 0.48;
    const radius = Math.min(h * 0.38, w * 0.164);
    if (radius <= 0)
      return;
    ctx.save();
    ctx.translate(cx + radius * 0.12, cy + radius * 1.02);
    ctx.scale(radius * 0.95, radius * 0.24);
    const gradient = ctx.createRadialGradient(0, 0, 0, 0, 0, 1);
    gradient.addColorStop(0, rgba(ink, 0.16 * strength));
    gradient.addColorStop(0.55, rgba(ink, 0.07 * strength));
    gradient.addColorStop(1, rgba(ink, 0));
    ctx.fillStyle = gradient;
    ctx.beginPath();
    ctx.arc(0, 0, 1, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }

  function drawDots(ctx, originX, originY, w, h, pitch, reveal) {
    if (w <= 0 || h <= 0 || pitch <= 0)
      return;

    const step = pitch / Math.SQRT2;
    const colStep = step * 2;
    const maxDot = pitch * 0.59;
    const outsideDot = maxDot * Math.sqrt(0.025);
    const sphereCx = root.width * 0.79;
    const sphereCy = root.height * 0.48;
    const sphere = Math.min(root.height * 0.38, root.width * 0.164);
    const sphereSq = sphere * sphere;
    const dark = root.darkTheme;
    const sweep = reveal * 1.5;
    const invDiagonal = 1 / (root.width + root.height);
    const pad = maxDot + step;
    const left = originX - pad;
    const right = originX + w + pad;
    const top = originY - pad;
    const bottom = originY + h + pad;

    ctx.fillStyle = inkGradient(ctx, originX);
    ctx.beginPath();

    const firstRow = Math.floor(top / step);
    const lastRow = Math.ceil(bottom / step);
    for (let row = firstRow; row <= lastRow; row++) {
      const y = row * step;
      const offset = (row & 1) ? step : 0;
      const firstCol = Math.floor((left - offset) / colStep);
      const lastCol = Math.ceil((right - offset) / colStep);
      for (let col = firstCol; col <= lastCol; col++) {
        const x = offset + col * colStep;
        let growth = 1;
        if (reveal < 1) {
          const front = sweep - (x + y) * invDiagonal;
          if (front <= 0)
            continue;
          if (front < 1 / 3) {
            const remaining = 1 - front * 3;
            growth = 1 - remaining * remaining * remaining;
          }
        }
        if (growth <= 0)
          continue;

        let radius = outsideDot;
        if (sphere > 0) {
          const dx = x - sphereCx;
          const dy = y - sphereCy;
          if (dx * dx + dy * dy < sphereSq) {
            const nx = dx / sphere;
            const ny = dy / sphere;
            const nz = Math.sqrt(Math.max(0, 1 - nx * nx - ny * ny));
            const brightness = 0.12 + 0.88 * Math.max(0, -0.55 * nx - 0.6 * ny + 0.58 * nz);
            const value = dark ? brightness : 1 - brightness;
            if (value > 0.025)
              radius = maxDot * Math.sqrt(value);
          }
        }

        radius *= growth;
        if (radius < 0.03)
          continue;
        const localX = x - originX;
        const localY = y - originY;
        ctx.moveTo(localX + radius, localY);
        ctx.arc(localX, localY, radius, 0, Math.PI * 2);
      }
    }
    ctx.fill();
  }

  function paintField(ctx) {
    const w = fieldCanvas.width;
    const h = fieldCanvas.height;
    ctx.clearRect(0, 0, w, h);
    if (w <= 0 || h <= 0 || root.reveal <= 0)
      return;

    const pitch = 6 * Style.uiScaleRatio;
    if (pitch <= 0)
      return;

    if (!root.darkTheme)
      drawFloorShadow(ctx, w, h, root.inkColor, Math.min(1, root.reveal * 1.25));
    drawDots(ctx, 0, 0, w, h, pitch, root.reveal);
  }

  function paintLens(ctx) {
    const w = lensCanvas.width;
    const h = lensCanvas.height;
    ctx.clearRect(0, 0, w, h);
    if (w <= 0 || h <= 0)
      return;

    const localCx = w / 2;
    const localCy = h / 2;
    const outer = Math.min(localCx, localCy);
    const lineWidth = Math.max(1, Style.borderS);
    const circleRadius = outer - lineWidth / 2;
    if (circleRadius <= 0)
      return;

    ctx.save();
    ctx.beginPath();
    ctx.arc(localCx, localCy, circleRadius, 0, Math.PI * 2);
    ctx.clip();
    ctx.fillStyle = rgba(root.paperColor, 1);
    ctx.fillRect(0, 0, w, h);

    const originX = lensCanvas.x;
    const originY = lensCanvas.y;
    const pitch = (6 * Style.uiScaleRatio) / root.lensFineFactor;

    if (!root.darkTheme) {
      ctx.save();
      ctx.translate(-originX, -originY);
      drawFloorShadow(ctx, root.width, root.height, root.inkColor, 1);
      ctx.restore();
    }

    drawDots(ctx, originX, originY, w, h, pitch, 1);
    ctx.restore();

    ctx.save();
    ctx.strokeStyle = rgba(root.inkColor, 0.25);
    ctx.lineWidth = lineWidth;
    ctx.beginPath();
    ctx.arc(localCx, localCy, circleRadius, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  }

  NumberAnimation {
    id: revealAnimation
    target: root
    property: "reveal"
    from: 0
    to: 1
    duration: root.revealDuration
    easing.type: Easing.Linear
  }

  Connections {
    target: Luminous
    function onMotionChanged() {
      if (!Luminous.motion && root.reveal < 1) {
        revealAnimation.stop();
        root.reveal = 1;
      }
    }
  }

  Component.onCompleted: {
    if (Luminous.motion && root.visible)
      revealAnimation.restart();
    else
      root.reveal = 1;
  }

  HoverHandler {
    enabled: root.visible && root.width > 0 && root.height > 0

    onHoveredChanged: {
      if (hovered) {
        root.pointerX = point.position.x;
        root.pointerY = point.position.y;
      }
      root.pointerHovered = hovered;
    }

    onPointChanged: {
      if (!hovered)
        return;
      root.pointerX = point.position.x;
      root.pointerY = point.position.y;
    }
  }

  Canvas {
    id: fieldCanvas
    anchors.fill: parent
    antialiasing: true
    Accessible.ignored: true

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: root.paintField(getContext("2d"))
  }

  Canvas {
    id: lensCanvas
    width: root.lensDiameter
    height: width
    visible: root.pointerHovered && root.reveal >= 1
    x: root.lensTargetX - width / 2
    y: root.lensTargetY - height / 2
    z: 1
    antialiasing: true
    Accessible.ignored: true

    onXChanged: if (visible) requestPaint()
    onYChanged: if (visible) requestPaint()
    onWidthChanged: if (visible) requestPaint()
    onHeightChanged: if (visible) requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onPaint: root.paintLens(getContext("2d"))

    Behavior on x {
      enabled: Luminous.motion && root.pointerHovered
      NumberAnimation {
        duration: 80
        easing.type: Easing.OutCubic
      }
    }
    Behavior on y {
      enabled: Luminous.motion && root.pointerHovered
      NumberAnimation {
        duration: 80
        easing.type: Easing.OutCubic
      }
    }
  }
}
