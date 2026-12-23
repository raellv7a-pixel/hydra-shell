pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema
import "UmbrielFieldAnimation.js" as Animation
import "UmbrielCurveUtils.js" as Curve

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var draft: UmbrielStudioStore.draft
  readonly property var committed: UmbrielStudioStore.committed || ({})
  readonly property string fieldPath: root.field && root.field.descriptor ? String(root.field.descriptor.path || "") : ""
  readonly property bool editableNow: !root.field || (root.field.editable !== false && root.field.owned !== true)
  readonly property string effectiveText: field && field.effectiveValue !== undefined && field.effectiveValue !== null
    ? String(field.effectiveValue).trim() : ""
  readonly property string kind: Animation.curveKind(root.effectiveText, root.draft)
  readonly property var savedExpression: root.fieldPath !== "" ? Schema.valueAt(root.committed, root.fieldPath) : undefined
  readonly property bool expressionChanged: (root.field && root.field.hasValue ? root.field.explicitValue : undefined) !== root.savedExpression

  function restoreExpression() {
    if (root.field && root.editableNow)
      root.field.edited(root.savedExpression);
  }

  readonly property string savedText: {
    if (!root.field)
      return "";
    const direct = root.savedExpression;
    if (direct !== undefined && direct !== null && String(direct).trim() !== "")
      return String(direct).trim();
    const descriptor = root.field.descriptor;
    if (!descriptor)
      return "";
    if (descriptor.default !== undefined && descriptor.default !== null && String(descriptor.default).trim() !== "")
      return String(descriptor.default).trim();
    const inherited = Schema.inheritedValue(descriptor, root.committed, UmbrielStudioStore.options || []);
    if (inherited !== undefined && inherited !== null && String(inherited).trim() !== "")
      return String(inherited).trim();
    return "";
  }
  readonly property var savedBezierValues: {
    const parsed = Animation.parseBezierString(root.savedText);
    if (parsed) return parsed;
    const animation = root.committed && root.committed.animation;
    const map = animation && typeof animation === "object" ? animation.beziers : undefined;
    if (!map || typeof map !== "object") return null;
    const wanted = root.savedText.toLowerCase();
    for (const key of Object.keys(map)) {
      if (key.toLowerCase() !== wanted) continue;
      const values = map[key];
      return Array.isArray(values) && values.length === 4 ? values.map(Number) : null;
    }
    return null;
  }
  readonly property var savedSpringValues: {
    const parsed = Animation.parseSpringString(root.savedText);
    if (parsed) return parsed;
    const animation = root.committed && root.committed.animation;
    const map = animation && typeof animation === "object" ? animation.springs : undefined;
    if (!map || typeof map !== "object") return null;
    const wanted = root.savedText.toLowerCase();
    for (const key of Object.keys(map)) {
      if (key.toLowerCase() !== wanted) continue;
      const value = map[key];
      if (!value || typeof value !== "object") return null;
      const damping = Number(value.damping);
      const stiffness = Number(value.stiffness);
      return Number.isFinite(damping) && Number.isFinite(stiffness)
        ? { damping: damping, stiffness: stiffness } : null;
    }
    return null;
  }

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
    return Curve.formatBezierString(values);
  }

  function formatSpring(damping, stiffness) {
    return Curve.formatSpringString(damping, stiffness);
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
    editable: root.editableNow
    showPreview: root.kind === "inline-bezier"
    values: Animation.parseBezierString(root.effectiveText) || [0.25, 0.1, 0.25, 1]
    savedValues: root.savedBezierValues
    differsFromSaved: hasSaved && root.expressionChanged
    restoreExpression: root.restoreExpression
    onChanged: values => {
      if (root.field) root.field.edited(root.formatBezier(values));
    }
  }

  UmbrielFieldSpringControls {
    visible: root.kind === "inline-spring"
    editable: root.editableNow
    showPreview: root.kind === "inline-spring"
    damping: {
      const parsed = Animation.parseSpringString(root.effectiveText);
      return parsed ? parsed.damping : 1;
    }
    stiffness: {
      const parsed = Animation.parseSpringString(root.effectiveText);
      return parsed ? parsed.stiffness : 900;
    }
    savedDamping: root.savedSpringValues ? root.savedSpringValues.damping : undefined
    differsFromSaved: hasSaved && root.expressionChanged
    restoreExpression: root.restoreExpression
    savedStiffness: root.savedSpringValues ? root.savedSpringValues.stiffness : undefined
    onChanged: (damping, stiffness) => {
      if (root.field) root.field.edited(root.formatSpring(damping, stiffness));
    }
  }
}
