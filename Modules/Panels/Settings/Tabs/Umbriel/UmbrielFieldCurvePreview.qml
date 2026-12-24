pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.Commons
import "UmbrielMotion.js" as Motion
import "UmbrielCurveUtils.js" as Curve

Item {
  id: root

  property string kind: "bezier"
  property var values: [0.25, 0.1, 0.25, 1]
  property real damping: 1
  property real stiffness: 100
  property var savedValues: null
  property var savedDamping: undefined
  property var savedStiffness: undefined
  property bool editable: false

  signal edited(var values)

  // Active pointer drag state. Pointer deltas use the vertical scale captured
  // when the drag starts, so an auto-fitting viewport around an extreme handle
  // cannot feed back into the drag.
  property int dragIndex: -1
  property var dragValues: null
  property var dragBaseValues: null
  property var dragLastValues: null
  property real dragStartX: 0
  property real dragStartY: 0
  property real dragViewMinY: 0
  property real dragViewMaxY: 1

  implicitWidth: Math.round(180 * Style.uiScaleRatio)
  implicitHeight: Math.round(96 * Style.uiScaleRatio)

  readonly property bool isBezier: root.kind !== "spring"
  readonly property bool interactive: root.editable && root.enabled && root.isBezier
  readonly property string localeDecimal: {
    const point = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
    return point !== "" ? point : ".";
  }
  readonly property var currentBezier: Curve.bezierValues(root.values)
  readonly property var savedBezier: Curve.savedBezier(root.savedValues)
  readonly property real safeDamping: Curve.safeNumber(root.damping, 1)
  readonly property real safeStiffness: Curve.safeNumber(root.stiffness, 100)
  readonly property var savedSpring: Curve.savedSpring(root.savedDamping, root.savedStiffness)
  readonly property var activeBezier: root.dragIndex >= 0 && Array.isArray(root.dragValues)
    ? root.dragValues : root.currentBezier

  readonly property var currentSamples: root.isBezier
    ? Motion.bezierSamples(root.activeBezier, 40)
    : Motion.springSamples(root.safeDamping, root.safeStiffness, 40)
  readonly property var savedSamples: {
    if (root.isBezier)
      return root.savedBezier ? Motion.bezierSamples(root.savedBezier, 40) : [];
    return root.savedSpring
      ? Motion.springSamples(root.savedSpring.damping, root.savedSpring.stiffness, 40)
      : [];
  }
  readonly property bool differsFromSaved: {
    if (root.isBezier)
      return root.savedBezier !== null && !Curve.sameBezier(root.activeBezier, root.savedBezier);
    if (root.savedSpring === null)
      return false;
    return !Curve.sameSpring({ damping: root.safeDamping, stiffness: root.safeStiffness }, root.savedSpring);
  }

  readonly property real plotPad: Math.max(
    Math.ceil((Math.max(26, Math.round(28 * Style.uiScaleRatio)) + 4) / 2),
    Math.round(16 * Style.uiScaleRatio)
  )
  readonly property real plotWidth: Math.max(1, root.width - root.plotPad * 2)
  readonly property real plotHeight: Math.max(1, root.height - root.plotPad * 2)

  readonly property var viewDomain: root.computeDomain()
  readonly property real viewMinY: root.viewDomain.min
  readonly property real viewMaxY: root.viewDomain.max
  readonly property var currentPolyline: root.polylineFor(root.currentSamples)
  readonly property var savedPolyline: root.differsFromSaved ? root.polylineFor(root.savedSamples) : []
  readonly property real handle1X: root.mapX(root.activeBezier[0])
  readonly property real handle1Y: root.mapY(root.activeBezier[1])
  readonly property real handle2X: root.mapX(root.activeBezier[2])
  readonly property real handle2Y: root.mapY(root.activeBezier[3])
  readonly property string handleDescription: I18n.tr("panels.umbriel.curveEditor.handleDescription")

  Accessible.role: Accessible.Grouping
  Accessible.name: root.isBezier
    ? I18n.tr("panels.umbriel.curveEditor.bezierPreview")
    : I18n.tr("panels.umbriel.curveEditor.springPreview")
  Accessible.ignored: !root.editable

  onEditableChanged: {
    if (!root.editable && root.dragIndex >= 0)
      root.endDrag(root.dragIndex);
  }
  onEnabledChanged: {
    if (!root.enabled && root.dragIndex >= 0)
      root.endDrag(root.dragIndex);
  }
  onVisibleChanged: {
    if (!root.visible && root.dragIndex >= 0)
      root.endDrag(root.dragIndex);
  }

  function computeDomain() {
    if (root.isBezier) {
      let min = -0.5;
      let max = 1.75;
      const points = [root.activeBezier[1], root.activeBezier[3]];
      if (root.savedBezier)
        points.push(root.savedBezier[1], root.savedBezier[3]);
      for (const value of points) {
        min = Math.min(min, value - 0.15);
        max = Math.max(max, value + 0.15);
      }
      return { min: min, max: max };
    }
    let min = 0;
    let max = 1;
    for (const samples of [root.currentSamples, root.savedSamples]) {
      if (!samples) continue;
      for (const sample of samples) {
        if (sample.y < min) min = sample.y;
        if (sample.y > max) max = sample.y;
      }
    }
    const pad = Math.max(0.08, (max - min) * 0.08);
    return { min: min - pad, max: max + pad };
  }

  function mapX(value) {
    return Curve.clamp(value, 0, 1) * root.plotWidth;
  }

  function mapY(value) {
    const span = Math.max(0.0001, root.viewMaxY - root.viewMinY);
    return (root.viewMaxY - Number(value)) / span * root.plotHeight;
  }

  function polylineFor(list) {
    if (!list || list.length === 0 || root.plotWidth <= 0 || root.plotHeight <= 0)
      return [];
    const points = [];
    for (const sample of list)
      points.push(Qt.point(root.mapX(sample.x), root.mapY(sample.y)));
    return points;
  }

  function handleName(index) {
    const coords = root.activeBezier;
    return I18n.tr("panels.umbriel.curveEditor.handleName", {
      "index": String(index + 1),
      "x": Curve.formatFixed(coords[index * 2], Curve.BEZIER_DECIMALS, root.localeDecimal),
      "y": Curve.formatFixed(coords[index * 2 + 1], Curve.BEZIER_DECIMALS, root.localeDecimal)
    });
  }

  function beginDrag(index, plotX, plotY) {
    if (!root.interactive || (index !== 0 && index !== 1))
      return;
    const base = root.currentBezier.slice();
    root.dragViewMinY = root.viewDomain.min;
    root.dragViewMaxY = root.viewDomain.max;
    root.dragBaseValues = base;
    root.dragValues = base.slice();
    root.dragLastValues = base.slice();
    root.dragStartX = Number(plotX) || 0;
    root.dragStartY = Number(plotY) || 0;
    root.dragIndex = index;
  }

  function updateDrag(index, plotX, plotY) {
    if (root.dragIndex !== index || !root.dragBaseValues)
      return;
    const next = root.dragBaseValues.slice();
    const spanX = Math.max(1, root.plotWidth);
    const spanY = Math.max(0.0001, root.dragViewMaxY - root.dragViewMinY);
    const dx = (Number(plotX) - root.dragStartX) / spanX;
    const dy = -(Number(plotY) - root.dragStartY) / Math.max(1, root.plotHeight) * spanY;
    const xIndex = index * 2;
    const yIndex = xIndex + 1;
    const yMin = Curve.BEZIER_Y_MIN;
    const yMax = Curve.BEZIER_Y_MAX;
    next[xIndex] = Curve.quantize(Curve.clamp(next[xIndex] + dx, Curve.BEZIER_X_MIN, Curve.BEZIER_X_MAX), Curve.BEZIER_DECIMALS);
    next[yIndex] = Curve.quantize(Curve.clamp(next[yIndex] + dy, yMin, yMax), Curve.BEZIER_DECIMALS);
    if (Curve.sameBezier(next, root.dragLastValues))
      return;
    root.dragValues = next;
    root.dragLastValues = next.slice();
    root.edited(next.slice());
  }

  function endDrag(index) {
    if (root.dragIndex !== index)
      return;
    root.dragIndex = -1;
    root.dragValues = null;
    root.dragBaseValues = null;
    root.dragLastValues = null;
  }

  function nudgeHandle(index, dx, dy, fine) {
    if (!root.interactive || (index !== 0 && index !== 1))
      return;
    const step = fine ? 0.001 : 0.01;
    const next = root.currentBezier.slice();
    const xIndex = index * 2;
    const yIndex = xIndex + 1;
    const xValue = Curve.quantize(Curve.clamp(next[xIndex] + dx * step, Curve.BEZIER_X_MIN, Curve.BEZIER_X_MAX), Curve.BEZIER_DECIMALS);
    const yValue = Curve.quantize(Curve.clamp(next[yIndex] + dy * step, Curve.BEZIER_Y_MIN, Curve.BEZIER_Y_MAX), Curve.BEZIER_DECIMALS);
    if (xValue === Curve.quantize(next[xIndex], Curve.BEZIER_DECIMALS) &&
        yValue === Curve.quantize(next[yIndex], Curve.BEZIER_DECIMALS))
      return;
    next[xIndex] = xValue;
    next[yIndex] = yValue;
    root.edited(next.slice());
  }

  Rectangle {
    anchors.fill: parent
    radius: Math.min(Luminous.radius, Math.round(Math.min(root.width, root.height) / 2))
    color: Luminous.surface
  }

  Item {
    id: plotArea
    x: root.plotPad
    y: root.plotPad
    width: root.plotWidth
    height: root.plotHeight

    Repeater {
      model: [0.25, 0.5, 0.75]
      delegate: Rectangle {
        required property var modelData
        x: Math.round(modelData * plotArea.width)
        y: 0
        width: Math.max(1, Math.round(Style.borderS))
        height: plotArea.height
        color: Qt.alpha(HydraColor.mOutline, 0.10)
      }
    }

    Rectangle {
      x: 0
      y: Math.round(root.mapY(0))
      width: plotArea.width
      height: Math.max(1, Math.round(Style.borderS))
      color: Qt.alpha(HydraColor.mOutline, 0.26)
    }

    Rectangle {
      x: 0
      y: Math.round(root.mapY(1))
      width: plotArea.width
      height: Math.max(1, Math.round(Style.borderS))
      color: Qt.alpha(HydraColor.mOutline, 0.26)
    }

    Shape {
      anchors.fill: parent
      visible: root.differsFromSaved
      preferredRendererType: Shape.CurveRenderer
      asynchronous: false

      ShapePath {
        strokeColor: Qt.alpha(Luminous.echo, 0.85)
        strokeWidth: Math.max(1.5, Math.round(1.5 * Style.uiScaleRatio))
        fillColor: "transparent"
        strokeStyle: ShapePath.DashLine
        dashPattern: [4, 3]
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        PathPolyline { path: root.savedPolyline }
      }
    }

    Rectangle {
      visible: root.isBezier
      width: Math.max(4, Math.round(5 * Style.uiScaleRatio))
      height: width
      radius: width / 2
      x: Math.round(root.mapX(0) - width / 2)
      y: Math.round(root.mapY(0) - height / 2)
      color: HydraColor.mOnSurfaceVariant
      opacity: 0.7
    }

    Rectangle {
      visible: root.isBezier
      width: Math.max(4, Math.round(5 * Style.uiScaleRatio))
      height: width
      radius: width / 2
      x: Math.round(root.mapX(1) - width / 2)
      y: Math.round(root.mapY(1) - height / 2)
      color: HydraColor.mOnSurfaceVariant
      opacity: 0.7
    }

    Shape {
      anchors.fill: parent
      visible: root.isBezier
      preferredRendererType: Shape.CurveRenderer
      asynchronous: false

      ShapePath {
        strokeColor: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.55)
        strokeWidth: Math.max(1, Math.round(1.25 * Style.uiScaleRatio))
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        PathMove { x: root.mapX(0); y: root.mapY(0) }
        PathLine { x: root.handle1X; y: root.handle1Y }
      }

      ShapePath {
        strokeColor: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.55)
        strokeWidth: Math.max(1, Math.round(1.25 * Style.uiScaleRatio))
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        PathMove { x: root.mapX(1); y: root.mapY(1) }
        PathLine { x: root.handle2X; y: root.handle2Y }
      }
    }

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      asynchronous: false

      ShapePath {
        strokeColor: HydraColor.mPrimary
        strokeWidth: Math.max(2, Math.round(2 * Style.uiScaleRatio))
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        PathPolyline { path: root.currentPolyline }
      }
    }

    UmbrielFieldCurveHandle {
      visible: root.isBezier
      handleIndex: 0
      centerX: root.handle1X
      centerY: root.handle1Y
      handleColor: HydraColor.mPrimary
      editable: root.interactive
      dragging: root.dragIndex === 0
      plotItem: plotArea
      accessibleName: root.handleName(0)
      accessibleDescription: root.handleDescription
      onDragStarted: (index, plotX, plotY) => root.beginDrag(index, plotX, plotY)
      onDragMoved: (index, plotX, plotY) => root.updateDrag(index, plotX, plotY)
      onDragFinished: index => root.endDrag(index)
      onNudged: (index, dx, dy, fine) => root.nudgeHandle(index, dx, dy, fine)
    }

    UmbrielFieldCurveHandle {
      visible: root.isBezier
      handleIndex: 1
      centerX: root.handle2X
      centerY: root.handle2Y
      handleColor: HydraColor.mTertiary
      editable: root.interactive
      dragging: root.dragIndex === 1
      plotItem: plotArea
      accessibleName: root.handleName(1)
      accessibleDescription: root.handleDescription
      onDragStarted: (index, plotX, plotY) => root.beginDrag(index, plotX, plotY)
      onDragMoved: (index, plotX, plotY) => root.updateDrag(index, plotX, plotY)
      onDragFinished: index => root.endDrag(index)
      onNudged: (index, dx, dy, fine) => root.nudgeHandle(index, dx, dy, fine)
    }
  }
}
