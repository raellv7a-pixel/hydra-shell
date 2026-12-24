pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielCurveUtils.js" as Curve

ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property real value: 0
  property var savedValue: undefined
  property real from: 0
  property real to: 1
  property real stepSize: 0.01
  property int decimals: 3
  property bool editable: true

  signal edited(real value)

  Layout.fillWidth: true
  spacing: Style.marginXS

  readonly property bool canEdit: root.editable && root.enabled
  readonly property real safeValue: Curve.safeNumber(root.value, root.from)
  readonly property bool hasSaved: Curve.isNumeric(root.savedValue) && root.savedValue !== ""
  readonly property real safeSaved: root.hasSaved ? Number(root.savedValue) : root.safeValue
  readonly property real roundedValue: Curve.quantize(root.safeValue, root.decimals)
  readonly property real roundedSaved: Curve.quantize(root.safeSaved, root.decimals)
  readonly property bool differsFromSaved: root.hasSaved && root.roundedValue !== root.roundedSaved
  readonly property string localeDecimal: {
    const point = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
    return point !== "" ? point : ".";
  }
  readonly property string localeGroup: {
    const separator = I18n.locale && I18n.locale.groupSeparator !== undefined ? String(I18n.locale.groupSeparator) : "";
    return separator !== "" ? separator : (root.localeDecimal === "," ? "." : ",");
  }
  readonly property string displayValue: Curve.formatFixed(root.safeValue, root.decimals, root.localeDecimal)
  readonly property string savedLine: I18n.tr("panels.umbriel.curveEditor.savedReference", {
    "value": Curve.formatFixed(root.roundedSaved, root.decimals, root.localeDecimal),
    "delta": Curve.formatSignedDelta(root.roundedValue - root.roundedSaved, root.decimals, root.localeDecimal)
  })
  readonly property bool stacked: root.width > 0 && root.width < Math.round(250 * Style.uiScaleRatio)
  property string errorText: ""
  property string syncedText: ""

  function syncText() {
    if (typeof valueInput === "undefined" || !valueInput || !valueInput.inputItem)
      return;
    if (root.canEdit && valueInput.inputItem.activeFocus && valueInput.text !== root.syncedText)
      return;
    root.errorText = "";
    root.syncedText = root.displayValue;
    if (valueInput.text !== root.syncedText)
      valueInput.text = root.syncedText;
  }

  function parseInput(raw) {
    const normalized = Curve.normalizeNumberText(raw, root.localeDecimal, root.localeGroup);
    if (normalized === "")
      return { ok: false, reason: "invalid" };
    if (!/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$/.test(normalized))
      return { ok: false, reason: "invalid" };
    const number = Number(normalized);
    if (!Number.isFinite(number))
      return { ok: false, reason: "invalid" };
    if (root.decimals <= 0 && !Number.isInteger(number))
      return { ok: false, reason: "integer" };
    const tolerance = Math.pow(10, -Math.max(0, root.decimals)) / 2 + 1e-9;
    if (number < root.from - tolerance || number > root.to + tolerance)
      return { ok: false, reason: "range" };
    return { ok: true, value: Curve.quantize(Curve.clamp(number, root.from, root.to), root.decimals) };
  }

  function errorMessage(reason) {
    if (reason === "range") {
      return I18n.tr("panels.umbriel.curveEditor.numberRange", {
        "min": Curve.formatFixed(root.from, root.decimals, root.localeDecimal),
        "max": Curve.formatFixed(root.to, root.decimals, root.localeDecimal)
      });
    }
    if (reason === "integer")
      return I18n.tr("panels.umbriel.curveEditor.numberInteger");
    return I18n.tr("panels.umbriel.curveEditor.numberInvalid");
  }

  function commitText() {
    if (!root.canEdit) {
      root.errorText = "";
      root.syncText();
      return;
    }
    if (typeof valueInput === "undefined" || !valueInput)
      return;
    if (valueInput.text === root.syncedText) {
      root.syncText();
      return;
    }
    const parsed = root.parseInput(valueInput.text);
    if (!parsed.ok) {
      root.errorText = root.errorMessage(parsed.reason);
      return;
    }
    root.errorText = "";
    const changed = Math.abs(parsed.value - root.safeValue) > 1e-9;
    root.syncedText = valueInput.text;
    if (changed)
      root.edited(parsed.value);
    root.syncText();
  }

  function commitSlider(raw) {
    if (!root.canEdit)
      return;
    const value = Curve.quantize(Curve.clamp(Number(raw), root.from, root.to), root.decimals);
    root.syncedText = valueInput.text;
    if (Math.abs(value - root.safeValue) > 1e-9)
      root.edited(value);
    root.syncText();
  }

  onDisplayValueChanged: root.syncText()
  onCanEditChanged: {
    if (!root.canEdit) {
      root.errorText = "";
      root.syncText();
    }
  }
  Component.onCompleted: root.syncText()

  NLabel {
    Layout.fillWidth: true
    label: root.label
    description: root.description
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.stacked ? 1 : 2
    columnSpacing: Style.marginS
    rowSpacing: Style.marginXS

    NSlider {
      id: inputSlider
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.alignment: Qt.AlignVCenter
      from: root.from
      to: root.to
      stepSize: root.stepSize
      snapAlways: true
      value: Curve.clamp(root.safeValue, root.from, root.to)
      enabled: root.canEdit
      luminous: Luminous.inSettings(root)
      Accessible.name: root.label
      Accessible.description: root.description
      onMoved: root.commitSlider(inputSlider.value)
    }

    NTextInput {
      id: valueInput
      Layout.fillWidth: root.stacked
      Layout.preferredWidth: root.stacked ? -1 : Math.round(92 * Style.uiScaleRatio)
      Layout.minimumWidth: root.stacked ? 0 : Math.round(78 * Style.uiScaleRatio)
      Layout.alignment: Qt.AlignVCenter
      label: ""
      description: ""
      showClearButton: false
      readOnly: !root.canEdit
      horizontalAlignment: Text.AlignRight
      fontFamily: Settings.data.ui.fontFixed
      inputMethodHints: Qt.ImhFormattedNumbersOnly
      minimumInputWidth: 0
      onEditingFinished: root.commitText()
      Component.onCompleted: {
        if (inputItem) {
          inputItem.Accessible.name = Qt.binding(function() {
            return root.label;
          });
          inputItem.Accessible.description = Qt.binding(function() {
            return root.description;
          });
        }
        root.syncText();
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.differsFromSaved
    text: root.savedLine
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    family: Settings.data.ui.fontFixed
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.errorText !== ""
    text: root.errorText
    color: HydraColor.mError
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }
}
