pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Widgets
import "UmbrielColorUtils.js" as ColorUtils

// Illustrative preview of the Hydra gradient border: a cheap static Canvas
// drawing of the real stop order and direction, never a compositor surface.
Rectangle {
  id: root

  property var stops: []
  property string direction: "perimeter"
  property real borderWidth: 2
  property real cornerRadius: 10

  readonly property real metricScale: Style.uiScaleRatio
  readonly property real frameAreaTop: Math.round(38 * root.metricScale)
  readonly property real frameAreaBottom: Math.round(14 * root.metricScale)
  readonly property real frameAreaHeight: Math.max(0, root.height - root.frameAreaTop - root.frameAreaBottom)
  readonly property real frameWidth: {
    const marginX = Math.round(22 * root.metricScale);
    const preferred = Math.round(300 * root.metricScale);
    return Math.max(0, Math.min(preferred, root.width - marginX * 2));
  }
  readonly property real frameHeight: Math.max(0, Math.min(Math.round(root.frameWidth * 0.54), root.frameAreaHeight))
  readonly property real frameX: Math.round((root.width - root.frameWidth) / 2)
  readonly property real frameY: root.frameAreaTop + Math.round((root.frameAreaHeight - root.frameHeight) / 2)
  readonly property real frameRadius: {
    const wanted = Math.max(0, Number(root.cornerRadius) || 0) * root.metricScale;
    return Math.max(0, Math.min(wanted, root.frameWidth / 2, root.frameHeight / 2));
  }
  readonly property real strokeWidth: Math.max(Math.round(2 * root.metricScale),
    Math.round(Math.max(0, Number(root.borderWidth) || 0) * root.metricScale))
  readonly property var resolvedStops: {
    const out = [];
    const source = Array.isArray(root.stops) ? root.stops : [];
    for (const value of source) {
      const normalized = ColorUtils.normalizeCss(String(value === undefined || value === null ? "" : value));
      if (normalized !== "")
        out.push(normalized);
    }
    if (out.length > 0)
      return out;
    return [
      ColorUtils.cssFromColor(HydraColor.mPrimary),
      ColorUtils.cssFromColor(HydraColor.mSecondary),
      ColorUtils.cssFromColor(HydraColor.mTertiary),
      ColorUtils.cssFromColor(HydraColor.mError)
    ];
  }
  readonly property color bodyTopColor: HydraColor.blend(HydraColor.mSurfaceContainer,
    HydraColor.mSurfaceContainerHighest, 0.5)
  readonly property color bodyBottomColor: HydraColor.blend(HydraColor.mSurfaceContainer,
    HydraColor.mSurfaceContainerLowest, 0.35)
  readonly property color lineColor: HydraColor.blend(HydraColor.mSurfaceContainer,
    HydraColor.mOnSurfaceVariant, 0.42)
  readonly property color dotColor: HydraColor.blend(HydraColor.mSurfaceContainer,
    HydraColor.mOnSurfaceVariant, 0.62)
  readonly property string bodyTopCanvas: root.rgbaFromCss(ColorUtils.cssFromColor(root.bodyTopColor), 1)
  readonly property string bodyBottomCanvas: root.rgbaFromCss(ColorUtils.cssFromColor(root.bodyBottomColor), 1)
  readonly property string lineCanvas: root.rgbaFromCss(ColorUtils.cssFromColor(root.lineColor), 0.62)
  readonly property string dotCanvas: root.rgbaFromCss(ColorUtils.cssFromColor(root.dotColor), 0.82)

  implicitWidth: Math.round(320 * root.metricScale)
  implicitHeight: Math.round(204 * root.metricScale)
  radius: Math.max(0, Luminous.radius - Style.borderS)
  color: HydraColor.mSurfaceContainerLowest
  border.width: Style.borderS
  border.color: Luminous.outline
  gradient: Gradient {
    GradientStop {
      position: 0
      color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mPrimary, 0.12)
    }
    GradientStop {
      position: 1
      color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mTertiary, 0.10)
    }
  }
  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("panels.umbriel.border-gradient.previewAria")
  Accessible.description: I18n.tr("panels.umbriel.border-gradient.previewBadge")

  onResolvedStopsChanged: borderCanvas.requestPaint()
  onBodyTopCanvasChanged: borderCanvas.requestPaint()
  onBodyBottomCanvasChanged: borderCanvas.requestPaint()
  onLineCanvasChanged: borderCanvas.requestPaint()
  onDotCanvasChanged: borderCanvas.requestPaint()
  onMetricScaleChanged: borderCanvas.requestPaint()
  onDirectionChanged: borderCanvas.requestPaint()
  onBorderWidthChanged: borderCanvas.requestPaint()
  onCornerRadiusChanged: borderCanvas.requestPaint()
  onWidthChanged: borderCanvas.requestPaint()
  onHeightChanged: borderCanvas.requestPaint()
  Component.onCompleted: borderCanvas.requestPaint()

  function rgbaFromParsed(parsed, alphaScale) {
    if (!parsed)
      return "rgba(0, 0, 0, 0)";
    const factor = alphaScale === undefined ? 1 : Math.max(0, Math.min(1, Number(alphaScale)));
    const alpha = Math.max(0, Math.min(1, (parsed.a === undefined ? 255 : parsed.a) / 255 * factor));
    return "rgba(" + String(parsed.r) + ", " + String(parsed.g) + ", " + String(parsed.b) + ", " + alpha.toFixed(3) + ")";
  }

  function rgbaFromCss(value, alphaScale) {
    return root.rgbaFromParsed(ColorUtils.parseHex(String(value === undefined || value === null ? "" : value)), alphaScale);
  }

  function sampleParsedStop(stops, t) {
    const count = stops.length;
    if (count <= 0)
      return null;
    if (count === 1)
      return stops[0];
    const wrapped = ((t % 1) + 1) % 1;
    const scaled = wrapped * count;
    const index = Math.floor(scaled) % count;
    const next = (index + 1) % count;
    const fraction = scaled - Math.floor(scaled);
    const from = stops[index];
    const to = stops[next];
    return {
      r: Math.round(from.r + (to.r - from.r) * fraction),
      g: Math.round(from.g + (to.g - from.g) * fraction),
      b: Math.round(from.b + (to.b - from.b) * fraction),
      a: Math.round(from.a + (to.a - from.a) * fraction)
    };
  }

  function linearGradient(ctx, x0, y0, x1, y1, stops, alphaScale) {
    const gradient = ctx.createLinearGradient(x0, y0, x1, y1);
    if (stops.length === 1) {
      const value = root.rgbaFromParsed(stops[0], alphaScale);
      gradient.addColorStop(0, value);
      gradient.addColorStop(1, value);
      return gradient;
    }
    for (let index = 0; index < stops.length; ++index) {
      gradient.addColorStop(index / (stops.length - 1),
        root.rgbaFromParsed(stops[index], alphaScale));
    }
    return gradient;
  }

  function roundedRectPath(ctx, x, y, width, height, radius) {
    const r = Math.max(0, Math.min(radius, width / 2, height / 2));
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + width - r, y);
    ctx.quadraticCurveTo(x + width, y, x + width, y + r);
    ctx.lineTo(x + width, y + height - r);
    ctx.quadraticCurveTo(x + width, y + height, x + width - r, y + height);
    ctx.lineTo(x + r, y + height);
    ctx.quadraticCurveTo(x, y + height, x, y + height - r);
    ctx.lineTo(x, y + r);
    ctx.quadraticCurveTo(x, y, x + r, y);
    ctx.closePath();
  }

  function roundedRectPoints(x, y, width, height, radius, count) {
    if (width <= 0 || height <= 0)
      return [];
    const r = Math.max(0, Math.min(radius, width / 2, height / 2));
    const straightW = Math.max(0, width - r * 2);
    const straightH = Math.max(0, height - r * 2);
    const arcLength = Math.PI * r / 2;
    const perimeter = straightW * 2 + straightH * 2 + arcLength * 4;
    if (perimeter <= 0)
      return [];
    const total = Math.max(16, Math.min(192, Math.round(count || 128)));
    const left = x + r;
    const right = x + width - r;
    const top = y + r;
    const bottom = y + height - r;
    const points = [];
    function arcPoint(cx, cy, start, distance) {
      const fraction = arcLength > 0 ? Math.max(0, Math.min(1, distance / arcLength)) : 0;
      const angle = start + fraction * Math.PI / 2;
      return { x: cx + Math.cos(angle) * r, y: cy + Math.sin(angle) * r };
    }
    for (let index = 0; index < total; ++index) {
      let distance = perimeter * index / total;
      let point;
      if (distance <= straightW) {
        point = { x: left + distance, y: y };
      } else {
        distance -= straightW;
        if (distance <= arcLength) {
          point = arcPoint(right, top, -Math.PI / 2, distance);
        } else {
          distance -= arcLength;
          if (distance <= straightH) {
            point = { x: x + width, y: top + distance };
          } else {
            distance -= straightH;
            if (distance <= arcLength) {
              point = arcPoint(right, bottom, 0, distance);
            } else {
              distance -= arcLength;
              if (distance <= straightW) {
                point = { x: right - distance, y: y + height };
              } else {
                distance -= straightW;
                if (distance <= arcLength) {
                  point = arcPoint(left, bottom, Math.PI / 2, distance);
                } else {
                  distance -= arcLength;
                  if (distance <= straightH) {
                    point = { x: x, y: bottom - distance };
                  } else {
                    distance -= straightH;
                    point = arcPoint(left, top, Math.PI, distance);
                  }
                }
              }
            }
          }
        }
      }
      points.push(point);
    }
    return points;
  }

  function paintGradient(ctx, canvasWidth, canvasHeight) {
    ctx.clearRect(0, 0, canvasWidth, canvasHeight);
    const width = root.frameWidth;
    const height = root.frameHeight;
    if (width <= 1 || height <= 1)
      return;
    const x = root.frameX;
    const y = root.frameY;
    const radius = root.frameRadius;
    const scale = root.metricScale;
    const parsedStops = [];
    for (const value of root.resolvedStops) {
      const parsed = ColorUtils.parseHex(value);
      if (parsed)
        parsedStops.push(parsed);
    }
    if (parsedStops.length === 0)
      parsedStops.push({ r: 128, g: 160, b: 255, a: 255 });

    root.roundedRectPath(ctx, x, y, width, height, radius);
    const bodyGradient = ctx.createLinearGradient(0, y, 0, y + height);
    bodyGradient.addColorStop(0, root.bodyTopCanvas);
    bodyGradient.addColorStop(1, root.bodyBottomCanvas);
    ctx.fillStyle = bodyGradient;
    ctx.fill();

    const insetX = Math.max(Math.round(14 * scale), Math.round(width * 0.07));
    if (width > Math.round(96 * scale) && height > Math.round(64 * scale)) {
      const dotRadius = Math.max(1.5, Math.round(2.2 * scale));
      const dotY = y + Math.round(height * 0.22);
      ctx.fillStyle = root.dotCanvas;
      for (let index = 0; index < 3; ++index) {
        ctx.beginPath();
        ctx.arc(x + insetX + index * dotRadius * 3.4, dotY, dotRadius, 0, Math.PI * 2);
        ctx.fill();
      }
      const lineWidth = Math.max(Math.round(width - insetX * 2), 0);
      const lineStep = Math.max(Math.round(9 * scale), Math.round(height * 0.14));
      const firstLineY = dotY + Math.round(height * 0.24);
      const ratios = [0.68, 0.9, 0.5];
      ctx.strokeStyle = root.lineCanvas;
      ctx.lineWidth = Math.max(1.5, Math.round(2 * scale));
      ctx.lineCap = "round";
      for (let index = 0; index < ratios.length; ++index) {
        const lineY = firstLineY + index * lineStep;
        if (lineY > y + height - Math.round(height * 0.16))
          break;
        ctx.beginPath();
        ctx.moveTo(x + insetX, lineY);
        ctx.lineTo(x + insetX + lineWidth * ratios[index], lineY);
        ctx.stroke();
      }
      ctx.lineCap = "butt";
    }

    const stroke = root.strokeWidth;
    const inset = stroke / 2;
    const bx = x + inset;
    const by = y + inset;
    const bw = Math.max(0, width - stroke);
    const bh = Math.max(0, height - stroke);
    const br = Math.max(0, radius - inset);
    ctx.lineJoin = "round";

    if (root.direction === "perimeter") {
      const points = root.roundedRectPoints(bx, by, bw, bh, br, 128);
      if (points.length < 2)
        return;
      const centerX = x + width / 2;
      const centerY = y + height / 2;
      const passes = [
        { width: stroke * 3.0, alpha: 0.18 },
        { width: stroke, alpha: 1.0 }
      ];
      ctx.lineCap = "butt";
      for (const pass of passes) {
        ctx.lineWidth = pass.width;
        for (let index = 0; index < points.length; ++index) {
          const first = points[index];
          const second = points[(index + 1) % points.length];
          const midpointX = (first.x + second.x) / 2;
          const midpointY = (first.y + second.y) / 2;
          const t = Math.atan2(midpointY - centerY, midpointX - centerX) / (2 * Math.PI) + 0.5;
          const color = root.sampleParsedStop(parsedStops, t);
          ctx.beginPath();
          ctx.moveTo(first.x, first.y);
          ctx.lineTo(second.x, second.y);
          ctx.strokeStyle = root.rgbaFromParsed(color, pass.alpha);
          ctx.stroke();
        }
      }
      return;
    }

    let x0 = bx;
    let y0 = by;
    let x1 = bx + bw;
    let y1 = by;
    if (root.direction === "vertical") {
      x1 = bx;
      y1 = by + bh;
    } else if (root.direction === "diagonal" && bw > 0 && bh > 0) {
      // Mirror the shader's t = (uv.x + uv.y) / 2 in pixel coordinates:
      // gradient direction (1 / bw, 1 / bh), scaled so opposite corners span 0..1.
      const metric = 1 / (bw * bw) + 1 / (bh * bh);
      const reach = 2 / metric;
      x1 = bx + reach / bw;
      y1 = by + reach / bh;
    }

    root.roundedRectPath(ctx, bx, by, bw, bh, br);
    ctx.lineWidth = stroke * 3.0;
    ctx.strokeStyle = root.linearGradient(ctx, x0, y0, x1, y1, parsedStops, 0.18);
    ctx.stroke();
    root.roundedRectPath(ctx, bx, by, bw, bh, br);
    ctx.lineWidth = stroke;
    ctx.strokeStyle = root.linearGradient(ctx, x0, y0, x1, y1, parsedStops, 1);
    ctx.stroke();
  }

  Canvas {
    id: borderCanvas

    anchors.fill: parent
    antialiasing: true
    renderStrategy: Canvas.Cooperative
    Accessible.ignored: true

    onPaint: root.paintGradient(getContext("2d"), root.width, root.height)
  }

  Rectangle {
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.leftMargin: Style.marginM
    anchors.topMargin: Style.marginS
    width: Math.min(Math.round(300 * Style.uiScaleRatio), Math.max(0, root.width - Style.marginM * 2))
    height: badgeLabel.implicitHeight + Style.marginXS * 2
    radius: Style.radiusS
    color: Qt.alpha(HydraColor.mSurfaceContainerLowest, 0.82)
    border.width: Style.borderS
    border.color: Qt.alpha(Luminous.outline, 0.58)
    Accessible.ignored: true

    NText {
      id: badgeLabel

      anchors.fill: parent
      Accessible.ignored: true
      anchors.leftMargin: Style.marginM
      anchors.rightMargin: Style.marginM
      anchors.topMargin: Style.marginXS
      anchors.bottomMargin: Style.marginXS
      text: I18n.tr("panels.umbriel.border-gradient.previewBadge")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeXXS
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      verticalAlignment: Text.AlignVCenter
    }
  }
}
