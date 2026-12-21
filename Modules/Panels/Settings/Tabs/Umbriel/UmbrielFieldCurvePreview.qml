import QtQuick
import QtQuick.Shapes
import qs.Commons
import "UmbrielFieldAnimation.js" as Animation

Item {
  id: root

  property string kind: "bezier"
  property var values: [0.25, 0.1, 0.25, 1]
  property real damping: 1
  property real stiffness: 100

  implicitWidth: Math.round(180 * Style.uiScaleRatio)
  implicitHeight: Math.round(76 * Style.uiScaleRatio)
  Accessible.ignored: true

  readonly property var samples: kind === "spring"
    ? Animation.springSamples(damping, stiffness)
    : Animation.bezierSamples(values)

  readonly property var polyline: {
    const list = root.samples;
    if (!list || list.length === 0 || width <= 0 || height <= 0) return [];
    let minY = 0;
    let maxY = 1;
    for (const sample of list) {
      if (sample.y < minY) minY = sample.y;
      if (sample.y > maxY) maxY = sample.y;
    }
    const span = Math.max(0.001, maxY - minY);
    const pad = Math.max(4, Math.round(6 * Style.uiScaleRatio));
    const innerW = Math.max(1, width - pad * 2);
    const innerH = Math.max(1, height - pad * 2);
    const points = [];
    for (const sample of list) {
      points.push(Qt.point(
        pad + Math.max(0, Math.min(1, sample.x)) * innerW,
        pad + (1 - (sample.y - minY) / span) * innerH
      ));
    }
    return points;
  }

  Rectangle {
    anchors.fill: parent
    radius: Style.iRadiusS
    color: HydraColor.mSurfaceContainerHigh
  }

  Rectangle {
    x: Math.round(6 * Style.uiScaleRatio)
    y: Math.round(height * 0.5)
    width: Math.max(0, parent.width - Math.round(12 * Style.uiScaleRatio))
    height: Math.max(1, Math.round(Style.borderS))
    color: HydraColor.mOutline
    opacity: 0.35
  }

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    asynchronous: false

    ShapePath {
      strokeColor: HydraColor.mPrimary
      strokeWidth: Math.max(1.5, 2 * Style.uiScaleRatio)
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathPolyline { path: root.polyline }
    }
  }
}
