pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var value
  property bool editable: true
  property bool owned: false
  property string descriptionText: ""

  signal edited(var value)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property bool editableNow: root.editable && !root.owned
  readonly property bool perAxis: root.value !== null && typeof root.value === "object" && !Array.isArray(root.value)
  readonly property real uniformValue: {
    if (typeof root.value === "number" && Number.isFinite(root.value)) return root.value;
    if (root.perAxis && Number.isFinite(Number(root.value.horizontal))) return Number(root.value.horizontal);
    return 1.0;
  }
  readonly property real horizontalValue: root.perAxis && Number.isFinite(Number(root.value.horizontal))
    ? Number(root.value.horizontal) : root.uniformValue
  readonly property real verticalValue: root.perAxis && Number.isFinite(Number(root.value.vertical))
    ? Number(root.value.vertical) : root.uniformValue

  function setUniform(value) {
    root.edited(Number(Number(value).toFixed(1)));
  }

  function setAxis(axis, value) {
    const next = {
      horizontal: root.horizontalValue,
      vertical: root.verticalValue
    };
    next[axis] = Number(Number(value).toFixed(1));
    root.edited(next);
  }

  function setPerAxis(enabled) {
    if (enabled)
      root.edited({ horizontal: root.uniformValue, vertical: root.uniformValue });
    else
      root.edited(root.uniformValue);
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginXXS
      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.input.scrollFactorLabel")
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      NText {
        Layout.fillWidth: true
        text: root.descriptionText !== "" ? root.descriptionText : I18n.tr("studioFields.ui.input.scrollFactorDescription")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NIconButton {
      visible: root.value !== undefined
      Layout.alignment: Qt.AlignTop
      baseSize: Style.baseWidgetSize * 0.8
      icon: "restore"
      tooltipText: I18n.tr("studioFields.ui.useAutomatic")
      enabled: root.editableNow
      onClicked: root.edited(undefined)
    }
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.input.scrollFactorPerAxis")
    description: I18n.tr("studioFields.ui.input.scrollFactorPerAxisDescription")
    checked: root.perAxis
    enabled: root.editableNow
    onToggled: checked => root.setPerAxis(checked)
  }

  NValueSlider {
    visible: !root.perAxis
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.input.scrollFactorUniform")
    description: ""
    from: 0.1
    to: 10
    stepSize: 0.1
    value: root.uniformValue
    text: Number(root.uniformValue).toFixed(1) + "×"
    enabled: root.editableNow
    onMoved: value => root.setUniform(value)
  }

  NValueSlider {
    visible: root.perAxis
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.input.scrollFactorHorizontal")
    description: ""
    from: 0.1
    to: 10
    stepSize: 0.1
    value: root.horizontalValue
    text: Number(root.horizontalValue).toFixed(1) + "×"
    enabled: root.editableNow
    onMoved: value => root.setAxis("horizontal", value)
  }

  NValueSlider {
    visible: root.perAxis
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.input.scrollFactorVertical")
    description: ""
    from: 0.1
    to: 10
    stepSize: 0.1
    value: root.verticalValue
    text: Number(root.verticalValue).toFixed(1) + "×"
    enabled: root.editableNow
    onMoved: value => root.setAxis("vertical", value)
  }

  NText {
    Layout.fillWidth: true
    visible: root.owned
    text: I18n.tr("studioFields.ui.externallyManaged")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.value === undefined && !root.owned
    text: I18n.tr("studioFields.ui.inheritedValue", { "value": "1.0×" })
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
