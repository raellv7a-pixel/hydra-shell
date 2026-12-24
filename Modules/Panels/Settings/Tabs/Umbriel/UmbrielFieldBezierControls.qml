pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielCurveUtils.js" as Curve

GridLayout {
  id: root

  property var values: [0.25, 0.1, 0.25, 1]
  property var savedValues: null
  property bool showPreview: false
  property bool showHint: true
  property bool editable: true

  signal changed(var values)

  Layout.fillWidth: true
  columns: width >= Math.round(460 * Style.uiScaleRatio) ? 2 : 1
  columnSpacing: Style.marginL
  rowSpacing: Style.marginM

  readonly property var current: Curve.bezierValues(root.values)
  readonly property var saved: Curve.savedBezier(root.savedValues)
  readonly property bool hasSaved: root.saved !== null
  readonly property bool canEdit: root.editable && root.enabled
  property var restoreExpression: null
  property bool differsFromSaved: root.hasSaved && !Curve.sameBezier(root.current, root.saved)
  readonly property string localeDecimal: {
    const point = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
    return point !== "" ? point : ".";
  }
  readonly property string savedValuesText: root.hasSaved
    ? Curve.formatBezierValues(root.saved, root.localeDecimal) : ""
  readonly property string comparisonText: I18n.tr("panels.umbriel.curveEditor.bezierChangedFromSaved", {
    "values": root.savedValuesText
  })

  function update(index, value) {
    if (!root.canEdit)
      return;
    const number = Number(value);
    if (!Number.isFinite(number))
      return;
    const next = Curve.bezierValues(root.values);
    const isX = index === 0 || index === 2;
    const yMin = isX ? Curve.BEZIER_X_MIN : Curve.BEZIER_Y_MIN;
    const yMax = isX ? Curve.BEZIER_X_MAX : Curve.BEZIER_Y_MAX;
    next[index] = Curve.quantize(Curve.clamp(number, yMin, yMax), Curve.BEZIER_DECIMALS);
    root.changed(next);
  }

  function applyPreview(values) {
    if (!root.canEdit)
      return;
    root.changed(Curve.bezierValues(values));
  }

  function restoreSaved() {
    if (!root.canEdit || !root.hasSaved)
      return;
    if (root.restoreExpression)
      root.restoreExpression();
    else
      root.changed(root.saved.slice());
  }

  UmbrielFieldCurveComparison {
    visible: root.differsFromSaved
    Layout.columnSpan: root.columns
    Layout.fillWidth: true
    summary: root.comparisonText
    editable: root.canEdit
    onRestoreRequested: root.restoreSaved()
  }

  Loader {
    id: previewLoader
    Layout.columnSpan: root.columns
    Layout.fillWidth: true
    Layout.preferredHeight: Math.round(112 * Style.uiScaleRatio)
    Layout.maximumHeight: Layout.preferredHeight
    active: root.showPreview
    visible: active
    sourceComponent: Component {
      UmbrielFieldCurvePreview {
        width: previewLoader.width
        height: previewLoader.height
        kind: "bezier"
        values: root.current
        savedValues: root.saved
        editable: root.canEdit
        onEdited: values => root.applyPreview(values)
      }
    }
  }

  NText {
    Layout.columnSpan: root.columns
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.showHint && root.canEdit
    text: I18n.tr("panels.umbriel.curveEditor.dragHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  UmbrielFieldCurveNumber {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint1X")
    description: I18n.tr("studioFields.ui.curveControlPointXDescription")
    from: Curve.BEZIER_X_MIN
    to: Curve.BEZIER_X_MAX
    stepSize: 0.001
    decimals: Curve.BEZIER_DECIMALS
    value: root.current[0]
    savedValue: root.hasSaved ? root.saved[0] : undefined
    editable: root.canEdit
    onEdited: value => root.update(0, value)
  }

  UmbrielFieldCurveNumber {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint1Y")
    description: I18n.tr("studioFields.ui.curveControlPointYDescription")
    from: Curve.BEZIER_Y_MIN
    to: Curve.BEZIER_Y_MAX
    stepSize: 0.001
    decimals: Curve.BEZIER_DECIMALS
    value: root.current[1]
    savedValue: root.hasSaved ? root.saved[1] : undefined
    editable: root.canEdit
    onEdited: value => root.update(1, value)
  }

  UmbrielFieldCurveNumber {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint2X")
    description: I18n.tr("studioFields.ui.curveControlPointXDescription")
    from: Curve.BEZIER_X_MIN
    to: Curve.BEZIER_X_MAX
    stepSize: 0.001
    decimals: Curve.BEZIER_DECIMALS
    value: root.current[2]
    savedValue: root.hasSaved ? root.saved[2] : undefined
    editable: root.canEdit
    onEdited: value => root.update(2, value)
  }

  UmbrielFieldCurveNumber {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint2Y")
    description: I18n.tr("studioFields.ui.curveControlPointYDescription")
    from: Curve.BEZIER_Y_MIN
    to: Curve.BEZIER_Y_MAX
    stepSize: 0.001
    decimals: Curve.BEZIER_DECIMALS
    value: root.current[3]
    savedValue: root.hasSaved ? root.saved[3] : undefined
    editable: root.canEdit
    onEdited: value => root.update(3, value)
  }
}
