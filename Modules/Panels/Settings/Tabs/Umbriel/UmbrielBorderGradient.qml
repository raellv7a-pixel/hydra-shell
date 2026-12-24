pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielAppearance.js" as Appearance
import "UmbrielBorderGradient.js" as BorderGradient
import "UmbrielColorUtils.js" as ColorUtils
import "UmbrielFieldEffects.js" as Effects
import "UmbrielFieldSchema.js" as Schema

// Hydra multicolor gradient border: edits palette stops plus one real Studio
// border preset whose shader points at the bundled native Umbriel GLSL asset.
ColumnLayout {
  id: root

  readonly property var store: UmbrielStudioStore
  readonly property var draft: root.store.draft || ({})
  required property UmbrielTemplateColors templateColors
  readonly property bool editable: root.store.loaded && !root.store.busy && root.templateColors.discoveryReady
  property bool paletteEditing: false
  readonly property string shellDir: Quickshell.shellDir
  readonly property var options: root.store.options || []

  readonly property var fallbackPalette: ({
    accent_primary: Appearance.colorToCss(HydraColor.mPrimary),
    accent_secondary: Appearance.colorToCss(HydraColor.mSecondary),
    warning: Appearance.colorToCss(HydraColor.mTertiary),
    error: Appearance.colorToCss(HydraColor.mError)
  })
  readonly property var effectiveStops: Appearance.resolvePaletteColors(
    root.draft, templateColors.paletteColors, root.fallbackPalette)
  readonly property var effectiveStopsList: [
    root.effectiveStops.accent_primary,
    root.effectiveStops.accent_secondary,
    root.effectiveStops.warning,
    root.effectiveStops.error
  ]
  readonly property string currentBorderName: Appearance.effectiveBorderName(
    root.draft, templateColors.discoveredBorder)
  readonly property var gradientInfo: BorderGradient.gradientPreset(
    root.draft, templateColors.discoveredPresets, root.shellDir, root.currentBorderName)
  readonly property string freeName: BorderGradient.freePresetName(
    root.draft, templateColors.discoveredPresets)
  readonly property string currentPresetName: root.gradientInfo
    ? root.gradientInfo.name : root.freeName
  readonly property var currentPreset: root.gradientInfo && root.gradientInfo.preset
    ? root.gradientInfo.preset : null
  readonly property var rawPresetDefinition: {
    const base = root.currentPreset
      ? root.currentPreset
      : BorderGradient.defaultPreset(root.shellDir, BorderGradient.DEFAULT_DIRECTION);
    return Effects.clonePresetDefinition(base, String(base.shader || ""));
  }
  readonly property string currentDirection: BorderGradient.directionForShader(
    String(root.rawPresetDefinition.shader || ""), root.shellDir)
  readonly property real paddingValue: Number(root.rawPresetDefinition.padding ?? 24)
  readonly property real speedValue: Number(root.rawPresetDefinition.speed ?? 1.0)
  readonly property bool animatedValue: root.rawPresetDefinition.animated !== false
  readonly property var lightValue: root.rawPresetDefinition.light &&
    typeof root.rawPresetDefinition.light === "object" &&
    !Array.isArray(root.rawPresetDefinition.light) ? root.rawPresetDefinition.light : null
  readonly property bool lightEnabled: root.lightValue !== null
  readonly property real lightIntensity: Number((root.lightValue && root.lightValue.intensity) ?? 1.0)
  readonly property real lightSpread: Number((root.lightValue && root.lightValue.spread) ?? 48)

  readonly property bool presetOwned: {
    const info = root.gradientInfo;
    if (!info) return false;
    if (info.source !== "draft") return true;
    return Effects.pathIsLocked(root.store, "effects.preset." + info.rawName);
  }
  readonly property string presetOwner: {
    const info = root.gradientInfo;
    if (!info) return "";
    const owner = Effects.ownerForPath(root.store, "effects.preset." + info.rawName);
    if (owner !== "") return owner;
    return info.source !== "draft"
      ? I18n.tr("panels.umbriel.border-gradient.externalInclude") : "";
  }
  readonly property bool presetEditable: root.editable && !root.presetOwned
  readonly property bool borderLocked: Effects.pathIsLocked(root.store, "effects.border")
  readonly property string borderOwner: Effects.ownerForPath(root.store, "effects.border")
  readonly property bool gradientActive: root.gradientInfo !== null &&
    root.currentBorderName === root.gradientInfo.name

  readonly property real previewBorderWidth: root.appearanceNumber("appearance.border_width", 2)
  readonly property real previewCornerRadius: root.appearanceNumber("appearance.corner_radius", 10)

  property string actionError: ""
  property string actionNotice: ""
  property bool validating: false
  property string validationStatus: ""
  property string validationMessage: ""
  property var validationDiagnostics: []
  property string _validationSignature: ""

  readonly property string validationSignature: JSON.stringify({
    "name": root.currentPresetName,
    "preset": root.rawPresetDefinition,
    "stops": root.effectiveStopsList,
    "direction": root.currentDirection
  })

  readonly property var directionModel: {
    const out = [];
    for (const direction of BorderGradient.DIRECTIONS) {
      out.push({
        key: direction.key,
        name: I18n.tr(direction.labelKey),
        icon: direction.icon,
        selected: root.currentDirection === direction.key
      });
    }
    return out;
  }
  readonly property var visualPresetModel: [
    {
      key: "luminous",
      name: I18n.tr("panels.umbriel.border-gradient.presetLuminous"),
      direction: "perimeter",
      stops: [
        Appearance.colorToCss(HydraColor.mPrimary),
        Appearance.colorToCss(HydraColor.mSecondary),
        Appearance.colorToCss(HydraColor.mTertiary),
        Appearance.colorToCss(HydraColor.blend(HydraColor.mTertiary, HydraColor.mPrimary, 0.55))
      ]
    },
    {
      key: "horizon",
      name: I18n.tr("panels.umbriel.border-gradient.presetHorizon"),
      direction: "horizontal",
      stops: [
        Appearance.colorToCss(HydraColor.mPrimary),
        Appearance.colorToCss(HydraColor.blend(HydraColor.mPrimary, HydraColor.mSecondary, 0.5)),
        Appearance.colorToCss(HydraColor.mSecondary),
        Appearance.colorToCss(HydraColor.mTertiary)
      ]
    },
    {
      key: "meridian",
      name: I18n.tr("panels.umbriel.border-gradient.presetMeridian"),
      direction: "vertical",
      stops: [
        Appearance.colorToCss(HydraColor.mSecondary),
        Appearance.colorToCss(HydraColor.mTertiary),
        Appearance.colorToCss(HydraColor.mPrimary),
        Appearance.colorToCss(HydraColor.blend(HydraColor.mPrimary, HydraColor.mSecondary, 0.45))
      ]
    },
    {
      key: "prism",
      name: I18n.tr("panels.umbriel.border-gradient.presetPrism"),
      direction: "diagonal",
      stops: [
        Appearance.colorToCss(HydraColor.mPrimary),
        Appearance.colorToCss(HydraColor.mTertiary),
        Appearance.colorToCss(HydraColor.mError),
        Appearance.colorToCss(HydraColor.mSecondary)
      ]
    }
  ]

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginM

  function appearanceNumber(path, fallback) {
    const value = Schema.draftValue(root.draft, path);
    if (value !== undefined && value !== null) {
      const number = Number(value);
      if (Number.isFinite(number)) return number;
    }
    const descriptorDefault = Schema.descriptorDefault(root.options, path);
    if (descriptorDefault !== undefined && descriptorDefault !== null) {
      const number = Number(descriptorDefault);
      if (Number.isFinite(number)) return number;
    }
    return fallback;
  }

  function stopLocked(key) {
    return Effects.pathIsLocked(root.store, "colors." + key);
  }

  function stopOwner(key) {
    return Effects.ownerForPath(root.store, "colors." + key);
  }

  function clearStatus() {
    root.actionError = "";
    root.actionNotice = "";
  }

  function setError(message) {
    root.actionError = String(message || "");
    root.actionNotice = "";
  }

  function setNotice(message) {
    root.actionNotice = String(message || "");
    root.actionError = "";
  }

  function storeFailure(error) {
    const detail = String(error || root.store.error || "").trim();
    root.setError(I18n.tr("panels.umbriel.border-gradient.actionFailed", { "error": detail }));
  }

  function createPresetDefaults(changes) {
    const definition = BorderGradient.defaultPreset(root.shellDir, root.currentDirection);
    const source = changes || ({});
    for (const key of Object.keys(source)) {
      if (source[key] === undefined) delete definition[key];
      else definition[key] = source[key];
    }
    return definition;
  }

  function writePresetFields(changes) {
    if (!root.editable) return false;
    const info = root.gradientInfo;
    if (info && info.source !== "draft") {
      root.setError(I18n.tr("panels.umbriel.border-gradient.presetOwned", {
        "owner": root.presetOwner || I18n.tr("panels.umbriel.border-gradient.externalInclude")
      }));
      return false;
    }
    if (info) {
      const basePath = "effects.preset." + info.rawName;
      if (Effects.pathIsLocked(root.store, basePath)) {
        root.setError(I18n.tr("panels.umbriel.border-gradient.presetOwned", {
          "owner": root.presetOwner || basePath
        }));
        return false;
      }
      const source = changes || ({});
      for (const key of Object.keys(source)) {
        const path = basePath + "." + key;
        if (Effects.pathIsLocked(root.store, path)) {
          root.setError(I18n.tr("panels.umbriel.border-gradient.presetOwned", {
            "owner": Effects.ownerForPath(root.store, path) || root.presetOwner || path
          }));
          return false;
        }
        root.store.set(path, source[key]);
        if (String(root.store.error || "") !== "") {
          root.storeFailure(root.store.error);
          return false;
        }
      }
      return true;
    }
    const name = root.freeName;
    const path = "effects.preset." + name;
    if (Effects.pathIsLocked(root.store, path)) {
      root.setError(I18n.tr("panels.umbriel.border-gradient.presetOwned", {
        "owner": Effects.ownerForPath(root.store, path) || path
      }));
      return false;
    }
    root.store.set(path, root.createPresetDefaults(changes));
    if (String(root.store.error || "") !== "") {
      root.storeFailure(root.store.error);
      return false;
    }
    return true;
  }

  function editStop(key, value) {
    if (!root.editable) return;
    let known = false;
    for (const stop of BorderGradient.STOPS) {
      if (stop.key === key) known = true;
    }
    if (!known) return;
    const path = "colors." + key;
    if (Effects.pathIsLocked(root.store, path)) {
      root.setError(I18n.tr("panels.umbriel.border-gradient.stopOwned", {
        "owner": Effects.ownerForPath(root.store, path) || path
      }));
      return;
    }
    let next;
    if (value !== undefined && value !== null && String(value).trim() !== "") {
      next = value;
      if (!ColorUtils.normalizeCss(String(value))) {
        root.setError(I18n.tr("panels.umbriel.border-gradient.colorInvalid"));
        return;
      }
    } else {
      next = undefined;
    }
    root.clearStatus();
    root.store.set(path, next);
    if (String(root.store.error || "") !== "") root.storeFailure(root.store.error);
  }

  function applyStopColors(stops) {
    const skipped = [];
    if (!Array.isArray(stops)) return { "ok": true, "skipped": skipped };
    for (let index = 0; index < BorderGradient.STOPS.length; ++index) {
      const key = BorderGradient.STOPS[index].key;
      const normalized = ColorUtils.normalizeCss(String(stops[index] || ""));
      if (normalized === "") continue;
      const path = "colors." + key;
      if (Effects.pathIsLocked(root.store, path)) {
        skipped.push(key);
        continue;
      }
      root.store.set(path, normalized);
      if (String(root.store.error || "") !== "") {
        root.storeFailure(root.store.error);
        return { "ok": false, "skipped": skipped };
      }
    }
    return { "ok": true, "skipped": skipped };
  }

  function skippedStopLabels(keys) {
    const labels = [];
    for (const key of keys) labels.push(I18n.tr(BorderGradient.stopLabelKey(key)));
    return labels.join(", ");
  }

  function setDirection(key) {
    if (!root.presetEditable) return;
    const direction = BorderGradient.normalizeDirection(key).key;
    if (direction === root.currentDirection) return;
    root.clearStatus();
    root.writePresetFields({ "shader": BorderGradient.shaderPath(root.shellDir, direction) });
  }

  function setPadding(value) {
    if (!root.presetEditable) return;
    root.clearStatus();
    root.writePresetFields({ "padding": Math.max(0, Math.min(1024, Math.round(Number(value) || 0))) });
  }

  function setSpeed(value) {
    if (!root.presetEditable) return;
    root.clearStatus();
    const speed = Math.max(0, Math.min(10, Number(value) || 0));
    root.writePresetFields({ "speed": Number(speed.toFixed(2)) });
  }

  function setAnimated(value) {
    if (!root.presetEditable) return;
    root.clearStatus();
    root.writePresetFields({ "animated": value === true });
  }

  function setBloom(checked) {
    if (!root.presetEditable) return;
    root.clearStatus();
    root.writePresetFields({
      "light": checked ? { "spread": 48, "intensity": 1.0, "threshold": 0.45 } : undefined
    });
  }

  function setBloomField(key, value) {
    if (!root.presetEditable) return;
    root.clearStatus();
    const light = Object.assign({ "spread": 48, "intensity": 1.0, "threshold": 0.45 }, root.lightValue || ({}));
    light[key] = value;
    root.writePresetFields({ "light": light });
  }

  function presetMatches(preset) {
    if (!preset || root.currentDirection !== preset.direction) return false;
    for (let index = 0; index < BorderGradient.STOPS.length; ++index) {
      if (BorderGradient.normalizeColor(root.effectiveStops[BorderGradient.STOPS[index].key]) !==
          BorderGradient.normalizeColor(preset.stops[index]))
        return false;
    }
    return true;
  }

  function applyVisualPreset(preset) {
    if (!root.editable || !root.paletteEditing || !preset) return;
    root.clearStatus();
    const existing = root.gradientInfo;
    const targetName = existing ? existing.name : root.freeName;
    if (root.presetOwned && root.currentDirection !== preset.direction) {
      root.setError(I18n.tr("panels.umbriel.border-gradient.presetOwned", {
        "owner": root.presetOwner || I18n.tr("panels.umbriel.border-gradient.externalInclude")
      }));
      return;
    }
    if (!root.presetOwned && !root.writePresetFields({
      "shader": BorderGradient.shaderPath(root.shellDir, preset.direction)
    })) return;
    const stopsResult = root.applyStopColors(preset.stops);
    if (!stopsResult.ok) return;
    let activated = false;
    if (!root.borderLocked) {
      root.store.set("effects.border", targetName);
      if (String(root.store.error || "") !== "") {
        root.storeFailure(root.store.error);
        return;
      }
      activated = true;
    }
    if (stopsResult.skipped.length > 0) {
      root.setNotice(I18n.tr("panels.umbriel.border-gradient.stopsSkipped", {
        "stops": root.skippedStopLabels(stopsResult.skipped)
      }));
    } else if (!activated && root.borderLocked) {
      root.setNotice(I18n.tr("panels.umbriel.border-gradient.borderOwned", {
        "owner": root.borderOwner || I18n.tr("panels.umbriel.border-gradient.externalOwner")
      }));
    }
  }

  function toggleGradient() {
    if (!root.editable) return;
    if (root.borderLocked) {
      root.setError(I18n.tr("panels.umbriel.border-gradient.borderOwned", {
        "owner": root.borderOwner || I18n.tr("panels.umbriel.border-gradient.externalOwner")
      }));
      return;
    }
    root.clearStatus();
    if (root.gradientActive) {
      root.store.set("effects.border", "");
      if (String(root.store.error || "") !== "") root.storeFailure(root.store.error);
      return;
    }
    if (!root.gradientInfo) {
      const targetName = root.freeName;
      if (!root.writePresetFields({})) return;
      root.store.set("effects.border", targetName);
    } else {
      root.store.set("effects.border", root.gradientInfo.name);
    }
    if (String(root.store.error || "") !== "") root.storeFailure(root.store.error);
  }

  function openWindowRules() {
    if (root.store && typeof root.store.openPage === "function")
      root.store.openPage("rules");
  }

  function validationPayload() {
    return {
      "name": root.currentPresetName,
      "preset": root.rawPresetDefinition,
      "slot": "border"
    };
  }

  function runValidation() {
    if (root.validating || !root.store.loaded) return;
    root.validating = true;
    root.validationStatus = "";
    root.validationMessage = "";
    root.validationDiagnostics = [];
    root._validationSignature = root.validationSignature;
    validationProcess.command = [
      "python3",
      Quickshell.shellDir + "/Scripts/python/umbriel_effects.py",
      "test",
      JSON.stringify(root.validationPayload())
    ];
    validationProcess.running = true;
  }

  function handleValidationExit(code) {
    root.validating = false;
    if (root._validationSignature !== root.validationSignature) {
      root._validationSignature = "";
      return;
    }
    root._validationSignature = "";
    const raw = String(validationOutput.text || "");
    const errorText = String(validationErrorOutput.text || "").trim();
    let payload = null;
    try {
      payload = raw.trim() !== "" ? JSON.parse(raw) : null;
    } catch (error) {
      payload = null;
    }
    if (payload && typeof payload === "object" && payload.ok === true) {
      const diagnostics = [];
      if (Array.isArray(payload.diagnostics)) {
        for (const item of payload.diagnostics) {
          if (!item || typeof item !== "object" || String(item.message || "") === "")
            continue;
          diagnostics.push({
            "severity": item.severity === "error" ? "error" : "warning",
            "message": String(item.message || ""),
            "file": String(item.file || ""),
            "line": typeof item.line === "number" ? item.line : 0,
            "column": typeof item.column === "number" ? item.column : 0
          });
        }
      }
      if (payload.checked && payload.checked.shaderExists === false) {
        diagnostics.push({
          "severity": "error",
          "message": I18n.tr("panels.umbriel.gradientPalette.missingShader"),
          "file": root.rawPresetDefinition.shader,
          "line": 0, "column": 0
        });
      }
      root.validationDiagnostics = diagnostics;
      let valid = payload.valid === true;
      for (const diagnostic of diagnostics) {
        if (diagnostic.severity === "error") valid = false;
      }
      root.validationStatus = valid ? "valid" : "invalid";
      root.validationMessage = valid
        ? I18n.tr("panels.umbriel.border-gradient.validationValid")
        : I18n.tr("panels.umbriel.border-gradient.validationInvalid");
      return;
    }
    const detail = payload && payload.error
      ? String(payload.error)
      : (errorText !== "" ? errorText : I18n.tr("panels.umbriel.border-gradient.validationUnknownError"));
    root.validationStatus = "error";
    root.validationDiagnostics = [];
    root.validationMessage = I18n.tr("panels.umbriel.border-gradient.validationFailed", {
      "error": detail
    });
  }

  function validationDiagnosticLocation(diagnostic) {
    if (!diagnostic) return "";
    const parts = [];
    if (diagnostic.line > 0) {
      parts.push("L" + String(diagnostic.line) +
        (diagnostic.column > 0 ? ":" + String(diagnostic.column) : ""));
    }
    if (diagnostic.file !== "" && diagnostic.file !== "candidate.toml")
      parts.push(diagnostic.file);
    return parts.join(" · ");
  }

  onValidationSignatureChanged: {
    if (root.validating) return;
    root.validationStatus = "";
    root.validationMessage = "";
    root.validationDiagnostics = [];
  }

  Process {
    id: validationProcess

    command: []
    stdout: StdioCollector {
      id: validationOutput
    }
    stderr: StdioCollector {
      id: validationErrorOutput
    }
    onExited: code => root.handleValidationExit(code)
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NIcon {
      icon: "sparkles"
      color: Luminous.accent
      pointSize: Style.fontSizeL
      Layout.alignment: Qt.AlignTop
      Accessible.ignored: true
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.gradientActive
        ? I18n.tr("panels.umbriel.border-gradient.statusActive", { "name": root.currentPresetName })
        : (root.gradientInfo
            ? I18n.tr("panels.umbriel.border-gradient.statusInactive", { "name": root.currentPresetName })
            : I18n.tr("panels.umbriel.border-gradient.statusAvailable", { "name": root.currentPresetName }))
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("panels.umbriel.gradientPalette.edit")
    description: I18n.tr("panels.umbriel.gradientPalette.scope")
    checked: root.paletteEditing
    enabled: root.editable
    onToggled: checked => root.paletteEditing = checked
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.presetsTitle")
    color: Luminous.accent
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.presetsHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    Repeater {
      model: root.visualPresetModel

      delegate: Rectangle {
        id: visualPresetCard

        required property var modelData
        readonly property bool selected: root.presetMatches(visualPresetCard.modelData)
        readonly property bool hovered: presetHover.hovered

        width: Math.round(150 * Style.uiScaleRatio)
        height: presetContent.implicitHeight + Style.marginM * 2
        radius: Luminous.radius
        color: visualPresetCard.selected
          ? HydraColor.blend(Luminous.surface, Luminous.accent, 0.12)
          : (visualPresetCard.hovered ? Luminous.hover : Luminous.surface)
        border.width: visualPresetCard.selected || activeFocus ? Style.borderM : Style.borderS
        border.color: activeFocus
          ? Luminous.accent
          : (visualPresetCard.selected ? Luminous.accent : Luminous.outline)
        enabled: root.editable && root.paletteEditing
        opacity: enabled ? 1.0 : 0.6
        activeFocusOnTab: enabled
        Accessible.role: Accessible.Button
        Accessible.name: visualPresetCard.modelData.name
        Accessible.description: I18n.tr("panels.umbriel.border-gradient.presetsHint")
        Accessible.onPressAction: root.applyVisualPreset(visualPresetCard.modelData)

        Behavior on color {
          enabled: Luminous.motion
          ColorAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }

        HoverHandler {
          id: presetHover
          blocking: false
        }

        Keys.onReturnPressed: root.applyVisualPreset(visualPresetCard.modelData)
        Keys.onEnterPressed: root.applyVisualPreset(visualPresetCard.modelData)
        Keys.onSpacePressed: root.applyVisualPreset(visualPresetCard.modelData)

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            visualPresetCard.forceActiveFocus();
            root.applyVisualPreset(visualPresetCard.modelData);
          }
        }

        ColumnLayout {
          id: presetContent

          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: Style.marginM
          anchors.rightMargin: Style.marginM
          anchors.topMargin: Style.marginM
          spacing: Style.marginS

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(12 * Style.uiScaleRatio)
            radius: height / 2
            border.width: Style.borderS
            border.color: Qt.alpha(Luminous.outline, 0.5)
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.0; color: ColorUtils.qmlColorFromCss(visualPresetCard.modelData.stops[0]) }
              GradientStop { position: 0.3333; color: ColorUtils.qmlColorFromCss(visualPresetCard.modelData.stops[1]) }
              GradientStop { position: 0.6667; color: ColorUtils.qmlColorFromCss(visualPresetCard.modelData.stops[2]) }
              GradientStop { position: 1.0; color: ColorUtils.qmlColorFromCss(visualPresetCard.modelData.stops[3]) }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: visualPresetCard.modelData.name
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NIcon {
              visible: visualPresetCard.selected
              icon: "check"
              color: Luminous.accent
              pointSize: Style.fontSizeS
              Accessible.ignored: true
            }
          }
        }
      }
    }
  }

  UmbrielBorderGradientPreview {
    Layout.fillWidth: true
    stops: root.effectiveStopsList
    direction: root.currentDirection
    borderWidth: root.previewBorderWidth
    cornerRadius: root.previewCornerRadius
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.stopsTitle")
    color: Luminous.accent
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.stopsHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  GridLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    columns: root.width >= Math.round(540 * Style.uiScaleRatio) ? 2 : 1
    columnSpacing: Style.marginL
    rowSpacing: Style.marginM

    Repeater {
      // A changing Repeater model destroys the open picker during a live edit.
      model: BorderGradient.STOPS

      delegate: ColumnLayout {
        id: stopBlock

        required property var modelData
        readonly property string key: modelData.key
        readonly property string label: I18n.tr(modelData.labelKey)
        readonly property bool owned: root.stopLocked(key)
        readonly property bool hasOverride: BorderGradient.stopOverride(root.draft, key) !== ""
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXS

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: stopBlock.label + " · " + (stopBlock.hasOverride
              ? I18n.tr("panels.umbriel.gradientPalette.custom")
              : I18n.tr("panels.umbriel.gradientPalette.inherited"))
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightMedium
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          NIconButton {
            visible: stopBlock.hasOverride
            icon: "restore"
            tooltipText: I18n.tr("panels.umbriel.border-gradient.resetStop")
            baseSize: Style.baseWidgetSize * 0.72
            enabled: root.editable && !stopBlock.owned
            onClicked: root.editStop(stopBlock.key, undefined)
          }
        }

        UmbrielFieldColor {
          Layout.fillWidth: true
          enabled: root.editable && root.paletteEditing && !stopBlock.owned
          field: ({
            "effectiveValue": stopBlock.hasOverride ? root.draft.colors[stopBlock.key] : root.effectiveStops[stopBlock.key],
            "hasValue": stopBlock.hasOverride,
            "label": stopBlock.label,
            "edited": function(value) {
              root.editStop(stopBlock.key, value);
            }
          })
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: stopBlock.owned
          text: I18n.tr("panels.umbriel.border-gradient.stopOwned", {
            "owner": root.stopOwner(stopBlock.key) || I18n.tr("panels.umbriel.border-gradient.externalOwner")
          })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeXS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.directionTitle")
    color: Luminous.accent
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.directionHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    Repeater {
      model: root.directionModel

      delegate: NButton {
        id: directionButton

        required property var modelData
        readonly property bool selected: directionButton.modelData.selected

        text: directionButton.modelData.name
        icon: directionButton.modelData.icon
        fontSize: Style.fontSizeS
        iconSize: Style.fontSizeM
        buttonRadius: Style.iRadiusM
        backgroundColor: directionButton.selected
          ? HydraColor.mPrimary
          : Style.materialFill(HydraColor.mSurfaceContainerHigh)
        textColor: directionButton.selected
          ? HydraColor.mOnPrimary
          : HydraColor.mOnSurfaceVariant
        textHoverColor: directionButton.textColor
        enabled: root.presetEditable
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.checked: directionButton.selected
        onClicked: root.setDirection(directionButton.modelData.key)
      }
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.tuningTitle")
    color: Luminous.accent
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.border-gradient.paddingLabel")
      description: I18n.tr("panels.umbriel.border-gradient.paddingDescription")
      from: 0
      to: 1024
      stepSize: 1
      value: root.paddingValue
      text: String(Math.round(value)) + " px"
      enabled: root.presetEditable
      onMoved: value => root.setPadding(value)
    }

    NValueSlider {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.border-gradient.speedLabel")
      description: I18n.tr("panels.umbriel.border-gradient.speedDescription")
      from: 0
      to: 10
      stepSize: 0.1
      value: root.speedValue
      text: Number(value).toFixed(1) + "×"
      enabled: root.presetEditable
      onMoved: value => root.setSpeed(value)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.border-gradient.animatedLabel")
      description: I18n.tr("panels.umbriel.border-gradient.animatedDescription")
      checked: root.animatedValue
      enabled: root.presetEditable
      onToggled: checked => root.setAnimated(checked)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.border-gradient.bloomLabel")
      description: I18n.tr("panels.umbriel.border-gradient.bloomDescription")
      checked: root.lightEnabled
      enabled: root.presetEditable
      onToggled: checked => root.setBloom(checked)
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: root.lightEnabled
      label: I18n.tr("panels.umbriel.border-gradient.bloomIntensityLabel")
      description: I18n.tr("panels.umbriel.border-gradient.bloomIntensityDescription")
      from: 0
      to: 4
      stepSize: 0.05
      value: root.lightIntensity
      text: Number(value).toFixed(2)
      enabled: root.presetEditable
      onMoved: value => root.setBloomField("intensity", Number(Number(value).toFixed(2)))
    }

    NValueSlider {
      Layout.fillWidth: true
      visible: root.lightEnabled
      label: I18n.tr("panels.umbriel.border-gradient.bloomSpreadLabel")
      description: I18n.tr("panels.umbriel.border-gradient.bloomSpreadDescription")
      from: 1
      to: 256
      stepSize: 1
      value: root.lightSpread
      text: String(Math.round(value)) + " px"
      enabled: root.presetEditable
      onMoved: value => root.setBloomField("spread", Math.round(value))
    }
  }

  Flow {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NButton {
      text: root.gradientActive
        ? I18n.tr("panels.umbriel.border-gradient.disableButton")
        : I18n.tr("panels.umbriel.border-gradient.applyButton")
      icon: root.gradientActive ? "x" : "check"
      outlined: root.gradientActive
      enabled: root.editable && !root.borderLocked
      onClicked: root.toggleGradient()
    }

    NButton {
      text: root.validating
        ? I18n.tr("panels.umbriel.border-gradient.validating")
        : I18n.tr("panels.umbriel.border-gradient.validateButton")
      icon: "list-check"
      outlined: true
      enabled: root.store.loaded && !root.validating
      onClicked: root.runValidation()
    }

    NButton {
      text: I18n.tr("panels.umbriel.border-gradient.openWindowRules")
      icon: "window"
      outlined: true
      onClicked: root.openWindowRules()
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.windowRulesHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.borderLocked
    text: I18n.tr("panels.umbriel.border-gradient.borderOwned", {
      "owner": root.borderOwner || I18n.tr("panels.umbriel.border-gradient.externalOwner")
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
    visible: root.presetOwned
    text: I18n.tr("panels.umbriel.border-gradient.presetOwned", {
      "owner": root.presetOwner || I18n.tr("panels.umbriel.border-gradient.externalInclude")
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
    visible: root.actionError !== ""
    text: root.actionError
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.actionNotice !== ""
    text: root.actionNotice
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.validationTitle")
    color: Luminous.accent
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightSemiBold
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.Heading
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    text: I18n.tr("panels.umbriel.border-gradient.validationHint")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Rectangle {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.validationStatus !== ""
    implicitHeight: validationContent.implicitHeight + Style.marginM * 2
    radius: Math.max(0, Luminous.radius - Style.borderS)
    color: Luminous.surface
    border.width: Style.borderS
    border.color: root.validationStatus === "valid"
      ? Qt.alpha(HydraColor.mPrimary, 0.45)
      : Qt.alpha(HydraColor.mError, 0.45)

    ColumnLayout {
      id: validationContent

      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.marginM
      spacing: Style.marginXS

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          icon: root.validationStatus === "valid" ? "check" : "alert-circle"
          color: root.validationStatus === "valid" ? Luminous.accent : HydraColor.mError
          pointSize: Style.fontSizeM
          Layout.alignment: Qt.AlignTop
          Accessible.ignored: true
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.validationMessage
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      Repeater {
        model: root.validationDiagnostics

        delegate: RowLayout {
          id: validationDiagnosticRow

          required property var modelData
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NIcon {
            icon: validationDiagnosticRow.modelData.severity === "error" ? "alert-circle" : "info"
            color: validationDiagnosticRow.modelData.severity === "error"
              ? HydraColor.mError : HydraColor.mTertiary
            pointSize: Style.fontSizeS
            Layout.alignment: Qt.AlignTop
            Accessible.ignored: true
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: validationDiagnosticRow.modelData.message
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: root.validationDiagnosticLocation(validationDiagnosticRow.modelData) !== ""
              text: root.validationDiagnosticLocation(validationDiagnosticRow.modelData)
              color: HydraColor.mOnSurfaceVariant
              pointSize: Style.fontSizeXS
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
            }
          }
        }
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("panels.umbriel.border-gradient.validationTempNote")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
}
