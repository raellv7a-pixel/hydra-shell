pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

GridLayout {
  id: root

  property var values: [0.25, 0.1, 0.25, 1]
  property bool showPreview: false

  signal changed(var values)

  Layout.fillWidth: true
  columns: width >= Math.round(460 * Style.uiScaleRatio) ? 2 : 1
  columnSpacing: Style.marginL
  rowSpacing: Style.marginM

  readonly property var current: {
    const list = Array.isArray(values) && values.length === 4 ? values : [0.25, 0.1, 0.25, 1];
    return list.map((value, index) => Number.isFinite(Number(value)) ? Number(value) : [0.25, 0.1, 0.25, 1][index]);
  }

  function update(index, value) {
    const next = root.current.slice();
    next[index] = Number(Number(value).toFixed(3));
    root.values = next;
    root.changed(next);
  }

  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint1X")
    description: I18n.tr("studioFields.ui.curveControlPointXDescription")
    from: 0
    to: 1
    stepSize: 0.01
    value: root.current[0]
    text: Number(value).toFixed(2)
    onMoved: value => root.update(0, value)
  }
  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint1Y")
    description: I18n.tr("studioFields.ui.curveControlPointYDescription")
    from: -2
    to: 3
    stepSize: 0.01
    value: root.current[1]
    text: Number(value).toFixed(2)
    onMoved: value => root.update(1, value)
  }
  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint2X")
    description: I18n.tr("studioFields.ui.curveControlPointXDescription")
    from: 0
    to: 1
    stepSize: 0.01
    value: root.current[2]
    text: Number(value).toFixed(2)
    onMoved: value => root.update(2, value)
  }
  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.curveControlPoint2Y")
    description: I18n.tr("studioFields.ui.curveControlPointYDescription")
    from: -2
    to: 3
    stepSize: 0.01
    value: root.current[3]
    text: Number(value).toFixed(2)
    onMoved: value => root.update(3, value)
  }

  UmbrielFieldCurvePreview {
    visible: root.showPreview
    Layout.columnSpan: root.columns
    Layout.fillWidth: true
    Layout.preferredHeight: Math.round(96 * Style.uiScaleRatio)
    Layout.maximumHeight: Layout.preferredHeight
    kind: "bezier"
    values: root.current
  }
}
