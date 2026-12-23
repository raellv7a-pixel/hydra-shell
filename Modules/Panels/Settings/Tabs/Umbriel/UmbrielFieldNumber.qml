pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielCurveUtils.js" as Curve

ColumnLayout {
  id: root

  property var field
  property string errorText: ""

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var descriptor: field && field.descriptor && typeof field.descriptor === "object" ? field.descriptor : ({})
  readonly property real minValue: descriptor.min !== undefined ? Number(descriptor.min) : 0
  readonly property real maxValue: descriptor.max !== undefined ? Number(descriptor.max) : 100
  readonly property bool isInteger: descriptor.type === "int"
  readonly property real range: Math.max(0.0001, maxValue - minValue)
  readonly property real stepSize: {
    if (isInteger) return 1;
    if (range <= 0.2) return 0.001;
    if (range <= 5) return 0.01;
    if (range <= 100) return 0.1;
    if (range <= 1000) return 1;
    return 10;
  }
  readonly property bool isFraction: {
    const path = String(descriptor.path || "");
    return minValue === 0 && maxValue === 1 &&
      /(^|\.)(dim|opacity|drag_opacity|blur_ignore_alpha|threshold)$/.test(path);
  }
  readonly property string localeDecimal: {
    const point = I18n.locale && I18n.locale.decimalPoint !== undefined ? String(I18n.locale.decimalPoint) : ".";
    return point !== "" ? point : ".";
  }
  readonly property string localeGroup: {
    const separator = I18n.locale && I18n.locale.groupSeparator !== undefined ? String(I18n.locale.groupSeparator) : "";
    return separator !== "" ? separator : (root.localeDecimal === "," ? "." : ",");
  }
  readonly property bool hasNumericValue: {
    if (!root.field || root.field.effectiveValue === undefined || root.field.effectiveValue === null || root.field.effectiveValue === "")
      return false;
    return Number.isFinite(Number(root.field.effectiveValue));
  }
  readonly property real numericValue: root.hasNumericValue ? Number(root.field.effectiveValue) : root.minValue
  readonly property real referenceNumeric: {
    if (!root.field) return NaN;
    const fallbackValue = root.field.fallback;
    const defaultValue = root.descriptor.default;
    const value = fallbackValue !== undefined && fallbackValue !== null && fallbackValue !== ""
      ? fallbackValue
      : defaultValue;
    if (value === undefined || value === null || value === "")
      return NaN;
    return Number.isFinite(Number(value)) ? Number(value) : NaN;
  }
  readonly property bool hasReference: Number.isFinite(root.referenceNumeric)
  readonly property string unitSuffix: {
    if (root.isFraction) return "%";
    const path = String(root.descriptor.path || "");
    if (path.endsWith("_ms")) return "ms";
    if (path.endsWith("_px")) return "px";
    if (path.endsWith("_s")) return "s";
    return "";
  }
  readonly property bool unitSpaced: root.unitSuffix !== "" && !root.isFraction
  readonly property bool canEdit: root.field ? (root.field.editable !== false && !root.field.owned) : true
  readonly property bool stacked: root.width > 0 && root.width < Math.round(340 * Style.uiScaleRatio)
  readonly property string parentStatus: root.field && typeof root.field.statusText === "string" ? root.field.statusText : ""
  readonly property bool hasDefault: root.descriptor.default !== undefined && root.descriptor.default !== null && root.descriptor.default !== ""
  readonly property bool hasFallback: root.field && root.field.fallback !== undefined && root.field.fallback !== null && root.field.fallback !== ""
  readonly property bool showOrigin: root.hasNumericValue && !(root.field && root.field.owned) && root.parentStatus === ""
  readonly property string originLabel: {
    if (!root.field) return "";
    if (root.field.hasValue)
      return I18n.tr("panels.umbriel.inputPeripherals.numberOriginCustom");
    if (root.hasDefault)
      return I18n.tr("panels.umbriel.inputPeripherals.numberOriginDefault");
    if (root.hasFallback)
      return I18n.tr("panels.umbriel.inputPeripherals.numberOriginInherited");
    return I18n.tr("panels.umbriel.inputPeripherals.numberOriginAutomatic");
  }
  readonly property string originGuidance: {
    if (!root.field) return "";
    const referenceText = root.hasReference ? root.formatReadout(root.referenceNumeric) : "";
    if (root.field.hasValue) {
      return root.hasReference
        ? I18n.tr("panels.umbriel.inputPeripherals.numberGuidanceCustom", { "value": referenceText })
        : I18n.tr("panels.umbriel.inputPeripherals.numberGuidanceCustomNoReference");
    }
    if (root.hasDefault && root.hasReference)
      return I18n.tr("panels.umbriel.inputPeripherals.numberGuidanceDefault", { "value": referenceText });
    if (root.hasFallback && root.hasReference)
      return I18n.tr("panels.umbriel.inputPeripherals.numberGuidanceInherited", { "value": referenceText });
    return "";
  }
  readonly property string originText: root.originGuidance !== ""
    ? I18n.tr("panels.umbriel.inputPeripherals.numberOriginSummary", {
        "origin": root.originLabel,
        "guidance": root.originGuidance
      })
    : root.originLabel

  property string syncedText: ""
  readonly property string displayValue: root.hasNumericValue ? root.formatPlain(root.numericValue) : ""
  onDisplayValueChanged: root.syncTypedText()
  onCanEditChanged: {
    if (!root.canEdit)
      root.syncTypedText();
  }

  function localizeDigits(text) {
    return String(text).replace(".", root.localeDecimal);
  }

  function trimFixed(value, maxDecimals) {
    const fixed = Number(value).toFixed(maxDecimals);
    if (fixed.indexOf(".") === -1)
      return fixed;
    return fixed.replace(/0+$/, "").replace(/\.$/, "");
  }

  function rawNumber(value) {
    const number = Number(value);
    if (!Number.isFinite(number))
      return 0;
    return root.isFraction ? Curve.shiftDecimal(number, 2) : number;
  }

  function groupDigits(digits) {
    const text = String(digits);
    if (text.length <= 3 || text.indexOf("e") !== -1 || text.indexOf("E") !== -1)
      return text;
    const separator = root.localeGroup !== "" ? root.localeGroup : ",";
    let result = "";
    let count = 0;
    for (let index = text.length - 1; index >= 0; --index) {
      if (count > 0 && count % 3 === 0)
        result = separator + result;
      result = text.charAt(index) + result;
      ++count;
    }
    return result;
  }

  function formatPlain(value) {
    if (!Number.isFinite(Number(value)))
      return "";
    if (root.isInteger)
      return root.localizeDigits(String(Math.round(Number(value))));
    return root.localizeDigits(String(root.rawNumber(value)));
  }

  function formatGrouped(value) {
    if (!Number.isFinite(Number(value)))
      return "";
    if (root.isInteger)
      return root.groupDigits(String(Math.round(Number(value))));
    const fixed = root.trimFixed(root.rawNumber(value), root.isFraction ? 4 : 9);
    const negative = fixed.charAt(0) === "-";
    const unsigned = negative ? fixed.slice(1) : fixed;
    const parts = unsigned.split(".");
    const body = root.groupDigits(parts[0]) + (parts.length > 1 ? root.localeDecimal + parts[1] : "");
    return (negative ? "-" : "") + body;
  }

  function formatReadout(value) {
    if (!Number.isFinite(Number(value)))
      return "";
    const body = root.formatGrouped(value);
    if (root.unitSuffix === "")
      return body;
    if (root.isFraction)
      return body + root.unitSuffix;
    return body + " " + root.unitSuffix;
  }

  function normalizeNumericText(raw) {
    let text = String(raw === undefined || raw === null ? "" : raw).trim();
    if (text === "")
      return "";
    if (root.isFraction) {
      text = text.replace(/%/g, "").trim();
    } else if (root.unitSuffix !== "") {
      const escaped = root.unitSuffix.toLowerCase().replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      const unitPattern = new RegExp("\\s*" + escaped + "$", "i");
      text = text.replace(unitPattern, "").trim();
    }
    return Curve.normalizeNumberText(text, root.localeDecimal, root.localeGroup);
  }

  function normalizeCommittedValue(value) {
    const number = Number(value);
    if (!Number.isFinite(number))
      return number;
    if (root.isInteger)
      return Math.round(number);
    const cleaned = Number(number.toPrecision(15));
    return Number.isFinite(cleaned) ? cleaned : number;
  }

  function parseTyped(raw) {
    const normalized = root.normalizeNumericText(raw);
    if (normalized === "")
      return { ok: false, reason: "empty" };
    if (!/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(normalized))
      return { ok: false, reason: "invalid" };
    const number = Number(normalized);
    if (!Number.isFinite(number))
      return { ok: false, reason: "invalid" };
    if (root.isInteger && !Number.isInteger(number))
      return { ok: false, reason: "integer" };
    const scaled = root.isFraction ? Curve.shiftDecimal(normalized, -2) : number;
    if (scaled < root.minValue - 1e-9 || scaled > root.maxValue + 1e-9)
      return { ok: false, reason: "range" };
    return { ok: true, value: Curve.clamp(scaled, root.minValue, root.maxValue) };
  }

  function errorMessage(reason) {
    if (reason === "range") {
      return I18n.tr("panels.umbriel.inputPeripherals.numberRangeError", {
        "min": root.formatReadout(root.minValue),
        "max": root.formatReadout(root.maxValue)
      });
    }
    if (reason === "integer")
      return I18n.tr("panels.umbriel.inputPeripherals.numberIntegerError");
    return I18n.tr("panels.umbriel.inputPeripherals.numberInvalid");
  }

  function emitValue(value) {
    if (!root.field)
      return;
    const next = root.normalizeCommittedValue(value);
    if (!Number.isFinite(next))
      return;
    const clamped = Math.min(root.maxValue, Math.max(root.minValue, next));
    if (root.field.hasValue && clamped === root.numericValue)
      return;
    root.field.edited(clamped);
  }

  function firstValue() {
    if (root.hasReference)
      return Math.min(root.maxValue, Math.max(root.minValue, root.referenceNumeric));
    if (root.descriptor.min !== undefined)
      return root.minValue;
    if (root.descriptor.max !== undefined)
      return root.maxValue;
    return 0;
  }

  function syncTypedText() {
    if (typeof numberInput === "undefined" || !numberInput || !numberInput.inputItem)
      return;
    if (root.canEdit && numberInput.inputItem.activeFocus && numberInput.text !== root.syncedText)
      return;
    root.syncedText = root.displayValue;
    if (numberInput.text !== root.syncedText)
      numberInput.text = root.syncedText;
    root.errorText = "";
  }

  function commitTyped() {
    if (!numberInput || !root.field || !root.canEdit)
      return;
    if (numberInput.text === root.syncedText) {
      root.syncTypedText();
      return;
    }
    const parsed = root.parseTyped(numberInput.text);
    if (!parsed.ok) {
      root.errorText = root.errorMessage(parsed.reason);
      return;
    }
    root.errorText = "";
    root.syncedText = numberInput.text;
    if (!root.field.hasValue || parsed.value !== root.numericValue)
      root.field.edited(parsed.value);
    root.syncTypedText();
  }

  Rectangle {
    visible: !root.hasNumericValue
    Layout.fillWidth: true
    implicitHeight: automaticContent.implicitHeight + Style.margin2L
    radius: Luminous.radius
    color: Luminous.surface

    ColumnLayout {
      id: automaticContent
      anchors.fill: parent
      anchors.margins: Style.marginL
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        NIcon {
          icon: "adjustments"
          color: Luminous.accent
          pointSize: Style.fontSizeL
          Layout.alignment: Qt.AlignTop
          Accessible.ignored: true
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            text: I18n.tr("panels.umbriel.inputPeripherals.numberAutomaticTitle")
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NText {
            Layout.fillWidth: true
            text: I18n.tr("panels.umbriel.inputPeripherals.numberAutomaticBody")
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        text: I18n.tr("panels.umbriel.inputPeripherals.numberSetCustom")
        outlined: true
        enabled: root.canEdit
        onClicked: root.emitValue(root.firstValue())
      }
    }
  }

  GridLayout {
    visible: root.hasNumericValue
    Layout.fillWidth: true
    columns: root.stacked ? 1 : 2
    columnSpacing: Style.marginS
    rowSpacing: Style.marginS

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginXS

      NSlider {
        id: slider
        Layout.fillWidth: true
        from: root.minValue
        to: root.maxValue
        stepSize: root.stepSize
        snapAlways: true
        heightRatio: 0.7
        value: Math.min(root.maxValue, Math.max(root.minValue, root.numericValue))
        referenceValue: root.hasReference ? root.referenceNumeric : undefined
        enabled: root.canEdit
        Accessible.name: root.field && root.field.label ? root.field.label : ""
        onMoved: root.emitValue(slider.value)
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.inputPeripherals.numberRangeMin", {
            "value": root.formatReadout(root.minValue)
          })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeXS
          family: Settings.data.ui.fontFixed
          elide: Text.ElideRight
        }

        NText {
          text: I18n.tr("panels.umbriel.inputPeripherals.numberRangeMax", {
            "value": root.formatReadout(root.maxValue)
          })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeXS
          family: Settings.data.ui.fontFixed
          elide: Text.ElideRight
        }
      }
    }

    RowLayout {
      Layout.fillWidth: root.stacked
      Layout.preferredWidth: root.stacked ? -1 : Math.round(148 * Style.uiScaleRatio)
      Layout.alignment: Qt.AlignTop
      spacing: Style.marginXS

      NTextInput {
        id: numberInput
        Layout.fillWidth: true
        showClearButton: false
        horizontalAlignment: Text.AlignRight
        fontFamily: Settings.data.ui.fontFixed
        inputMethodHints: Qt.ImhFormattedNumbersOnly
        readOnly: !root.canEdit
        onEditingFinished: root.commitTyped()
        Component.onCompleted: {
          if (inputItem)
            inputItem.Accessible.name = Qt.binding(function () {
              return root.field && root.field.label ? root.field.label : "";
            });
          root.syncTypedText();
        }
      }

      NText {
        visible: root.unitSuffix !== ""
        text: root.unitSuffix
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeM
        family: Settings.data.ui.fontFixed
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: root.unitSpaced ? Style.marginXXS : 0
        elide: Text.ElideNone
      }
    }
  }

  RowLayout {
    visible: root.hasNumericValue && root.showOrigin && root.originText !== ""
    Layout.fillWidth: true
    spacing: Style.marginS

    NIcon {
      icon: root.field && root.field.hasValue ? "pencil" : "info-circle"
      color: root.field && root.field.hasValue ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.originText
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  RowLayout {
    visible: root.errorText !== ""
    Layout.fillWidth: true
    spacing: Style.marginS

    NIcon {
      icon: "alert-circle"
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.errorText
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }
  }
}
