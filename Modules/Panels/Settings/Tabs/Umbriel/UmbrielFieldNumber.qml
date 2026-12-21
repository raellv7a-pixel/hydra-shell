pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property real minValue: field && field.descriptor.min !== undefined ? Number(field.descriptor.min) : 0
  readonly property real maxValue: field && field.descriptor.max !== undefined ? Number(field.descriptor.max) : 100
  readonly property bool isInteger: field && field.descriptor.type === "int"
  readonly property real range: Math.max(0.0001, maxValue - minValue)
  readonly property real stepSize: {
    if (isInteger) return 1;
    if (range <= 0.2) return 0.001;
    if (range <= 5) return 0.01;
    if (range <= 100) return 0.1;
    if (range <= 1000) return 1;
    return 10;
  }
  readonly property int precision: stepSize < 0.01 ? 3 : (stepSize < 0.1 ? 2 : (stepSize < 1 ? 1 : 0))
  readonly property bool isFraction: {
    const path = field ? String(field.descriptor.path || "") : "";
    return minValue === 0 && maxValue === 1 &&
      /(^|\.)(dim|opacity|drag_opacity|blur_ignore_alpha|threshold)$/.test(path);
  }
  readonly property bool hasNumericValue: field && field.effectiveValue !== undefined && field.effectiveValue !== null
  readonly property real numericValue: {
    if (!root.hasNumericValue) return root.minValue;
    const parsed = Number(field.effectiveValue);
    return Number.isFinite(parsed) ? parsed : root.minValue;
  }
  readonly property string unit: {
    const path = field ? String(field.descriptor.path || "") : "";
    if (path.endsWith("_ms")) return " ms";
    if (path.endsWith("_px")) return " px";
    if (path.endsWith("_s")) return " s";
    return "";
  }

  function displayText(value) {
    const number = Number(value);
    if (root.isFraction) return Math.round(number * 100) + "%";
    if (root.isInteger) return String(Math.round(number)) + root.unit;
    return Number(number).toFixed(root.precision) + root.unit;
  }

  function emitValue(value) {
    if (!root.field) return;
    const rounded = root.isInteger ? Math.round(Number(value)) : Number(Number(value).toFixed(root.precision));
    root.field.edited(rounded);
  }

  function firstValue() {
    if (root.field && root.field.descriptor.min !== undefined) return root.field.descriptor.min;
    if (root.field && root.field.descriptor.max !== undefined) return root.field.descriptor.max;
    return 0;
  }

  RowLayout {
    visible: !root.hasNumericValue
    Layout.fillWidth: true
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioFields.ui.automaticValue")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      text: I18n.tr("studioFields.ui.setCustomValue")
      outlined: true
      onClicked: root.emitValue(root.firstValue())
    }
  }

  RowLayout {
    visible: root.hasNumericValue
    Layout.fillWidth: true
    spacing: Style.marginS

    NSlider {
      Layout.fillWidth: true
      from: root.minValue
      to: root.maxValue
      stepSize: root.stepSize
      snapAlways: true
      heightRatio: 0.7
      value: root.numericValue
      onMoved: root.emitValue(value)
    }

    // A wide integer range has more stops than pixels on the track.
    Loader {
      id: precise
      active: root.hasNumericValue && root.isInteger && root.range >= 500
      visible: active
      Layout.preferredWidth: 100 * Style.uiScaleRatio
      sourceComponent: NTextInput {
        id: exact
        readonly property bool valid: /^-?\d+$/.test(text) && Number(text) >= root.minValue && Number(text) <= root.maxValue
        showClearButton: false
        horizontalAlignment: Text.AlignHCenter
        fontFamily: Settings.data.ui.fontFixed
        inputMethodHints: Qt.ImhFormattedNumbersOnly
        Component.onCompleted: inputItem.Accessible.name = root.field.label
        text: String(root.numericValue)
        onEditingFinished: {
          if (valid && Number(text) !== root.numericValue)
            root.emitValue(Number(text));
          text = Qt.binding(() => String(root.numericValue));
        }
      }
    }

    NText {
      text: precise.active ? root.unit.trim() : root.displayText(root.numericValue)
      visible: text !== ""
      family: Settings.data.ui.fontFixed
      elide: Text.ElideNone
    }
  }

  NText {
    Layout.fillWidth: true
    visible: precise.item !== null && !precise.item.valid
    text: visible ? I18n.tr("studioFields.ui.arrayRangeError", {min: root.minValue, max: root.maxValue}) : ""
    color: HydraColor.mError
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
