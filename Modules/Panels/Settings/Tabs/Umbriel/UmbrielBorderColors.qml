pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Services.Theming
import qs.Widgets
import "UmbrielAppearance.js" as Appearance
import "UmbrielColorUtils.js" as ColorUtils

// Automatic (Umbriel theme template) versus Manual border colors. Draft edits
// stay in the Studio store; the committed save and template application
// reconcile the Hydra-owned theme fragment transactionally.
ColumnLayout {
  id: root

  readonly property var store: UmbrielStudioStore
  readonly property var draft: root.store.draft || ({})
  readonly property bool editable: root.store.loaded && !root.store.busy
  readonly property bool canEdit: root.editable

  property string localError: ""
  required property UmbrielTemplateColors templateColors

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property var draftBorderTable: {
    const colors = root.draft && root.draft.colors;
    const border = colors && colors.border;
    return border && typeof border === "object" && !Array.isArray(border) ? border : ({});
  }
  readonly property var manualKeys: Appearance.manualBorderKeys(root.draft)
  readonly property bool manualMode: root.manualKeys.length > 0
  readonly property string uiMode: root.manualMode ? "manual" : "auto"
  readonly property bool templateSourceOff: root.uiMode === "auto" && !templateColors.templateSourceEnabled
  readonly property bool templateRenderPending: root.uiMode === "auto" && templateColors.templateSourceEnabled
    && !templateColors.cacheAvailable

  readonly property var fallbackBorderColors: ({
    focused: templateColors.border.focused || Appearance.colorToCss(HydraColor.mPrimary),
    unfocused: templateColors.border.unfocused || Appearance.colorToCss(HydraColor.mSurfaceVariant),
    outer: templateColors.border.outer || Appearance.colorToCss(HydraColor.mSurfaceContainerLowest)
  })
  readonly property var fallbackPaletteColors: ({
    accent_primary: Appearance.colorToCss(HydraColor.mPrimary),
    accent_secondary: Appearance.colorToCss(HydraColor.mSecondary),
    warning: Appearance.colorToCss(HydraColor.mTertiary),
    error: Appearance.colorToCss(HydraColor.mError)
  })
  readonly property var templatePaletteColors: Appearance.resolvePaletteColors(
    root.draft, templateColors.paletteColors, root.fallbackPaletteColors)

  readonly property var palettePresets: Appearance.paletteBorderPresets(
    root.draft, templateColors.discoveredPresets)
  readonly property var activePalettePreset: Appearance.activeBorderPreset(
    root.draft, templateColors.discoveredPresets, templateColors.discoveredBorder)
  readonly property string currentEffectsBorder: Appearance.effectiveBorderName(
    root.draft, templateColors.discoveredBorder)
  readonly property string borderEffectOwner: {
    if (!root.store || typeof root.store.ownerOf !== "function")
      return "";
    return String(root.store.ownerOf("effects.border") || "");
  }

  readonly property var externalBorderOwners: {
    const owners = [];
    for (const key of ["focused", "unfocused", "outer"]) {
      const owner = root.externalOwner(key);
      if (owner !== "" && owners.indexOf(owner) === -1)
        owners.push(owner);
    }
    return owners;
  }
  readonly property var seedableKeys: ["focused", "unfocused", "outer"].filter(key => root.externalOwner(key) === "")

  readonly property var autoBorderColorModel: [
    { key: "focused", label: I18n.tr("panels.umbriel.border-colors.focused"), value: root.fallbackBorderColors.focused },
    { key: "unfocused", label: I18n.tr("panels.umbriel.border-colors.unfocused"), value: root.fallbackBorderColors.unfocused },
    { key: "outer", label: I18n.tr("panels.umbriel.border-colors.outer"), value: root.fallbackBorderColors.outer }
  ]
  readonly property var paletteSwatchModel: [
    { key: "accent_primary", label: I18n.tr("panels.umbriel.border-colors.paletteAccentPrimary"), value: root.templatePaletteColors.accent_primary },
    { key: "accent_secondary", label: I18n.tr("panels.umbriel.border-colors.paletteAccentSecondary"), value: root.templatePaletteColors.accent_secondary },
    { key: "warning", label: I18n.tr("panels.umbriel.border-colors.paletteWarning"), value: root.templatePaletteColors.warning },
    { key: "error", label: I18n.tr("panels.umbriel.border-colors.paletteError"), value: root.templatePaletteColors.error }
  ]

  function externalOwner(key) {
    if (!root.store || typeof root.store.ownerOf !== "function")
      return "";
    return String(root.store.ownerOf("colors.border." + key) || "");
  }

  function setDraftBorder(key, value) {
    root.store.set("colors.border." + key, value);
    if (root.store.error) {
      root.localError = I18n.tr("panels.umbriel.border-colors.updateError", {
        "error": String(root.store.error)
      });
      return false;
    }
    return true;
  }

  function applyDraftBorder(updates) {
    const keys = Object.keys(updates);
    const before = ({});
    for (const key of keys)
      before[key] = root.draftBorderTable[key];
    for (let index = 0; index < keys.length; ++index) {
      const key = keys[index];
      if (root.setDraftBorder(key, updates[key]))
        continue;
      for (let rollback = index - 1; rollback >= 0; --rollback) {
        const previousKey = keys[rollback];
        root.store.set("colors.border." + previousKey, before[previousKey]);
      }
      return false;
    }
    return true;
  }

  function setMode(mode) {
    if (!root.canEdit)
      return;
    const target = mode === "manual" ? "manual" : "auto";
    if (target === root.uiMode)
      return;
    root.localError = "";
    if (target === "manual") {
      if (root.seedableKeys.length === 0) {
        root.localError = I18n.tr("panels.umbriel.border-colors.externalOwners", {
          "owners": root.externalBorderOwners.join(", ")
        });
        return;
      }
      const updates = ({});
      for (const key of root.seedableKeys)
        updates[key] = root.fallbackBorderColors[key];
      root.applyDraftBorder(updates);
      return;
    }
    const updates = ({});
    for (const key of root.manualKeys)
      updates[key] = undefined;
    root.applyDraftBorder(updates);
  }

  function editBorder(key, value) {
    if (!root.canEdit)
      return;
    if (["focused", "unfocused", "outer"].indexOf(key) === -1)
      return;
    if (value === undefined || value === null) {
      root.localError = "";
      root.setDraftBorder(key, undefined);
      return;
    }
    const normalized = ColorUtils.normalizeCss(value);
    if (!normalized)
      return;
    root.localError = "";
    root.setDraftBorder(key, value);
  }

  function applyThemeColors() {
    if (!root.canEdit)
      return;
    root.localError = "";
    const updates = ({});
    for (const key of ["focused", "unfocused", "outer"]) {
      if (root.externalOwner(key) === "")
        updates[key] = root.fallbackBorderColors[key];
    }
    root.applyDraftBorder(updates);
  }

  function choosePreset(name) {
    if (!root.canEdit || !root.templateColors.discoveryReady)
      return;
    const nextName = String(name);
    if (nextName === root.currentEffectsBorder)
      return;
    if (root.borderEffectOwner !== "") {
      root.localError = I18n.tr("panels.umbriel.border-colors.shaderPaletteOwned", {
        "owner": root.borderEffectOwner
      });
      return;
    }
    root.localError = "";
    root.store.set("effects.border", nextName);
    if (root.store.error)
      root.localError = I18n.tr("panels.umbriel.border-colors.presetApplyError", {
        "error": String(root.store.error)
      });
  }

  function enableTemplateSource() {
    if (!Settings.isLoaded || root.store.busy)
      return;
    root.localError = "";
    const current = Settings.data.templates.activeTemplates || [];
    const next = [];
    let found = false;
    for (let index = 0; index < current.length; ++index) {
      const entry = current[index];
      if (!entry || typeof entry !== "object")
        continue;
      const copy = Object.assign({}, entry);
      if (copy.id === "umbriel") {
        copy.enabled = true;
        found = true;
      }
      next.push(copy);
    }
    if (!found)
      next.push({ "id": "umbriel", "enabled": true });
    Settings.data.templates.activeTemplates = next;
    root.renderThemeColors();
  }

  function renderThemeColors() {
    if (typeof AppThemeService === "undefined" || typeof AppThemeService.generate !== "function")
      return;
    AppThemeService.generate();
  }


  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("studioFields.ui.appearance.borderColorsTitle")
    color: HydraColor.mPrimary
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginXS

    NButton {
      id: autoModeButton

      readonly property bool selected: root.uiMode === "auto"

      text: I18n.tr("panels.umbriel.border-colors.modeAuto")
      icon: "palette"
      fontSize: Style.fontSizeS
      iconSize: Style.fontSizeM
      buttonRadius: Style.iRadiusM
      backgroundColor: autoModeButton.selected ? HydraColor.mPrimary : Style.materialFill(HydraColor.mSurfaceContainerHigh)
      textColor: autoModeButton.selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
      textHoverColor: autoModeButton.textColor
      enabled: root.canEdit
      activeFocusOnTab: true
      Accessible.role: Accessible.RadioButton
      Accessible.checked: autoModeButton.selected
      onClicked: root.setMode("auto")
    }

    NButton {
      id: manualModeButton

      readonly property bool selected: root.uiMode === "manual"

      text: I18n.tr("panels.umbriel.border-colors.modeManual")
      icon: "color-picker"
      fontSize: Style.fontSizeS
      iconSize: Style.fontSizeM
      buttonRadius: Style.iRadiusM
      backgroundColor: manualModeButton.selected ? HydraColor.mPrimary : Style.materialFill(HydraColor.mSurfaceContainerHigh)
      textColor: manualModeButton.selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
      textHoverColor: manualModeButton.textColor
      enabled: root.canEdit
      activeFocusOnTab: true
      Accessible.role: Accessible.RadioButton
      Accessible.checked: manualModeButton.selected
      onClicked: root.setMode("manual")
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.uiMode === "auto"
    text: templateColors.sourceReady
      ? I18n.tr("panels.umbriel.border-colors.autoLive")
      : I18n.tr("panels.umbriel.border-colors.autoFallback")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.uiMode === "manual"
    text: I18n.tr("panels.umbriel.border-colors.manualHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.store.dirty
    text: I18n.tr("panels.umbriel.border-colors.saveHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.templateSourceOff
    text: I18n.tr("panels.umbriel.border-colors.templateSourceOff")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NButton {
    visible: root.templateSourceOff
    text: I18n.tr("panels.umbriel.border-colors.templateSourceEnable")
    icon: "refresh"
    outlined: true
    enabled: Settings.isLoaded && !root.store.busy
    onClicked: root.enableTemplateSource()
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.templateRenderPending
    text: I18n.tr("panels.umbriel.border-colors.templateSourcePending")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NButton {
    visible: root.templateRenderPending
    text: I18n.tr("panels.umbriel.border-colors.templateSourceRender")
    icon: "refresh"
    outlined: true
    enabled: Settings.isLoaded && !root.store.busy
    onClicked: root.renderThemeColors()
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.localError !== ""
    text: root.localError
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.externalBorderOwners.length > 0
    text: I18n.tr("panels.umbriel.border-colors.externalOwners", {
      "owners": root.externalBorderOwners.join(", ")
    })
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.uiMode === "auto"
    spacing: Style.marginS

    Repeater {
      model: root.autoBorderColorModel

      delegate: Rectangle {
        id: autoColorChip

        required property var modelData
        readonly property string hex: ColorUtils.displayHex(autoColorChip.modelData.value)

        implicitWidth: chipRow.implicitWidth + Style.marginM * 2
        implicitHeight: chipRow.implicitHeight + Style.marginXS * 2
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
        antialiasing: true

        RowLayout {
          id: chipRow
          anchors.centerIn: parent
          spacing: Style.marginS

          UmbrielColorSwatch {
            Layout.preferredWidth: Math.round(20 * Style.uiScaleRatio)
            Layout.preferredHeight: Layout.preferredWidth
            swatchRadius: Style.iRadiusXS
            swatchColor: ColorUtils.qmlColorFromCss(autoColorChip.modelData.value)
            borderWidth: Style.borderS
          }

          NText {
            text: autoColorChip.modelData.label
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideNone
          }

          NText {
            text: autoColorChip.hex
            family: Settings.data.ui.fontFixed
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurface
            elide: Text.ElideNone
          }
        }
      }
    }
  }

  NButton {
    visible: root.uiMode === "manual"
    text: I18n.tr("panels.umbriel.border-colors.matchTheme")
    icon: "palette"
    outlined: true
    enabled: root.canEdit
    onClicked: root.applyThemeColors()
  }

  UmbrielStudioFields {
    Layout.fillWidth: true
    visible: root.uiMode === "manual"
    enabled: root.canEdit
    path: "colors.border"
    values: root.draftBorderTable
    fallbacks: root.fallbackBorderColors
    onEdited: (key, value) => root.editBorder(key, value)
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.topMargin: Style.marginS
    text: I18n.tr("panels.umbriel.border-colors.shaderPaletteTitle")
    color: HydraColor.mPrimary
    pointSize: Style.fontSizeS
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-colors.shaderPaletteHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginXS

    NButton {
      id: nativeBorderButton

      readonly property bool selected: root.currentEffectsBorder === ""

      text: I18n.tr("panels.umbriel.border-colors.shaderPaletteNone")
      fontSize: Style.fontSizeS
      iconSize: Style.fontSizeM
      buttonRadius: Style.iRadiusM
      backgroundColor: nativeBorderButton.selected ? HydraColor.mPrimary : Style.materialFill(HydraColor.mSurfaceContainerHigh)
      textColor: nativeBorderButton.selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
      textHoverColor: nativeBorderButton.textColor
      enabled: root.canEdit && root.templateColors.discoveryReady && root.borderEffectOwner === ""
      activeFocusOnTab: true
      Accessible.role: Accessible.RadioButton
      Accessible.checked: nativeBorderButton.selected
      onClicked: root.choosePreset("")
    }

    Repeater {
      model: root.palettePresets

      delegate: NButton {
        id: presetButton

        required property var modelData
        readonly property bool selected: root.currentEffectsBorder === presetButton.modelData.name

        text: presetButton.modelData.name
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeM
        buttonRadius: Style.iRadiusM
        backgroundColor: presetButton.selected ? HydraColor.mPrimary : Style.materialFill(HydraColor.mSurfaceContainerHigh)
        textColor: presetButton.selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
        textHoverColor: presetButton.textColor
        enabled: root.canEdit && root.templateColors.discoveryReady && root.borderEffectOwner === ""
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.checked: presetButton.selected
        onClicked: root.choosePreset(presetButton.modelData.name)
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.palettePresets.length === 0
    text: I18n.tr("panels.umbriel.border-colors.shaderPaletteEmpty")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.borderEffectOwner !== ""
    text: I18n.tr("panels.umbriel.border-colors.shaderPaletteOwned", {
      "owner": root.borderEffectOwner
    })
    color: HydraColor.mError
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.activePalettePreset !== null
    text: root.activePalettePreset !== null
      ? I18n.tr("panels.umbriel.border-colors.shaderPaletteActive", {
          "name": root.activePalettePreset.name
        })
      : ""
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.activePalettePreset !== null || root.palettePresets.length > 0
    spacing: Style.marginM

    Repeater {
      model: root.paletteSwatchModel

      delegate: RowLayout {
        id: paletteChip

        required property var modelData
        readonly property string hex: ColorUtils.displayHex(paletteChip.modelData.value)

        spacing: Style.marginXS

        UmbrielColorSwatch {
          Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
          Layout.preferredHeight: Layout.preferredWidth
          swatchRadius: Style.iRadiusXXS
          swatchColor: ColorUtils.qmlColorFromCss(paletteChip.modelData.value)
          borderWidth: Style.borderS
        }

        NText {
          text: paletteChip.modelData.label
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          elide: Text.ElideNone
        }

        NText {
          text: paletteChip.hex
          family: Settings.data.ui.fontFixed
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurface
          elide: Text.ElideNone
        }
      }
    }
  }
}
