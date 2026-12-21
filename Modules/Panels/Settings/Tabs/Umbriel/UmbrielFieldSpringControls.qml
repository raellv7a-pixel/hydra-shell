pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property real damping: 1
  property real stiffness: 900
  property bool showPreview: false

  signal changed(real damping, real stiffness)

  Layout.fillWidth: true
  spacing: Style.marginM

  readonly property real safeDamping: Number.isFinite(Number(damping)) ? Number(damping) : 1
  readonly property real safeStiffness: Number.isFinite(Number(stiffness)) ? Number(stiffness) : 900

  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveSpringDamping")
    description: I18n.tr("studioFields.ui.curveSpringDampingDescription")
    from: 0.01
    to: 5
    stepSize: 0.01
    value: root.safeDamping
    text: Number(value).toFixed(2)
    onMoved: value => root.changed(Number(Number(value).toFixed(2)), root.safeStiffness)
  }
  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveSpringStiffness")
    description: I18n.tr("studioFields.ui.curveSpringStiffnessDescription")
    from: 1
    to: 10000
    stepSize: 1
    value: root.safeStiffness
    text: String(Math.round(value))
    onMoved: value => root.changed(root.safeDamping, Math.round(value))
  }
  UmbrielFieldCurvePreview {
    visible: root.showPreview
    Layout.fillWidth: true
    Layout.preferredHeight: Math.round(96 * Style.uiScaleRatio)
    kind: "spring"
    damping: root.safeDamping
    stiffness: root.safeStiffness
  }
}
