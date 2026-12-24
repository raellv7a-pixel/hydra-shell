import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielColorUtils.js" as ColorUtils

// Modal color picker with live alpha editing for Umbriel color fields. It
// previews changes immediately; Cancel restores the color captured on open.
Popup {
  id: root

  property color selectedColor: "#000000ff"
  property color originalColor: "#000000ff"
  property real hue: 0
  property real saturation: 0
  property real brightness: 1
  property real alpha: 1
  property bool accepted: false
  property string hexError: ""
  readonly property var themePalette: [
    { name: I18n.tr("panels.umbriel.border-colors.paletteAccentPrimary"), color: HydraColor.mPrimary },
    { name: I18n.tr("panels.umbriel.border-colors.paletteAccentSecondary"), color: HydraColor.mSecondary },
    { name: I18n.tr("panels.umbriel.border-colors.paletteWarning"), color: HydraColor.mTertiary },
    { name: I18n.tr("panels.umbriel.border-colors.paletteError"), color: HydraColor.mError },
    { name: "mSurface", color: HydraColor.mSurface },
    { name: "mSurfaceVariant", color: HydraColor.mSurfaceVariant },
    { name: "mOutline", color: HydraColor.mOutline }
  ]

  signal colorEdited(color color)
  signal colorCanceled(color color)

  function syncHsvFromColor(color, preserveHue) {
    const parsed = ColorUtils.fromQmlColor(color);
    const hsv = ColorUtils.rgbToHsv(parsed.r, parsed.g, parsed.b);
    if (!preserveHue || (hsv.s > 0.0001 && hsv.v > 0.0001))
      root.hue = hsv.h;
    root.saturation = hsv.s;
    root.brightness = hsv.v;
    root.alpha = parsed.a / 255;
    root.syncHexInput();
  }

  function currentColor() {
    const rgb = ColorUtils.hsvToRgb(root.hue, root.saturation, root.brightness);
    return Qt.rgba(rgb.r / 255, rgb.g / 255, rgb.b / 255, root.alpha);
  }

  function syncHexInput() {
    if (typeof hexInput === "undefined" || !hexInput)
      return;
    if (!hexInput.inputItem.activeFocus)
      hexInput.text = ColorUtils.displayHex(ColorUtils.cssFromColor(root.currentColor()));
  }

  function applyHsv() {
    const color = root.currentColor();
    root.selectedColor = color;
    root.syncHexInput();
    root.colorEdited(color);
  }

  function applyRgb(parsed) {
    const hsv = ColorUtils.rgbToHsv(parsed.r, parsed.g, parsed.b);
    if (hsv.s > 0.0001 && hsv.v > 0.0001)
      root.hue = hsv.h;
    root.saturation = hsv.s;
    root.brightness = hsv.v;
    root.alpha = parsed.a / 255;
    root.hexError = "";
    root.applyHsv();
  }

  function applyHexText(forceCanonical) {
    const parsed = ColorUtils.parseHex(hexInput.text);
    if (!parsed) {
      root.hexError = I18n.tr("panels.umbriel.border-colors.hexInvalid");
      return false;
    }
    root.hexError = "";
    root.applyRgb(parsed);
    if (forceCanonical)
      hexInput.text = ColorUtils.displayHex(ColorUtils.formatCss(parsed));
    return true;
  }

  function applyPaletteColor(color) {
    const parsed = ColorUtils.fromQmlColor(color);
    const hsv = ColorUtils.rgbToHsv(parsed.r, parsed.g, parsed.b);
    if (hsv.s > 0.0001 && hsv.v > 0.0001)
      root.hue = hsv.h;
    root.saturation = hsv.s;
    root.brightness = hsv.v;
    root.hexError = "";
    root.applyHsv();
  }

  function accept() {
    root.accepted = true;
    root.close();
  }

  function cancel() {
    root.accepted = false;
    root.close();
  }

  modal: true
  focus: true
  dim: true
  padding: Style.marginL
  closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
  anchors.centerIn: Overlay.overlay
  width: Overlay.overlay ? Math.min(Math.round(500 * Style.uiScaleRatio), Overlay.overlay.width - Style.marginXL * 2) : 460
  height: Overlay.overlay ? Math.min(Overlay.overlay.height - Style.marginXL * 2, pickerContent.implicitHeight + padding * 2) : pickerContent.implicitHeight + padding * 2

  onOpened: {
    root.accepted = false;
    root.hexError = "";
    root.originalColor = root.selectedColor;
    root.syncHsvFromColor(root.selectedColor, false);
  }

  onClosed: {
    const wasAccepted = root.accepted;
    root.accepted = false;
    if (!wasAccepted)
      root.colorCanceled(root.originalColor);
  }

  background: NMaterialSurface {
    color: HydraColor.mSurfaceContainer
    radius: Style.iRadiusL
    border.color: HydraColor.mPrimary
    border.width: Style.borderS
  }

  contentItem: ColumnLayout {
    id: pickerContent
    spacing: Style.marginL
    property bool hydraSettingsSurface: true

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NIcon {
        icon: "color-picker"
        pointSize: Style.fontSizeXL
        color: HydraColor.mPrimary
        Accessible.ignored: true
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.border-colors.colorPickerTitle")
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      NIconButton {
        icon: "close"
        tooltipText: I18n.tr("common.cancel")
        onClicked: root.cancel()
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      UmbrielColorSwatch {
        Layout.preferredWidth: Math.round(54 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        swatchColor: root.selectedColor
        swatchRadius: Style.iRadiusM
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: ColorUtils.displayHex(ColorUtils.cssFromColor(root.selectedColor))
          family: Settings.data.ui.fontFixed
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSurface
          font.weight: Style.fontWeightSemiBold
          elide: Text.ElideRight
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("panels.umbriel.border-colors.alphaPercent", {
            "percent": String(Math.round(root.alpha * 100))
          })
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      Rectangle {
        id: saturationArea

        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(184 * Style.uiScaleRatio)
        Layout.minimumWidth: 0
        Layout.preferredWidth: Math.round(320 * Style.uiScaleRatio)
        radius: Style.iRadiusS
        color: "transparent"
        clip: true

        ShaderEffect {
          anchors.fill: parent
          anchors.margins: 1
          fragmentShader: Qt.resolvedUrl("../../../../../Shaders/qsb/color_picker.frag.qsb")
          property vector4d params: Qt.vector4d(1.0, root.hue, 3.0, 0)
        }

        MouseArea {
          id: saturationMouse

          anchors.fill: parent
          activeFocusOnTab: true
          focus: true
          cursorShape: Qt.CrossCursor
          hoverEnabled: true
          Accessible.role: Accessible.Slider
          Accessible.name: I18n.tr("panels.umbriel.border-colors.saturationValue")

          function pick(mouse) {
            root.saturation = Math.max(0, Math.min(1, mouse.x / width));
            root.brightness = Math.max(0, Math.min(1, 1 - mouse.y / height));
            root.hexError = "";
            root.applyHsv();
          }

          function nudge(ds, dv) {
            root.saturation = Math.max(0, Math.min(1, root.saturation + ds));
            root.brightness = Math.max(0, Math.min(1, root.brightness + dv));
            root.hexError = "";
            root.applyHsv();
          }

          onPressed: mouse => {
            forceActiveFocus();
            pick(mouse);
          }
          onPositionChanged: mouse => {
            if (pressed)
              pick(mouse);
          }
          Keys.onLeftPressed: nudge(-0.02, 0)
          Keys.onRightPressed: nudge(0.02, 0)
          Keys.onUpPressed: nudge(0, 0.02)
          Keys.onDownPressed: nudge(0, -0.02)
        }

        Rectangle {
          readonly property real diameter: Math.round(18 * Style.uiScaleRatio)

          x: root.saturation * saturationArea.width - diameter / 2
          y: (1 - root.brightness) * saturationArea.height - diameter / 2
          width: diameter
          height: diameter
          radius: diameter / 2
          color: "transparent"
          border.color: root.brightness < 0.45 ? "white" : "black"
          border.width: Style.borderM
          antialiasing: true
          Accessible.ignored: true
        }

        Rectangle {
          anchors.fill: parent
          radius: Style.iRadiusS
          color: "transparent"
          border.color: saturationMouse.activeFocus ? HydraColor.mPrimary : HydraColor.mOutline
          border.width: saturationMouse.activeFocus ? Style.borderM : Style.borderS
        }
      }

      RowLayout {
        Layout.fillWidth: false
        Layout.preferredWidth: Math.round(94 * Style.uiScaleRatio)
        Layout.fillHeight: true
        spacing: Style.marginS

        ColumnLayout {
          Layout.fillHeight: true
          Layout.preferredWidth: Math.round(38 * Style.uiScaleRatio)
          spacing: Style.marginXS

          NColorSlider {
            id: hueSlider

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Math.max(0, saturationArea.height - Math.round(26 * Style.uiScaleRatio))
            from: 0
            to: 1
            stepSize: 0.001
            snapAlways: false
            rainbowMode: true
            cutoutColor: HydraColor.mSurfaceContainer
            Accessible.name: I18n.tr("panels.umbriel.border-colors.hue")

            Binding {
              target: hueSlider
              property: "value"
              value: root.hue
              when: !hueSlider.pressed
            }

            onMoved: {
              root.hue = hueSlider.value;
              root.hexError = "";
              root.applyHsv();
            }
          }

          NText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: I18n.tr("panels.umbriel.border-colors.hue")
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
          }
        }

        ColumnLayout {
          Layout.fillHeight: true
          Layout.preferredWidth: Math.round(38 * Style.uiScaleRatio)
          spacing: Style.marginXS

          NColorSlider {
            id: alphaSlider

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Math.max(0, saturationArea.height - Math.round(26 * Style.uiScaleRatio))
            from: 0
            to: 1
            stepSize: 0.001
            snapAlways: false
            cutoutColor: HydraColor.mSurfaceContainer
            topColor: Qt.hsva(root.hue, root.saturation, root.brightness, 1)
            bottomColor: Qt.hsva(root.hue, root.saturation, root.brightness, 0)
            Accessible.name: I18n.tr("panels.umbriel.border-colors.alpha")

            Binding {
              target: alphaSlider
              property: "value"
              value: root.alpha
              when: !alphaSlider.pressed
            }

            onMoved: {
              root.alpha = alphaSlider.value;
              root.hexError = "";
              root.applyHsv();
            }
          }

          NText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: I18n.tr("panels.umbriel.border-colors.alpha")
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginXS

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS

        NLabel {
          label: I18n.tr("panels.umbriel.border-colors.hexLabel")
          Layout.fillWidth: false
          Layout.preferredWidth: Math.round(48 * Style.uiScaleRatio)
          Layout.alignment: Qt.AlignVCenter
        }

        NTextInput {
          id: hexInput

          Layout.fillWidth: true
          label: ""
          description: ""
          fontFamily: Settings.data.ui.fontFixed
          showClearButton: false
          inputMethodHints: Qt.ImhNone
          placeholderText: I18n.tr("panels.umbriel.border-colors.hexPlaceholder")
          Accessible.name: I18n.tr("panels.umbriel.border-colors.hexLabel")
          Component.onCompleted: inputItem.Accessible.name = I18n.tr("panels.umbriel.border-colors.hexLabel")
          onEditingFinished: root.applyHexText(true)
          onAccepted: root.applyHexText(true)
        }
      }

      NText {
        Layout.fillWidth: true
        visible: root.hexError !== ""
        text: root.hexError
        color: HydraColor.mError
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.AlertMessage
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginXS

      NLabel {
        label: I18n.tr("panels.umbriel.border-colors.themePalette")
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginXS

        Repeater {
          model: root.themePalette

          delegate: Rectangle {
            id: paletteSwatch

            required property var modelData
            readonly property string colorText: ColorUtils.cssFromColor(paletteSwatch.modelData.color).toUpperCase()

            width: Math.round(26 * Style.uiScaleRatio)
            height: width
            radius: Style.iRadiusXS
            color: paletteSwatch.modelData.color
            border.color: paletteSwatch.activeFocus ? HydraColor.mPrimary : HydraColor.mOutline
            border.width: paletteSwatch.activeFocus ? Style.borderM : Style.borderS
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: paletteSwatch.modelData.name + " " + paletteSwatch.colorText

            Keys.onReturnPressed: root.applyPaletteColor(paletteSwatch.modelData.color)
            Keys.onEnterPressed: root.applyPaletteColor(paletteSwatch.modelData.color)
            Keys.onSpacePressed: root.applyPaletteColor(paletteSwatch.modelData.color)

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                paletteSwatch.forceActiveFocus();
                root.applyPaletteColor(paletteSwatch.modelData.color);
              }
            }
          }
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      Item {
        Layout.fillWidth: true
      }

      NButton {
        text: I18n.tr("common.cancel")
        outlined: true
        onClicked: root.cancel()
      }

      NButton {
        text: I18n.tr("common.apply")
        icon: "check"
        onClicked: root.accept()
      }
    }
  }
}
