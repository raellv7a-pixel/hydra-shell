pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielColorUtils.js" as ColorUtils

ColumnLayout {
  id: root

  property var field
  property var originalValue
  property bool pickerChanged: false
  property string hexError: ""

  Layout.fillWidth: true
  spacing: Style.marginXS

  readonly property string cssValue: {
    if (!root.field)
      return "#000000ff";
    const normalized = ColorUtils.normalizeCss(root.field.effectiveValue);
    return normalized === "" ? "#000000ff" : normalized;
  }
  readonly property color swatchColor: ColorUtils.qmlColorFromCss(root.cssValue)
  readonly property string displayHex: ColorUtils.displayHex(root.cssValue)

  function emitCss(css) {
    if (!root.field || !root.enabled)
      return;
    root.field.edited(css);
  }

  function syncHexInput() {
    if (typeof hexInput === "undefined" || !hexInput || !hexInput.inputItem)
      return;
    if (!hexInput.inputItem.activeFocus)
      hexInput.text = root.displayHex;
  }

  function commitHex() {
    if (!root.field)
      return false;
    const parsed = ColorUtils.parseHex(hexInput.text);
    if (!parsed) {
      root.hexError = I18n.tr("panels.umbriel.border-colors.hexInvalid");
      return false;
    }
    root.hexError = "";
    const css = ColorUtils.formatCss(parsed);
    hexInput.text = ColorUtils.displayHex(css);
    if (css !== root.cssValue)
      root.emitCss(css);
    return true;
  }

  function openPicker() {
    if (!root.field || !root.enabled)
      return;
    root.originalValue = root.field.hasValue ? root.field.effectiveValue : undefined;
    hexInput.text = root.displayHex;
    root.pickerChanged = false;
    root.hexError = "";
    picker.selectedColor = ColorUtils.qmlColorFromCss(root.cssValue);
    picker.open();
  }

  function handlePickerEdited(color) {
    const css = ColorUtils.cssFromColor(color);
    if (css === root.cssValue)
      return;
    root.pickerChanged = true;
    root.emitCss(css);
  }

  function handlePickerCanceled() {
    if (root.pickerChanged && root.field)
      root.field.edited(root.originalValue);
    root.pickerChanged = false;
    root.hexError = "";
    hexInput.text = root.displayHex;
  }

  Component.onCompleted: root.syncHexInput()
  onDisplayHexChanged: {
    root.hexError = "";
    root.syncHexInput();
  }
  onFieldChanged: {
    root.hexError = "";
    root.syncHexInput();
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    Rectangle {
      id: swatchButton

      Layout.preferredWidth: Math.round(38 * Style.uiScaleRatio)
      Layout.preferredHeight: Layout.preferredWidth
      Layout.alignment: Qt.AlignVCenter
      color: "transparent"
      activeFocusOnTab: true
      enabled: root.enabled
      Accessible.role: Accessible.Button
      Accessible.name: I18n.tr("panels.umbriel.border-colors.openPicker") + " · " + root.displayHex
      Accessible.description: root.field && root.field.label ? root.field.label : ""
      Accessible.onPressAction: root.openPicker()

      Keys.onReturnPressed: root.openPicker()
      Keys.onEnterPressed: root.openPicker()
      Keys.onSpacePressed: root.openPicker()

      UmbrielColorSwatch {
        anchors.fill: parent
        swatchColor: root.swatchColor
        swatchRadius: Style.iRadiusM
        borderColor: swatchButton.activeFocus ? HydraColor.mPrimary : HydraColor.mOutline
        borderWidth: swatchButton.activeFocus ? Style.borderM : Style.borderS
      }

      MouseArea {
        anchors.fill: parent
        enabled: swatchButton.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          swatchButton.forceActiveFocus();
          root.openPicker();
        }
      }
    }

    NTextInput {
      id: hexInput

      Layout.fillWidth: true
      Layout.minimumWidth: Math.round(96 * Style.uiScaleRatio)
      label: ""
      description: ""
      fontFamily: Settings.data.ui.fontFixed
      showClearButton: false
      inputMethodHints: Qt.ImhNone
      placeholderText: I18n.tr("panels.umbriel.border-colors.hexPlaceholder")
      Accessible.name: I18n.tr("panels.umbriel.border-colors.hexLabel")
      Component.onCompleted: inputItem.Accessible.name = I18n.tr("panels.umbriel.border-colors.hexLabel")
      onEditingFinished: root.commitHex()
      onAccepted: root.commitHex()
    }

    NIconButton {
      icon: "color-picker"
      tooltipText: I18n.tr("panels.umbriel.border-colors.openPicker")
      Layout.alignment: Qt.AlignVCenter
      enabled: root.enabled
      onClicked: root.openPicker()
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.hexError !== ""
    text: root.hexError
    color: HydraColor.mError
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }

  UmbrielColorPicker {
    id: picker
    onColorEdited: color => root.handlePickerEdited(color)
    onColorCanceled: root.handlePickerCanceled()
  }
}
