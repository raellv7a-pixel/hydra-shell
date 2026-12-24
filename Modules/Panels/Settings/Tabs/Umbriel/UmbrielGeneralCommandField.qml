pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielGeneralLogic.js" as Logic

// Explicit single-line command field for events.lid_close and events.lid_open.
// Saving stores text only; Hydra Studio never executes or expands it.
ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property string placeholder: ""
  property var explicitValue
  property bool hasValue: false
  property var fallback
  property bool owned: false
  property string owner: ""
  property bool editable: true

  signal edited(var value)

  readonly property bool ready: root.editable && !root.owned
  readonly property string fallbackText: root.fallback === undefined || root.fallback === null
    ? ""
    : String(root.fallback)
  readonly property string effectiveText: {
    if (root.hasValue && root.explicitValue !== undefined && root.explicitValue !== null)
      return String(root.explicitValue);
    return root.fallbackText;
  }
  readonly property string ownerText: root.owned
    ? (root.owner !== "" ? I18n.tr("panels.umbriel.general.owned-by", { "owner": root.owner })
                         : I18n.tr("studioFields.ui.externallyManaged"))
    : ""

  property string errorText: ""

  Layout.fillWidth: true
  spacing: Style.marginM

  function errorMessage(reason) {
    if (reason === "control")
      return I18n.tr("panels.umbriel.general.error-control");
    return I18n.tr("panels.umbriel.general.error-empty");
  }

  function commit(raw) {
    const result = Logic.validateCommand(raw, true);
    if (!result.ok) {
      root.errorText = root.errorMessage(result.reason);
      input.text = root.effectiveText;
      return;
    }
    root.errorText = "";
    if (result.value === root.fallbackText) {
      if (root.hasValue)
        root.edited(undefined);
      input.text = result.value;
      return;
    }
    if (result.value === root.effectiveText) {
      input.text = result.value;
      return;
    }
    root.edited(result.value);
    input.text = result.value;
  }

  function reset() {
    root.errorText = "";
    root.edited(undefined);
    input.text = root.fallbackText;
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NLabel {
      Layout.fillWidth: true
      label: root.label
      description: root.description
    }

    NIconButton {
      visible: root.hasValue
      Layout.alignment: Qt.AlignTop
      baseSize: Style.baseWidgetSize * 0.8
      icon: "restore"
      tooltipText: I18n.tr("studioFields.ui.restoreDefault")
      enabled: root.ready
      onClicked: root.reset()
    }
  }

  NTextInput {
    id: input
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    enabled: root.ready
    label: ""
    description: ""
    placeholderText: root.placeholder
    fontFamily: Settings.data.ui.fontFixed
    inputMethodHints: Qt.ImhNone
    onEditingFinished: root.commit(text)
    Component.onCompleted: {
      text = root.effectiveText;
      inputItem.Accessible.name = root.label;
      inputItem.Accessible.description = root.description;
    }
  }

  Connections {
    target: root
    function onEffectiveTextChanged() {
      if (typeof input !== "undefined" && input && !input.inputItem.activeFocus)
        input.text = root.effectiveText;
    }
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: root.owned && root.ownerText !== ""
    text: root.ownerText
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: !root.owned && root.errorText !== ""
    text: root.errorText
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }
}
