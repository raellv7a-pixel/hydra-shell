pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var draft: UmbrielStudioStore.draft
  readonly property string path: field ? String(field.descriptor.path || "") : ""
  readonly property string kind: {
    if (path.indexOf("animation.") === 0) return "animation";
    if (path.endsWith(".backdrop_effect")) return "backdrop";
    if (path.endsWith(".overlay")) return "window";
    if (path.endsWith("border") || path.indexOf("border_effect") >= 0) return "border";
    if (path.endsWith("window_effect") || path === "effects.window") return "window";
    if (path.indexOf("screen") >= 0) return "screen";
    if (path.indexOf("cursor") >= 0) return "cursor";
    return "";
  }
  readonly property bool allowPools: path.indexOf("animation.") !== 0 && path !== "animation" &&
    !path.endsWith(".backdrop_effect") && !path.endsWith(".overlay")
  readonly property bool allowOff: (path.indexOf("window_rule[].") === 0 || path.indexOf("output.<name>.") === 0) &&
    path.endsWith("_effect")
  readonly property string currentText: field && field.effectiveValue !== undefined && field.effectiveValue !== null
    ? String(field.effectiveValue) : ""
  readonly property var currentPreset: {
    const presets = root.draft && root.draft.effects && root.draft.effects.preset;
    if (!presets || typeof presets !== "object" || root.currentText === "" || root.currentText === "off")
      return null;
    const preset = presets[root.currentText];
    return preset && typeof preset === "object" ? preset : null;
  }
  readonly property bool currentPresetMissingShader: root.currentPreset !== null &&
    String(root.currentPreset.shader || "") === ""

  function availableItems() {
    const items = [];
    const presets = root.draft && root.draft.effects && root.draft.effects.preset;
    if (presets && typeof presets === "object") {
      for (const name of Object.keys(presets)) {
        const preset = presets[name];
        if (!preset || typeof preset !== "object") continue;
        if (preset.kind === root.kind)
          items.push({ key: name, name: name, pool: false });
      }
    }
    if (root.allowPools) {
      const pools = root.draft && root.draft.effects && root.draft.effects.pool;
      if (pools && typeof pools === "object") {
        for (const name of Object.keys(pools)) {
          const pool = pools[name];
          if (!pool || typeof pool !== "object") continue;
          if (pool.kind === root.kind)
            items.push({ key: name, name: name, pool: true });
        }
      }
    }
    return items;
  }

  readonly property var available: root.availableItems()

  readonly property var model: {
    const items = [];
    if (root.currentText === "" && !(root.field && root.field.hasValue) && (!root.field || root.field.fallback === undefined))
      items.push({ key: "__unset__", name: I18n.tr("studioFields.ui.inherit") });
    else if (root.currentText === "")
      items.push({ key: "", name: I18n.tr("studioFields.ui.none") });
    if (root.allowOff)
      items.push({ key: "off", name: I18n.tr("studioFields.ui.effectOff") });
    for (const item of root.available)
      items.push({
        key: item.key,
        name: item.pool ? (item.name + " · " + I18n.tr("studioFields.ui.pool")) : item.name
      });
    if (root.currentText !== "" && root.currentText !== "off" &&
        !root.available.some(item => item.key === root.currentText)) {
      items.push({ key: root.currentText, name: root.currentText });
    }
    if (root.currentText === "off" && !root.allowOff)
      items.push({ key: "off", name: I18n.tr("studioFields.ui.effectOff") });
    return items;
  }

  readonly property string currentKey: {
    if (root.currentText === "" && !(root.field && root.field.hasValue) && (!root.field || root.field.fallback === undefined)) return "__unset__";
    return root.currentText;
  }

  NComboBox {
    Layout.fillWidth: true
    label: ""
    description: ""
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    model: root.model
    currentKey: root.currentKey
    placeholder: I18n.tr("studioFields.ui.none")
    onSelected: key => {
      if (!root.field) return;
      if (key === "__unset__")
        root.field.edited(undefined);
      else if (key === "")
        root.field.edited(undefined);
      else
        root.field.edited(key);
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.currentPresetMissingShader
    text: I18n.tr("studioFields.ui.effects.shaderMissing")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.available.length === 0 && root.currentText !== "off"
    text: I18n.tr("studioFields.ui.noEffectsForKind")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
