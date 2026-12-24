pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldEffects.js" as Effects
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property string presetName: ""

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property var preset: {
    const map = root.draft.effects && root.draft.effects.preset;
    const value = map ? map[root.presetName] : undefined;
    return value && typeof value === "object" ? value : ({});
  }
  readonly property string kind: String(root.preset.kind || "")
  readonly property string shader: String(root.preset.shader || "")
  readonly property var kindChoices: Effects.PRESET_KINDS.map(key => ({ key: key, name: root.choiceName(key) }))
  readonly property var kindModel: {
    const items = [];
    for (const item of root.kindChoices) items.push(item);
    if (root.kind !== "" && Effects.PRESET_KINDS.indexOf(root.kind) === -1)
      items.push({ key: root.kind, name: root.kind });
    return items;
  }
  readonly property var overlayModel: {
    const items = [{ key: "", name: I18n.tr("studioFields.ui.none") }];
    for (const name of Effects.windowPresetNames(root.draft, root.presetName))
      items.push({ key: name, name: name });
    const current = String(root.preset.overlay || "");
    if (current !== "" && !items.some(item => item.key === current))
      items.push({ key: current, name: current });
    return items;
  }

  Layout.fillWidth: true
  spacing: Style.marginL

  function choiceName(value) {
    return root.fieldChoice("effects.preset.kind", value);
  }
  function fieldChoice(path, value) {
    for (const token of Schema.choiceTokens(path, value)) {
      const key = "studioFields.choices." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return Schema.humanize(value);
  }
  function trOr(key, fallback) {
    return I18n.hasTranslation(key) ? I18n.tr(key) : fallback;
  }
  function setField(key, value) {
    root.store.set("effects.preset." + root.presetName + "." + key, value);
  }
  function setLightField(key, value) {
    root.store.set("effects.preset." + root.presetName + ".light." + key, value);
  }
  function changeKind(nextKind) {
    if (nextKind === root.kind || nextKind === "") return;
    const current = root.preset;
    root.setField("kind", nextKind);
    if (nextKind !== "border") {
      for (const key of ["padding", "speed", "animated", "overlay", "light"]) {
        if (current[key] !== undefined) root.setField(key, undefined);
      }
    }
    if (nextKind !== "cursor" && current.radius !== undefined)
      root.setField("radius", undefined);
  }
  function openShaderDialog() {
    shaderDialog.open();
  }
  function acceptShader() {
    let path = String(shaderDialog.selectedFile || "");
    if (path.startsWith("file://")) path = decodeURIComponent(path.slice(7));
    if (path !== "") root.setField("shader", path);
  }

  NComboBox {
    Layout.fillWidth: true
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    label: I18n.tr("studioFields.ui.effects.kindLabel")
    description: I18n.tr("studioFields.ui.effects.kindDescription")
    model: root.kindModel
    currentKey: root.kind
    onSelected: key => root.changeKind(key)
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NLabel {
      Layout.fillWidth: true
      label: I18n.tr("studioFields.ui.effects.shaderLabel")
      description: I18n.tr("studioFields.ui.effects.shaderDescription")
    }

    NText {
      Layout.fillWidth: true
      visible: root.shader === ""
      text: I18n.tr("studioFields.ui.effects.shaderMissing")
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.shader !== ""
      text: root.shader
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeS
      wrapMode: Text.WrapAnywhere
      elide: Text.ElideNone
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        text: I18n.tr("studioFields.ui.effects.chooseShader")
        icon: "folder"
        outlined: true
        onClicked: root.openShaderDialog()
      }
      NButton {
        visible: root.shader !== ""
        text: I18n.tr("studioFields.ui.effects.clearShader")
        icon: "x"
        outlined: true
        onClicked: root.setField("shader", undefined)
      }
    }
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.paletteLabel")
    description: I18n.tr("studioFields.ui.effects.paletteDescription")
    checked: root.preset.palette === true
    onToggled: checked => root.setField("palette", checked)
  }

  ColumnLayout {
    Layout.fillWidth: true
    visible: root.preset.palette === true
    spacing: Style.marginXS

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.effectsLibrary.paletteEnabled")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS
      Accessible.role: Accessible.Grouping
      Accessible.name: I18n.tr("panels.umbriel.effectsLibrary.paletteColorsLabel")

      Rectangle {
        Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        radius: width / 2
        color: HydraColor.mPrimary
        border.width: Style.borderS
        border.color: Luminous.outline
        Accessible.ignored: true
      }
      Rectangle {
        Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        radius: width / 2
        color: HydraColor.mSecondary
        border.width: Style.borderS
        border.color: Luminous.outline
        Accessible.ignored: true
      }
      Rectangle {
        Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        radius: width / 2
        color: HydraColor.mTertiary
        border.width: Style.borderS
        border.color: Luminous.outline
        Accessible.ignored: true
      }
      Rectangle {
        Layout.preferredWidth: Math.round(18 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        radius: width / 2
        color: HydraColor.mError
        border.width: Style.borderS
        border.color: Luminous.outline
        Accessible.ignored: true
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("panels.umbriel.effectsLibrary.paletteColorsLabel")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.ignored: true
      }
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.kind === "border"
    text: I18n.tr("studioFields.ui.effects.borderSection")
    color: HydraColor.mPrimary
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
  }

  NValueSlider {
    visible: root.kind === "border"
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.paddingLabel")
    description: I18n.tr("studioFields.ui.effects.paddingDescription")
    from: 0
    to: 1024
    stepSize: 1
    value: Number(root.preset.padding ?? 0)
    text: String(Math.round(value)) + " px"
    onMoved: value => root.setField("padding", Math.round(value))
  }

  NValueSlider {
    visible: root.kind === "border"
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.speedLabel")
    description: I18n.tr("studioFields.ui.effects.speedDescription")
    from: 0
    to: 10
    stepSize: 0.1
    value: Number(root.preset.speed ?? 1.0)
    text: Number(value).toFixed(1) + "×"
    onMoved: value => root.setField("speed", Number(Number(value).toFixed(2)))
  }

  NToggle {
    visible: root.kind === "border"
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.animatedLabel")
    description: I18n.tr("studioFields.ui.effects.animatedDescription")
    checked: root.preset.animated !== false
    onToggled: checked => root.setField("animated", checked)
  }

  NComboBox {
    visible: root.kind === "border"
    Layout.fillWidth: true
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    label: I18n.tr("studioFields.ui.effects.overlayLabel")
    description: I18n.tr("studioFields.ui.effects.overlayDescription")
    model: root.overlayModel
    currentKey: String(root.preset.overlay || "")
    onSelected: key => root.setField("overlay", key === "" ? undefined : key)
  }

  NToggle {
    visible: root.kind === "border"
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.lightLabel")
    description: I18n.tr("studioFields.ui.effects.lightDescription")
    checked: root.preset.light !== undefined
    onToggled: checked => {
      if (checked)
        root.setField("light", { spread: 80, intensity: 1.0, threshold: 0.5 });
      else
        root.setField("light", undefined);
    }
  }

  NValueSlider {
    visible: root.kind === "border" && root.preset.light !== undefined
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.lightSpreadLabel")
    description: I18n.tr("studioFields.ui.effects.lightSpreadDescription")
    from: 1
    to: 256
    stepSize: 1
    value: Number(root.preset.light?.spread ?? 80)
    text: String(Math.round(value)) + " px"
    onMoved: value => root.setLightField("spread", Math.round(value))
  }

  NValueSlider {
    visible: root.kind === "border" && root.preset.light !== undefined
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.lightIntensityLabel")
    description: I18n.tr("studioFields.ui.effects.lightIntensityDescription")
    from: 0
    to: 4
    stepSize: 0.05
    value: Number(root.preset.light?.intensity ?? 1.0)
    text: Number(value).toFixed(2)
    onMoved: value => root.setLightField("intensity", Number(Number(value).toFixed(2)))
  }

  NValueSlider {
    visible: root.kind === "border" && root.preset.light !== undefined
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.lightThresholdLabel")
    description: I18n.tr("studioFields.ui.effects.lightThresholdDescription")
    from: 0
    to: 1
    stepSize: 0.01
    value: Number(root.preset.light?.threshold ?? 0.5)
    text: Number(value).toFixed(2)
    onMoved: value => root.setLightField("threshold", Number(Number(value).toFixed(2)))
  }

  NText {
    Layout.fillWidth: true
    visible: root.kind === "cursor"
    text: I18n.tr("studioFields.ui.effects.cursorSection")
    color: HydraColor.mPrimary
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
  }

  NValueSlider {
    visible: root.kind === "cursor"
    Layout.fillWidth: true
    label: I18n.tr("studioFields.ui.effects.radiusLabel")
    description: I18n.tr("studioFields.ui.effects.radiusDescription")
    from: 0
    to: 4096
    stepSize: 1
    value: Number(root.preset.radius ?? 0)
    text: Math.round(value) === 0 ? I18n.tr("studioFields.ui.effects.radiusWholeOutput") : (String(Math.round(value)) + " px")
    onMoved: value => root.setField("radius", Math.round(value))
  }

  NText {
    Layout.fillWidth: true
    visible: root.kind === "animation" || root.kind === "backdrop" || root.kind === "window" || root.kind === "screen"
    text: I18n.tr("studioFields.ui.effects.simpleKindHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  FileDialog {
    id: shaderDialog
    title: I18n.tr("studioFields.ui.effects.chooseShaderTitle")
    fileMode: FileDialog.OpenFile
    nameFilters: [I18n.tr("studioFields.ui.effects.shaderFilter"), I18n.tr("studioFields.ui.effects.allFilesFilter")]
    onAccepted: root.acceptShader()
  }
}
