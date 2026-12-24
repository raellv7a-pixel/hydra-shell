pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var field

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property string effectiveText: field && field.effectiveValue !== undefined && field.effectiveValue !== null
    ? String(field.effectiveValue) : "none"
  readonly property bool knownChoice: root.effectiveText === "none" || root.effectiveText === "edid"
  readonly property bool customFile: !root.knownChoice
  readonly property string baseName: {
    const parts = root.effectiveText.split("/");
    return parts.length > 0 ? parts[parts.length - 1] : root.effectiveText;
  }
  readonly property bool allowAutomatic: field && field.fallback === undefined && !field.hasValue

  function pickerDirectory() {
    if (root.effectiveText.charAt(0) === "/")
      return root.effectiveText.slice(0, root.effectiveText.lastIndexOf("/")) || "/";
    return Quickshell.env("HOME") || "/";
  }

  function openPicker() {
    if (!root.field)
      return;
    const directory = root.pickerDirectory();
    picker.currentPath = directory;
    picker.initialPath = directory;
    picker.openFilePicker();
  }

  readonly property var model: {
    const items = [];
    if (root.allowAutomatic)
      items.push({ key: "__auto__", name: I18n.tr("studioFields.ui.automatic") });
    items.push({
      key: "none",
      name: root.field ? root.field.choiceLabel("none") : I18n.tr("studioFields.choices.none")
    });
    items.push({
      key: "edid",
      name: root.field ? root.field.choiceLabel("edid") : I18n.tr("studioFields.choices.edid")
    });
    if (root.customFile) {
      const label = root.effectiveText === ""
        ? I18n.tr("panels.umbriel.output-studio.color-profile-empty")
        : I18n.tr("panels.umbriel.output-studio.color-profile-file", { "name": root.baseName });
      items.push({ key: root.effectiveText, name: label });
    }
    return items;
  }

  readonly property string currentKey: {
    if (root.allowAutomatic)
      return "__auto__";
    if (!root.knownChoice)
      return root.effectiveText;
    return root.effectiveText === "" ? "none" : root.effectiveText;
  }

  NComboBox {
    Layout.fillWidth: true
    label: ""
    description: ""
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    placeholder: I18n.tr("studioFields.choices.none")
    model: root.model
    currentKey: root.currentKey
    onSelected: key => {
      if (!root.field)
        return;
      if (key === "__auto__")
        root.field.edited(undefined);
      else
        root.field.edited(key);
    }
  }

  NButton {
    Layout.fillWidth: true
    outlined: true
    icon: "folder"
    text: I18n.tr("panels.umbriel.output-studio.color-profile-browse")
    onClicked: root.openPicker()
  }

  NText {
    Layout.fillWidth: true
    visible: root.customFile && root.effectiveText !== ""
    text: root.effectiveText
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
    elide: Text.ElideNone
  }

  NFilePicker {
    id: picker
    selectionMode: "files"
    nameFilters: ["*.icc", "*.icm", "*"]
    title: I18n.tr("panels.umbriel.output-studio.color-profile-picker-title")
    initialPath: Quickshell.env("HOME") || "/"
    onAccepted: paths => {
      if (root.field && paths && paths.length > 0)
        root.field.edited(String(paths[0]));
    }
  }
}
