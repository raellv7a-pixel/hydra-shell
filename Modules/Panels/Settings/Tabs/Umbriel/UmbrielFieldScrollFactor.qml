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

  readonly property real minMultiplier: 0.1
  readonly property real maxMultiplier: 10.0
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
  readonly property string localeDecimal: {
    const point = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
    return point !== "" ? point : ".";
  }
  readonly property string originText: root.value === undefined
    ? I18n.tr("panels.umbriel.inputPeripherals.scrollFactorInherited", {
        "value": root.formatMultiplier(1.0)
      })
    : I18n.tr("panels.umbriel.inputPeripherals.scrollFactorCustom")

  function formatMultiplier(value) {
    const number = Number(value);
    if (!Number.isFinite(number))
      return "";
    let fixed = number.toFixed(2).replace(/0+$/, "").replace(/\.$/, "");
    if (fixed.indexOf(".") === -1)
      fixed += ".0";
    return fixed.replace(".", root.localeDecimal) + "×";
  }

  function clampMultiplier(value) {
    const number = Number(value);
    if (!Number.isFinite(number))
      return 1.0;
    return Number(Math.min(root.maxMultiplier, Math.max(root.minMultiplier, number)).toFixed(1));
  }

  function setUniform(value) {
    root.edited(root.clampMultiplier(value));
  }

  function setAxis(axis, value) {
    const next = {
      horizontal: root.horizontalValue,
      vertical: root.verticalValue
    };
    next[axis] = root.clampMultiplier(value);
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

  UmbrielGeneralNote {
    Layout.fillWidth: true
    icon: "info-circle"
    text: I18n.tr("panels.umbriel.inputPeripherals.scrollFactorGuidance")
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.inputPeripherals.scrollFactorRange", {
      "min": root.formatMultiplier(root.minMultiplier),
      "max": root.formatMultiplier(root.maxMultiplier)
    })
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    family: Settings.data.ui.fontFixed
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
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
    from: root.minMultiplier
    to: root.maxMultiplier
    stepSize: 0.1
    value: root.uniformValue
    text: root.formatMultiplier(root.uniformValue)
    enabled: root.editableNow
    onMoved: value => root.setUniform(value)
  }

  NValueSlider {
    visible: root.perAxis
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.input.scrollFactorHorizontal")
    description: ""
    from: root.minMultiplier
    to: root.maxMultiplier
    stepSize: 0.1
    value: root.horizontalValue
    text: root.formatMultiplier(root.horizontalValue)
    enabled: root.editableNow
    onMoved: value => root.setAxis("horizontal", value)
  }

  NValueSlider {
    visible: root.perAxis
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.input.scrollFactorVertical")
    description: ""
    from: root.minMultiplier
    to: root.maxMultiplier
    stepSize: 0.1
    value: root.verticalValue
    text: root.formatMultiplier(root.verticalValue)
    enabled: root.editableNow
    onMoved: value => root.setAxis("vertical", value)
  }

  UmbrielGeneralNote {
    Layout.fillWidth: true
    icon: root.value === undefined ? "link" : "pencil"
    text: root.owned ? "" : root.originText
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
}
