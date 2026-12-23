pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielAppearance.js" as Appearance
import "UmbrielFieldSchema.js" as Schema

// Bounded visual designer preview for the appearance draft. State switches
// are local to this illustration and never write to the Studio store.
NSettingsSection {
  id: root

  Layout.fillWidth: true
  title: I18n.tr("studioLook.title")
  description: I18n.tr("studioLook.description")
  icon: "window"

  readonly property alias templateSource: templateColors
  property var draft: ({})
  property var options: []
  property string previewState: "focused"

  readonly property real stagePad: Style.marginL + Math.round(18 * Style.uiScaleRatio)

  function draftValue(path, fallback) {
    const value = Schema.draftValue(root.draft, path);
    if (value !== undefined && value !== null)
      return value;
    const fallbackDefault = Schema.descriptorDefault(root.options || [], path);
    return fallbackDefault !== undefined ? fallbackDefault : fallback;
  }

  function numberValue(path, fallback) {
    const value = Number(root.draftValue(path, fallback));
    return Number.isFinite(value) ? value : fallback;
  }

  function boolValue(path, fallback) {
    const value = Schema.draftValue(root.draft, path);
    if (value === undefined || value === null) {
      const fallbackDefault = Schema.descriptorDefault(root.options || [], path);
      return fallbackDefault !== undefined ? Boolean(fallbackDefault) : fallback;
    }
    return Boolean(value);
  }

  function colorValue(path, fallback) {
    return Schema.qmlColor(String(root.draftValue(path, fallback)));
  }

  readonly property real borderWidth: Math.max(0, root.numberValue("appearance.border_width", 2))
  readonly property real outerBorderWidth: Math.max(0, root.numberValue("appearance.outer_border_width", 0))
  readonly property real cornerRadius: Math.max(0, root.numberValue("appearance.corner_radius", 10))
  readonly property real dragOpacity: Math.max(0, Math.min(1, root.numberValue("appearance.drag_opacity", 0.75)))
  readonly property bool shadowEnabled: root.boolValue("appearance.shadow.enabled", true)
  readonly property real shadowOffsetX: root.numberValue("appearance.shadow.offset_x", 2)
  readonly property real shadowOffsetY: root.numberValue("appearance.shadow.offset_y", 2)
  readonly property real shadowSoftness: Math.max(0, root.numberValue("appearance.shadow.softness", 10))
  readonly property bool blurEnabled: root.boolValue("appearance.blur.enabled", true)
  readonly property real blurRadius: Math.max(0, root.numberValue("appearance.blur.radius", 5))
  readonly property string titleMode: String(root.draftValue("appearance.title_bar.mode", "off"))
  readonly property bool titleBarVisible: root.titleMode !== "off"
  readonly property real titleBarHeight: Math.max(16, root.numberValue("appearance.title_bar.height", 28))

  readonly property var fallbackBorderColors: ({
    focused: Appearance.colorToCss(HydraColor.mPrimary),
    unfocused: Appearance.colorToCss(HydraColor.mSurfaceVariant),
    outer: Appearance.colorToCss(HydraColor.mSurfaceContainerLowest)
  })
  readonly property var borderColors: Appearance.resolveBorderColors(
    root.draft, templateColors.border, root.fallbackBorderColors)
  readonly property var activePalettePreset: Appearance.activeBorderPreset(
    root.draft, templateColors.discoveredPresets, templateColors.discoveredBorder)
  readonly property var templatePaletteColors: Appearance.resolvePaletteColors(
    root.draft, templateColors.paletteColors, ({
      accent_primary: Appearance.colorToCss(HydraColor.mPrimary),
      accent_secondary: Appearance.colorToCss(HydraColor.mSecondary),
      warning: Appearance.colorToCss(HydraColor.mTertiary),
      error: Appearance.colorToCss(HydraColor.mError)
    }))
  readonly property var paletteSwatchModel: [
    { key: "accent_primary", label: I18n.tr("panels.umbriel.border-colors.paletteAccentPrimary"), value: root.templatePaletteColors.accent_primary },
    { key: "accent_secondary", label: I18n.tr("panels.umbriel.border-colors.paletteAccentSecondary"), value: root.templatePaletteColors.accent_secondary },
    { key: "warning", label: I18n.tr("panels.umbriel.border-colors.paletteWarning"), value: root.templatePaletteColors.warning },
    { key: "error", label: I18n.tr("panels.umbriel.border-colors.paletteError"), value: root.templatePaletteColors.error }
  ]
  readonly property var borderLegendModel: [
    { key: "focused", label: I18n.tr("panels.umbriel.border-colors.focused"), value: root.borderColors.focused },
    { key: "unfocused", label: I18n.tr("panels.umbriel.border-colors.unfocused"), value: root.borderColors.unfocused },
    { key: "outer", label: I18n.tr("panels.umbriel.border-colors.outer"), value: root.borderColors.outer }
  ]
  readonly property color borderColor: Schema.qmlColor(
    root.previewState === "unfocused" ? root.borderColors.unfocused : root.borderColors.focused)
  readonly property color outerColor: Schema.qmlColor(root.borderColors.outer)
  readonly property real outerPreviewWidth: root.previewState === "outer"
    ? Math.max(root.outerBorderWidth, 2)
    : root.outerBorderWidth
  readonly property color surfaceColor: root.colorValue("colors.background", "#141419ff")
  readonly property color shadowColor: root.colorValue("colors.shadow", "#0000007f")
  readonly property color textPrimary: root.colorValue("colors.text_primary", "#e8e8eaff")
  readonly property color textMuted: root.colorValue("colors.text_muted", "#8a8a92ff")
  readonly property color accentColor: root.colorValue("colors.accent_primary", "#7aa3ffff")
  readonly property color titleBarColor: root.previewState === "unfocused"
    ? root.colorValue("colors.title_bar.background_unfocused", "#1a1a1fff")
    : root.colorValue("colors.title_bar.background", "#292933ff")
  readonly property color titleBarTextColor: root.previewState === "unfocused"
    ? root.colorValue("colors.title_bar.text_unfocused", "#8a8a92ff")
    : root.colorValue("colors.title_bar.text", "#e8e8eaff")

  readonly property var stateOptions: [
    { key: "focused", label: I18n.tr("studioLook.focused") },
    { key: "unfocused", label: I18n.tr("studioLook.unfocused") },
    { key: "outer", label: I18n.tr("panels.umbriel.border-colors.outer") },
    { key: "dragging", label: I18n.tr("studioLook.dragging") }
  ]
  readonly property string blurStatus: root.blurEnabled
    ? I18n.tr("studioLook.blurOn", { "radius": String(Math.round(root.blurRadius)) })
    : I18n.tr("studioLook.blurOff")

  UmbrielTemplateColors {
    id: templateColors
    visible: false
    themePath: UmbrielStudioStore.configDir ? (UmbrielStudioStore.configDir + "/hydra/theme.toml") : ""
  }

  NText {
    Layout.fillWidth: true
    visible: templateColors.discoveryError !== ""
    text: templateColors.discoveryError
    color: HydraColor.mError
    wrapMode: Text.WrapAnywhere
    elide: Text.ElideNone
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("studioLook.badge")
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("studioLook.stateLabel")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXS

        Repeater {
          model: root.stateOptions

          delegate: NButton {
            id: stateButton
            required property var modelData
            readonly property bool selected: root.previewState === modelData.key

            text: modelData.label
            fontSize: Style.fontSizeS
            fontWeight: stateButton.selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
            buttonRadius: Style.iRadiusM
            backgroundColor: stateButton.selected ? HydraColor.mPrimary : Style.materialFill(HydraColor.mSurfaceContainerHigh)
            textColor: stateButton.selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            textHoverColor: stateButton.textColor
            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.checked: stateButton.selected
            onClicked: root.previewState = stateButton.modelData.key
          }
        }
      }
    }

    Rectangle {
      id: stage

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.preferredHeight: Math.round(210 * Style.uiScaleRatio)
      radius: Style.radiusM
      clip: true
      color: HydraColor.mSurfaceContainerLow
      gradient: Gradient {
        GradientStop {
          position: 0
          color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mPrimaryContainer, 0.28)
        }
        GradientStop {
          position: 1
          color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mTertiaryContainer, 0.34)
        }
      }
      Accessible.role: Accessible.Grouping
      Accessible.name: I18n.tr("studioLook.previewLabel")

      Rectangle {
        readonly property real diameter: Math.max(0, Math.min(stage.width * 0.34, stage.height * 0.82))

        x: Math.round(stage.width * 0.06)
        y: Math.round(stage.height * 0.08)
        width: diameter
        height: diameter
        radius: diameter / 2
        color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mPrimaryContainer, 0.72)
        Accessible.ignored: true
      }

      Rectangle {
        readonly property real diameter: Math.max(0, Math.min(stage.width * 0.3, stage.height * 0.68))

        x: Math.round(stage.width - width - stage.width * 0.07)
        y: Math.round(stage.height - height - stage.height * 0.09)
        width: diameter
        height: diameter
        radius: diameter / 2
        color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mSecondaryContainer, 0.8)
        Accessible.ignored: true
      }

      Rectangle {
        readonly property real diameter: Math.max(0, Math.min(stage.width * 0.2, stage.height * 0.42))

        x: Math.round(stage.width * 0.42)
        y: Math.round(stage.height * 0.12)
        width: diameter
        height: diameter
        radius: diameter / 2
        color: HydraColor.blend(HydraColor.mSurfaceContainerLow, HydraColor.mTertiaryContainer, 0.7)
        Accessible.ignored: true
      }

      UmbrielLookWindow {
        id: previewWindow

        anchors.centerIn: parent
        width: Math.max(0, Math.min(stage.width - 2 * root.stagePad, Math.round(300 * Style.uiScaleRatio)))
        height: Math.max(0, Math.min(stage.height - 2 * root.stagePad, Math.round(width * 0.52)))
        borderWidth: root.borderWidth * Style.uiScaleRatio
        outerBorderWidth: root.outerPreviewWidth * Style.uiScaleRatio
        cornerRadius: root.cornerRadius * Style.uiScaleRatio
        borderColor: root.borderColor
        outerColor: root.outerColor
        shadowEnabled: root.shadowEnabled
        shadowOffsetX: root.shadowOffsetX * Style.uiScaleRatio
        shadowOffsetY: root.shadowOffsetY * Style.uiScaleRatio
        shadowSoftness: root.shadowSoftness * Style.uiScaleRatio
        shadowColor: root.shadowColor
        blurEnabled: root.blurEnabled
        blurRadius: root.blurRadius
        windowOpacity: root.previewState === "dragging" ? root.dragOpacity : 1
        surfaceColor: root.surfaceColor
        textPrimary: root.textPrimary
        textMuted: root.textMuted
        accentColor: root.accentColor
        titleBarVisible: root.titleBarVisible
        titleBarHeight: root.titleBarHeight * Style.uiScaleRatio
        titleBarColor: root.titleBarColor
        titleBarTextColor: root.titleBarTextColor
        title: I18n.tr("studioLook.sampleTitle")
      }
    }

    Flow {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      Repeater {
        model: root.borderLegendModel

        delegate: Rectangle {
          id: legendChip

          required property var modelData
          readonly property bool selected: root.previewState === legendChip.modelData.key
          readonly property string hex: Appearance.normalizeColor(legendChip.modelData.value).toUpperCase()

          implicitWidth: legendRow.implicitWidth + Style.marginM * 2
          implicitHeight: legendRow.implicitHeight + Style.marginXS * 2
          radius: Style.radiusM
          color: legendChip.selected ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerLow
          border.color: legendChip.selected ? HydraColor.mPrimary : "transparent"
          border.width: legendChip.selected ? Style.borderS : 0
          activeFocusOnTab: true
          Accessible.role: Accessible.RadioButton
          Accessible.checked: legendChip.selected
          Accessible.name: legendChip.modelData.label + " " + legendChip.hex

          Keys.onReturnPressed: root.previewState = legendChip.modelData.key
          Keys.onEnterPressed: root.previewState = legendChip.modelData.key
          Keys.onSpacePressed: root.previewState = legendChip.modelData.key

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              legendChip.forceActiveFocus();
              root.previewState = legendChip.modelData.key;
            }
          }

          RowLayout {
            id: legendRow
            anchors.centerIn: parent
            spacing: Style.marginS

            UmbrielColorSwatch {
              Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
              Layout.preferredHeight: Layout.preferredWidth
              swatchRadius: Style.iRadiusXXS
              swatchColor: Schema.qmlColor(legendChip.modelData.value)
              borderWidth: Style.borderS
            }

            NText {
              text: legendChip.modelData.label
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              elide: Text.ElideNone
            }

            NText {
              text: legendChip.hex
              family: Settings.data.ui.fontFixed
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurface
              elide: Text.ElideNone
            }
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.previewState === "outer" && root.outerBorderWidth <= 0
      text: I18n.tr("panels.umbriel.border-colors.outerPreviewNote")
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.activePalettePreset !== null
      spacing: Style.marginXS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.activePalettePreset !== null
          ? I18n.tr("panels.umbriel.border-colors.shaderPaletteActive", {
              "name": root.activePalettePreset.name
            })
          : ""
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginM

        Repeater {
          model: root.paletteSwatchModel

          delegate: RowLayout {
            id: previewPaletteChip

            required property var modelData
            readonly property string hex: Appearance.normalizeColor(previewPaletteChip.modelData.value).toUpperCase()

            spacing: Style.marginXS

            UmbrielColorSwatch {
              Layout.preferredWidth: Math.round(16 * Style.uiScaleRatio)
              Layout.preferredHeight: Layout.preferredWidth
              swatchRadius: Style.iRadiusXXS
              swatchColor: Schema.qmlColor(previewPaletteChip.modelData.value)
              borderWidth: Style.borderS
            }

            NText {
              text: previewPaletteChip.modelData.label
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              elide: Text.ElideNone
            }

            NText {
              text: previewPaletteChip.hex
              family: Settings.data.ui.fontFixed
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurface
              elide: Text.ElideNone
            }
          }
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.blurStatus
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.previewState === "dragging"
        text: I18n.tr("studioLook.dragOpacity", { "percent": String(Math.round(root.dragOpacity * 100)) })
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
}
