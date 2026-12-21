pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielFieldAnimation.js" as Animation

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var draft: UmbrielStudioStore.draft
  readonly property string effectiveText: field && field.effectiveValue !== undefined && field.effectiveValue !== null
    ? String(field.effectiveValue).trim() : ""
  readonly property string kind: Animation.curveKind(root.effectiveText, root.draft)

  function curveLabel(name) {
    const token = Schema.sanitizeToken(name);
    const key = "studioFields.curves." + token;
    return I18n.hasTranslation(key) ? I18n.tr(key) : Schema.humanize(name);
  }

  readonly property var model: {
    const items = [];
    if (root.effectiveText === "" && !(root.field && root.field.hasValue))
      items.push({ key: "__unset__", name: I18n.tr("studioFields.ui.automatic") });
    for (const name of Animation.BUILTIN_CURVES)
      items.push({ key: "b:" + name, name: root.curveLabel(name) });
    for (const name of Animation.bezierNames(root.draft))
      items.push({ key: "z:" + name, name: I18n.tr("studioFields.ui.curveNamedBezier", { "name": name }) });
    for (const name of Animation.springNames(root.draft))
      items.push({ key: "s:" + name, name: I18n.tr("studioFields.ui.curveNamedSpring", { "name": name }) });
    items.push({ key: "__bezier__", name: I18n.tr("studioFields.ui.curveCustomBezier") });
    items.push({ key: "__spring__", name: I18n.tr("studioFields.ui.curveCustomSpring") });
    if (root.kind === "unknown" && root.effectiveText !== "")
      items.push({ key: "raw:" + root.effectiveText, name: I18n.tr("studioFields.ui.currentCustomValue", { "value": root.effectiveText }) });
    return items;
  }

  readonly property string currentKey: {
    if (root.kind === "empty") return root.effectiveText === "" && !(root.field && root.field.hasValue) ? "__unset__" : "";
    if (root.kind === "builtin") return "b:" + root.effectiveText.toLowerCase();
    if (root.kind === "named-bezier") {
      const found = Animation.bezierNames(root.draft).find(name => name.toLowerCase() === root.effectiveText.toLowerCase());
      return "z:" + (found || root.effectiveText);
    }
    if (root.kind === "named-spring") {
      const found = Animation.springNames(root.draft).find(name => name.toLowerCase() === root.effectiveText.toLowerCase());
      return "s:" + (found || root.effectiveText);
    }
    if (root.kind === "inline-bezier") return "__bezier__";
    if (root.kind === "inline-spring") return "__spring__";
    return "raw:" + root.effectiveText;
  }

  function formatBezier(values) {
    return values.map(value => String(Number(Number(value).toFixed(3)))).join(", ");
  }

  function formatSpring(damping, stiffness) {
    return "spring:" + Number(Number(damping).toFixed(2)) + "," + Math.round(Number(stiffness));
  }

  NComboBox {
    Layout.fillWidth: true
    label: ""
    description: ""
    minimumWidth: Math.round(240 * Style.uiScaleRatio)
    popupHeight: 280
    model: root.model
    currentKey: root.currentKey
    onSelected: key => {
      if (!root.field) return;
      if (key === "__unset__") {
        root.field.edited(undefined);
      } else if (key.startsWith("b:")) {
        root.field.edited(key.slice(2));
      } else if (key.startsWith("z:")) {
        root.field.edited(key.slice(2));
      } else if (key.startsWith("s:")) {
        root.field.edited(key.slice(2));
      } else if (key === "__bezier__") {
        const current = Animation.parseBezierString(root.effectiveText) || [0.25, 0.1, 0.25, 1];
        root.field.edited(root.formatBezier(current));
      } else if (key === "__spring__") {
        const current = Animation.parseSpringString(root.effectiveText) || { damping: 1, stiffness: 900 };
        root.field.edited(root.formatSpring(current.damping, current.stiffness));
      }
    }
  }

  UmbrielFieldBezierControls {
    visible: root.kind === "inline-bezier"
    values: Animation.parseBezierString(root.effectiveText) || [0.25, 0.1, 0.25, 1]
    onChanged: values => {
      if (root.field) root.field.edited(root.formatBezier(values));
    }
  }

  UmbrielFieldSpringControls {
    visible: root.kind === "inline-spring"
    damping: {
      const parsed = Animation.parseSpringString(root.effectiveText);
      return parsed ? parsed.damping : 1;
    }
    stiffness: {
      const parsed = Animation.parseSpringString(root.effectiveText);
      return parsed ? parsed.stiffness : 900;
    }
    onChanged: (damping, stiffness) => {
      if (root.field) root.field.edited(root.formatSpring(damping, stiffness));
    }
  }
}
