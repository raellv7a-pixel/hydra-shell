pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import "UmbrielCurveUtils.js" as Curve

ColumnLayout {
  id: root

  property real damping: 1
  property real stiffness: 900
  property var savedDamping: undefined
  property var savedStiffness: undefined
  property bool showPreview: false
  property bool editable: true

  signal changed(real damping, real stiffness)

  Layout.fillWidth: true
  spacing: Style.marginM

  readonly property real safeDamping: Curve.safeNumber(root.damping, 1)
  readonly property real safeStiffness: Curve.safeNumber(root.stiffness, 900)
  readonly property bool hasSaved: Curve.isNumeric(root.savedDamping) && root.savedDamping !== "" &&
    Curve.isNumeric(root.savedStiffness) && root.savedStiffness !== ""
  readonly property real safeSavedDamping: root.hasSaved ? Number(root.savedDamping) : root.safeDamping
  readonly property real safeSavedStiffness: root.hasSaved ? Number(root.savedStiffness) : root.safeStiffness
  readonly property bool canEdit: root.editable && root.enabled
  property var restoreExpression: null
  property bool differsFromSaved: root.hasSaved &&
    (Curve.quantize(root.safeDamping, Curve.SPRING_DAMPING_DECIMALS) !==
      Curve.quantize(root.safeSavedDamping, Curve.SPRING_DAMPING_DECIMALS) ||
     Curve.quantize(root.safeStiffness, Curve.SPRING_STIFFNESS_DECIMALS) !==
      Curve.quantize(root.safeSavedStiffness, Curve.SPRING_STIFFNESS_DECIMALS))
  readonly property string localeDecimal: {
    const point = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
    return point !== "" ? point : ".";
  }
  readonly property string comparisonText: I18n.tr("panels.umbriel.curveEditor.springChangedFromSaved", {
    "damping": Curve.formatFixed(root.safeSavedDamping, Curve.SPRING_DAMPING_DECIMALS, root.localeDecimal),
    "stiffness": Curve.formatFixed(root.safeSavedStiffness, Curve.SPRING_STIFFNESS_DECIMALS, root.localeDecimal)
  })

  function updateDamping(value) {
    if (!root.canEdit)
      return;
    const next = Curve.quantize(Curve.clamp(value, Curve.SPRING_DAMPING_MIN, Curve.SPRING_DAMPING_MAX), Curve.SPRING_DAMPING_DECIMALS);
    if (Math.abs(next - root.safeDamping) < 1e-9)
      return;
    root.changed(next, root.safeStiffness);
  }

  function updateStiffness(value) {
    if (!root.canEdit)
      return;
    const next = Curve.quantize(Curve.clamp(value, Curve.SPRING_STIFFNESS_MIN, Curve.SPRING_STIFFNESS_MAX), Curve.SPRING_STIFFNESS_DECIMALS);
    if (Math.abs(next - root.safeStiffness) < 1e-9)
      return;
    root.changed(root.safeDamping, next);
  }

  function restoreSaved() {
    if (!root.canEdit || !root.hasSaved)
      return;
    if (root.restoreExpression)
      root.restoreExpression();
    else
      root.changed(root.safeSavedDamping, root.safeSavedStiffness);
  }

  UmbrielFieldCurveComparison {
    visible: root.differsFromSaved
    Layout.fillWidth: true
    summary: root.comparisonText
    editable: root.canEdit
    onRestoreRequested: root.restoreSaved()
  }

  Loader {
    id: previewLoader
    Layout.fillWidth: true
    Layout.preferredHeight: Math.round(112 * Style.uiScaleRatio)
    Layout.maximumHeight: Layout.preferredHeight
    active: root.showPreview
    visible: active
    sourceComponent: Component {
      UmbrielFieldCurvePreview {
        width: previewLoader.width
        height: previewLoader.height
        kind: "spring"
        damping: root.safeDamping
        stiffness: root.safeStiffness
        savedDamping: root.hasSaved ? root.safeSavedDamping : undefined
        savedStiffness: root.hasSaved ? root.safeSavedStiffness : undefined
      }
    }
  }

  UmbrielFieldCurveNumber {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveSpringDamping")
    description: I18n.tr("studioFields.ui.curveSpringDampingDescription")
    from: Curve.SPRING_DAMPING_MIN
    to: Curve.SPRING_DAMPING_MAX
    stepSize: 0.01
    decimals: Curve.SPRING_DAMPING_DECIMALS
    value: root.safeDamping
    savedValue: root.hasSaved ? root.safeSavedDamping : undefined
    editable: root.canEdit
    onEdited: value => root.updateDamping(value)
  }

  UmbrielFieldCurveNumber {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveSpringStiffness")
    description: I18n.tr("studioFields.ui.curveSpringStiffnessDescription")
    from: Curve.SPRING_STIFFNESS_MIN
    to: Curve.SPRING_STIFFNESS_MAX
    stepSize: 1
    decimals: Curve.SPRING_STIFFNESS_DECIMALS
    value: root.safeStiffness
    savedValue: root.hasSaved ? root.safeSavedStiffness : undefined
    editable: root.canEdit
    onEdited: value => root.updateStiffness(value)
  }
}
