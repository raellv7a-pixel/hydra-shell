import QtQuick
import QtQuick.Window
import Quickshell
import qs.Commons

// Original QML implementation of the Gravity Stars Background concept by
// Animate UI (Brett Jackson). Renders lightweight Canvas sprites with one
// reusable radial halo image; no gradients are allocated per star or frame.
Item {
  id: root

  property int starsCount: 75
  property real starsSize: 2
  property real starsOpacity: 0.75
  property real glowIntensity: 15
  property string glowAnimation: "ease"
  property real movementSpeed: 0.3
  property real mouseInfluence: 100
  property string mouseGravity: "attract"
  property real gravityStrength: 75
  property bool starsInteraction: false
  property string starsInteractionType: "bounce"
  property color color: HydraColor.mOnSurface
  property real cornerRadius: Style.radiusM

  readonly property real _scale: Math.max(0.05, Style.uiScaleRatio)
  readonly property real _dpr: Math.max(1, Screen.devicePixelRatio || 1)
  readonly property real _opacity: Math.max(0, Math.min(1, root.starsOpacity))
  readonly property real _glowPx: Math.max(0, root.glowIntensity) * root._scale
  readonly property real _influencePx: Math.max(0, root.mouseInfluence) * root._scale
  readonly property real _gravityPx: Math.max(0, root.gravityStrength) * root._scale
  readonly property real _speedPx: Math.max(0, root.movementSpeed) * 60 * root._scale
  readonly property string _tintCss: {
    const c = root.color;
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")";
  }
  readonly property string _haloSource: "data:image/svg+xml;charset=utf-8," + encodeURIComponent(
    "<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64' viewBox='0 0 64 64'>" +
    "<defs><radialGradient id='halo' cx='50%' cy='50%' r='50%'>" +
    "<stop offset='0' stop-color='#ffffff' stop-opacity='1'/>" +
    "<stop offset='0.16' stop-color='#ffffff' stop-opacity='0.94'/>" +
    "<stop offset='0.42' stop-color='#ffffff' stop-opacity='0.28'/>" +
    "<stop offset='1' stop-color='#ffffff' stop-opacity='0'/>" +
    "</radialGradient></defs>" +
    "<circle cx='32' cy='32' r='32' fill='url(#halo)'/></svg>"
  )

  property var _stars: []
  property real _pointerX: 0
  property real _pointerY: 0

  Accessible.ignored: true

  readonly property bool _motionAllowed: Luminous.motion && Style.animationNormal > 0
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
  readonly property bool _windowVisible: !!Window.window && Window.window.visible
  readonly property bool _running: root.visible && root._windowVisible && root._inView
    && root._motionAllowed && root.width > 0 && root.height > 0

  onStarsCountChanged: Qt.callLater(root._rebuildStars)
  onStarsSizeChanged: Qt.callLater(root._rebuildStars)
  onMovementSpeedChanged: Qt.callLater(root._rebuildStars)
  on_ScaleChanged: Qt.callLater(root._rebuildStars)
  onStarsOpacityChanged: root._requestPaint()
  onGlowIntensityChanged: root._requestPaint()
  onColorChanged: root._requestPaint()
  onCornerRadiusChanged: root._requestPaint()
  onWidthChanged: Qt.callLater(root._rebuildStars)
  onHeightChanged: Qt.callLater(root._rebuildStars)
  onVisibleChanged: if (root.visible) root._requestPaint()
  Component.onCompleted: Qt.callLater(root._rebuildStars)

  function _requestPaint() {
    if (canvas)
      canvas.requestPaint();
  }

  function _rebuildStars() {
    const w = root.width;
    const h = root.height;
    if (w <= 0 || h <= 0) {
      root._stars = [];
      root._requestPaint();
      return;
    }

    const count = Math.max(0, root.starsCount);
    const size = Math.max(0, root.starsSize);
    const speed = root._speedPx;
    const stars = [];
    for (let i = 0; i < count; i++) {
      const angle = Math.random() * Math.PI * 2;
      const dirX = Math.cos(angle);
      const dirY = Math.sin(angle);
      stars.push({
        x: Math.random() * w,
        y: Math.random() * h,
        radius: (1 + Math.random() * size) * root._scale,
        dirX: dirX,
        dirY: dirY,
        vx: dirX * speed,
        vy: dirY * speed,
        heat: 0,
        heatVel: 0,
        proximity: 0,
        boost: 0
      });
    }
    root._stars = stars;
    root._requestPaint();
  }

  function _step() {
    // Fixed simulation step per displayed frame, including high refresh rates.
    const dt = 1 / 60;
    const stars = root._stars;
    const count = stars.length;
    const w = root.width;
    const h = root.height;
    if (count === 0 || w <= 0 || h <= 0)
      return;

    const scale = root._scale;
    const speed = root._speedPx * 0.65;
    const influence = root._influencePx;
    const influenceSq = influence * influence;
    const gravity = root._gravityPx;
    const gravitySign = root.mouseGravity === "repel" ? -1 : 1;
    const pointerX = root._pointerX;
    const pointerY = root._pointerY;
    const relax = 1 - Math.exp(-dt * 1.5);
    const ease = 1 - Math.exp(-dt * 6);
    const springStiffness = 90;
    const springDamping = Math.exp(-dt * 14);

    // Base drift stays nonzero; mouse impulses decay smoothly back to it.
    for (let i = 0; i < count; i++) {
      const s = stars[i];
      const baseVx = s.dirX * speed;
      const baseVy = s.dirY * speed;
      s.vx += (baseVx - s.vx) * relax;
      s.vy += (baseVy - s.vy) * relax;

      let proximity = 0;
      if (influence > 0) {
        const dx = pointerX - s.x;
        const dy = pointerY - s.y;
        const d2 = dx * dx + dy * dy;
        if (d2 > 0.0001 && d2 < influenceSq) {
          const d = Math.sqrt(d2);
          const falloff = 1 - d / influence;
          proximity = falloff * falloff;
          if (gravity > 0) {
            const accel = gravity * proximity * gravitySign;
            s.vx += (dx / d) * accel * dt;
            s.vy += (dy / d) * accel * dt;
          }
        } else if (d2 <= 0.0001) {
          proximity = 1;
        }
      }
      s.proximity = proximity;
      s.boost = 0;
    }

    // Optional pairwise interactions; skipped entirely in the default path.
    if (root.starsInteraction && count > 1) {
      const merge = root.starsInteractionType === "merge";
      const reachBase = 28 * scale;
      for (let i = 0; i < count; i++) {
        const a = stars[i];
        for (let j = i + 1; j < count; j++) {
          const b = stars[j];
          const dx = b.x - a.x;
          const dy = b.y - a.y;
          const reach = reachBase + (a.radius + b.radius) * 3;
          const d2 = dx * dx + dy * dy;
          if (d2 <= 0.0001 || d2 >= reach * reach)
            continue;

          const d = Math.sqrt(d2);
          const nx = dx / d;
          const ny = dy / d;
          const overlap = 1 - d / reach;
          const boost = Math.min(1, overlap * (merge ? 0.85 : 0.75));
          if (boost > a.boost)
            a.boost = boost;
          if (boost > b.boost)
            b.boost = boost;

          if (merge) {
            const accel = 55 * scale * overlap;
            a.vx += nx * accel * dt;
            a.vy += ny * accel * dt;
            b.vx -= nx * accel * dt;
            b.vy -= ny * accel * dt;
          } else {
            const sumR = a.radius + b.radius;
            const accel = 90 * scale * overlap;
            a.vx -= nx * accel * dt;
            a.vy -= ny * accel * dt;
            b.vx += nx * accel * dt;
            b.vy += ny * accel * dt;
            if (d < sumR) {
              const correction = (sumR - d) * 0.5;
              a.x -= nx * correction;
              a.y -= ny * correction;
              b.x += nx * correction;
              b.y += ny * correction;
              const rvx = b.vx - a.vx;
              const rvy = b.vy - a.vy;
              const vn = rvx * nx + rvy * ny;
              if (vn < 0) {
                const impulse = -vn * 0.8;
                a.vx -= nx * impulse;
                a.vy -= ny * impulse;
                b.vx += nx * impulse;
                b.vy += ny * impulse;
              }
            }
          }
        }
      }
    }

    for (let i = 0; i < count; i++) {
      const s = stars[i];
      const target = Math.min(1, Math.max(s.proximity, s.boost));
      if (root.glowAnimation === "instant") {
        s.heat = target;
        s.heatVel = 0;
      } else if (root.glowAnimation === "spring") {
        s.heatVel += (target - s.heat) * springStiffness * dt;
        s.heatVel *= springDamping;
        s.heat += s.heatVel * dt;
        if (s.heat < 0) {
          s.heat = 0;
          s.heatVel = 0;
        } else if (s.heat > 1.35) {
          s.heat = 1.35;
          s.heatVel = 0;
        }
      } else {
        s.heat += (target - s.heat) * ease;
        s.heatVel = 0;
      }

      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.x = ((s.x % w) + w) % w;
      s.y = ((s.y % h) + h) % h;
    }

    root._requestPaint();
  }

  HoverHandler {
    id: hover
    enabled: root._motionAllowed
    blocking: false

    onPointChanged: {
      if (!hover.hovered)
        return;
      root._pointerX = hover.point.position.x;
      root._pointerY = hover.point.position.y;
    }
    onHoveredChanged: {
      if (hover.hovered) {
        root._pointerX = hover.point.position.x;
        root._pointerY = hover.point.position.y;
      }
      // Keep the last pointer position after the pointer leaves.
    }
  }

  FrameAnimation {
    running: root._running && root.starsCount > 0
    onTriggered: root._step()
  }

  Image {
    id: haloImage
    visible: false
    source: root._haloSource
    sourceSize: Qt.size(Math.ceil(64 * root._dpr), Math.ceil(64 * root._dpr))
    cache: true
    asynchronous: true
    smooth: true
    onStatusChanged: if (status === Image.Ready) root._requestPaint()
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true

    onPaint: {
      const ctx = getContext("2d");
      ctx.clearRect(0, 0, width, height);
      const stars = root._stars;
      if (width <= 0 || height <= 0 || !stars || stars.length === 0)
        return;

      ctx.save();
      const radius = Math.max(0, Math.min(root.cornerRadius, width / 2, height / 2));
      ctx.beginPath();
      ctx.roundedRect(0, 0, width, height, radius, radius);
      ctx.clip();

      const glowPx = root._glowPx;
      const opacity = root._opacity;
      const haloReady = haloImage.status === Image.Ready;
      ctx.fillStyle = "#ffffff";
      for (let i = 0; i < stars.length; i++) {
        const s = stars[i];
        const r = s.radius;
        if (r <= 0)
          continue;
        const heat = Math.max(0, Math.min(1.35, s.heat));
        if (haloReady && glowPx > 0) {
          const haloRadius = r + glowPx * (1 + heat * 0.25);
          const haloAlpha = Math.min(1, opacity * (0.22 + 0.55 * heat));
          if (haloAlpha > 0.001) {
            ctx.globalAlpha = haloAlpha;
            ctx.drawImage(haloImage, s.x - haloRadius, s.y - haloRadius, haloRadius * 2, haloRadius * 2);
          }
        }
        const coreAlpha = Math.min(1, opacity * (1 + heat * 0.35));
        if (coreAlpha > 0.001) {
          ctx.globalAlpha = coreAlpha;
          ctx.beginPath();
          ctx.arc(s.x, s.y, r, 0, Math.PI * 2);
          ctx.fill();
        }
      }

      // Tint all white sprites with the current ink color while preserving
      // their accumulated alpha.
      ctx.globalAlpha = 1;
      ctx.globalCompositeOperation = "source-in";
      ctx.fillStyle = root._tintCss;
      ctx.fillRect(0, 0, width, height);
      ctx.restore();
    }
  }
}
