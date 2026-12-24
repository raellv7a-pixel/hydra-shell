pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielGeneralLogic.js" as Logic
import "UmbrielConfigListLogic.js" as ListLogic

// Explicit safe editor for [general].autostart in master config.toml when
// Hydra keybind provisioning added the Hydra startup entry. Only that array
// is rewritten; every other config value and comment is preserved.
ColumnLayout {
  id: root

  property string label: ""
  property string description: ""
  property string placeholder: ""
  property string addText: ""

  readonly property var store: UmbrielAutostartStore
  readonly property bool active: typeof CompositorService !== "undefined" && CompositorService.isUmbriel
  readonly property bool ready: root.active && root.store.loaded && !root.store.busy
  readonly property bool editable: root.ready && root.store.editable && root.store.provisioned
  readonly property bool loading: root.active && !root.store.loaded && root.store.error === ""
  readonly property bool working: root.store.busy && root.store.loaded
  readonly property bool wide: root.width >= Math.round(360 * Style.uiScaleRatio)
  readonly property var protectedCommands: root.store.protectedCommands || []
  readonly property var entries: root.editableEntries(root.store.pendingCommands, root.store.protectedCommands)
  readonly property bool studioAvailable: typeof UmbrielStudioStore !== "undefined"
  readonly property bool studioBusy: root.studioAvailable
    && (UmbrielStudioStore.busy || UmbrielStudioStore.transactionBusy
        || UmbrielStudioStore.outputPending || UmbrielIncludesStore.runningMode !== "")
  readonly property int previewLineLimit: 8
  readonly property int previewItemLimit: 80

  property string confirmMode: ""

  Layout.fillWidth: true
  spacing: Style.marginM

  Component.onCompleted: {
    if (!root.store.busy)
      root.store.refresh();
  }

  function editableEntries(list, protectedList) {
    const out = [];
    const commands = list || [];
    const protectedCommands = protectedList || [];
    for (let i = 0; i < commands.length; ++i) {
      const value = String(commands[i]);
      if (protectedCommands.indexOf(value) !== -1)
        continue;
      out.push({ "index": i, "value": value });
    }
    return out;
  }

  function addCommand() {
    if (!root.store.addCommand(newCommandInput.text))
      return;
    newCommandInput.text = "";
    if (newCommandInput.inputItem)
      newCommandInput.inputItem.forceActiveFocus();
  }

  function removeCommand(index) {
    root.store.removeCommand(index);
  }

  function previewValue(value) {
    return ListLogic.shorten(value, root.previewItemLimit);
  }

  function previewLines(lines) {
    const all = lines || [];
    if (all.length <= root.previewLineLimit)
      return all.join("\n");
    const hidden = all.length - (root.previewLineLimit - 1);
    return all.slice(0, root.previewLineLimit - 1).join("\n") + "\n"
      + I18n.tr("panels.umbriel.autostart.change-more", { "count": String(hidden) });
  }

  function changesFor(before, after) {
    const lines = [];
    const oldList = before || [];
    const newList = after || [];
    if (ListLogic.orderChanged(oldList, newList)) {
      lines.push(I18n.tr("panels.umbriel.autostart.change-order", {
        "count": String(newList.length),
        "order": ListLogic.formatOrder(newList)
      }));
    }
    for (const command of newList) {
      if (oldList.indexOf(command) === -1) {
        lines.push(I18n.tr("panels.umbriel.autostart.change-add", {
          "command": root.previewValue(command)
        }));
      }
    }
    for (const command of oldList) {
      if (newList.indexOf(command) === -1) {
        lines.push(I18n.tr("panels.umbriel.autostart.change-remove", {
          "command": root.previewValue(command)
        }));
      }
    }
    if (lines.length === 0)
      lines.push(I18n.tr("panels.umbriel.autostart.change-none"));
    return root.previewLines(lines);
  }

  function askApply() {
    if (!root.store.canApply || root.studioBusy)
      return;
    root.confirmMode = "apply";
    confirmDialog.ask(
      I18n.tr("panels.umbriel.autostart.confirm-apply-title"),
      I18n.tr("panels.umbriel.autostart.confirm-apply-body", {
        "master": root.store.masterFile,
        "changes": root.changesFor(root.store.committedCommands, root.store.pendingCommands)
      }),
      I18n.tr("panels.umbriel.autostart.confirm-apply-action"),
      true);
  }

  function askUndo() {
    if (!root.store.canUndo || !root.store.previousCommands || root.studioBusy)
      return;
    root.confirmMode = "undo";
    confirmDialog.ask(
      I18n.tr("panels.umbriel.autostart.confirm-undo-title"),
      I18n.tr("panels.umbriel.autostart.confirm-undo-body", {
        "master": root.store.masterFile,
        "changes": root.changesFor(root.store.committedCommands, root.store.previousCommands)
      }),
      I18n.tr("panels.umbriel.autostart.confirm-undo-action"),
      true);
  }

  function performConfirmed() {
    const mode = root.confirmMode;
    root.confirmMode = "";
    if (mode === "undo" && root.store.canUndo && !root.studioBusy) {
      root.store.applyPrevious();
    } else if (mode === "apply" && root.store.canApply && !root.studioBusy) {
      root.store.apply();
    }
  }

  NLabel {
    Layout.fillWidth: true
    label: root.label
    description: root.description
  }

  NText {
    Layout.fillWidth: true
    visible: !root.active
    text: I18n.tr("panels.umbriel.autostart.unavailable")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.loading || root.working

    NBusyIndicator {
      running: root.loading || root.working
      size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
    }

    NText {
      Layout.fillWidth: true
      text: root.store.runningMode !== ""
        ? I18n.tr("panels.umbriel.autostart.working")
        : I18n.tr("panels.umbriel.autostart.loading")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.store.error !== ""

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: root.store.error
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }

    NButton {
      text: I18n.tr("panels.umbriel.autostart.refresh")
      icon: "refresh"
      outlined: true
      backgroundColor: HydraColor.mPrimary
      enabled: !root.store.busy && root.active
      onClicked: root.store.refresh()
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.active && root.store.loaded && !root.store.editable

    NSettingsIcon {
      icon: "shield-lock"
      size: Math.round(20 * Style.uiScaleRatio)
      color: HydraColor.mTertiary
      Layout.alignment: Qt.AlignTop
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.umbriel.autostart.read-only", {
                      "reason": root.store.unsupportedReason === "general.autostart"
                        ? I18n.tr("panels.umbriel.master-editor.unsupported")
                        : root.store.unsupportedReason || I18n.tr("panels.umbriel.master-editor.unprovisioned")
                    })
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      Layout.alignment: Qt.AlignTop
      text: I18n.tr("panels.umbriel.autostart.refresh")
      icon: "refresh"
      outlined: true
      backgroundColor: HydraColor.mPrimary
      enabled: !root.store.busy && root.active
      onClicked: root.store.refresh()
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.store.message !== "" && root.store.error === ""
    text: root.store.message
    color: HydraColor.mPrimary
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.editable && root.store.dirty
    text: I18n.tr("panels.umbriel.autostart.pending-hint")
    color: HydraColor.mTertiary
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.editable && root.studioBusy
    text: I18n.tr("panels.umbriel.autostart.studio-busy-hint")
    color: HydraColor.mTertiary
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.editable
    text: I18n.tr("panels.umbriel.autostart.description")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.editable && root.protectedCommands.length > 0

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.autostart.protected-title")
      color: HydraColor.mPrimary
      pointSize: Style.fontSizeS
      font.weight: Style.fontWeightSemiBold
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.protectedCommands

      delegate: RowLayout {
        required property var modelData

        Layout.fillWidth: true
        spacing: Style.marginS

        NIcon {
          icon: "lock"
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeM
          Layout.alignment: Qt.AlignTop
          Accessible.ignored: true
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: String(modelData)
          color: HydraColor.mOnSurface
          family: Settings.data.ui.fontFixed
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WrapAnywhere
          elide: Text.ElideNone
        }

        NText {
          Layout.alignment: Qt.AlignTop
          text: I18n.tr("panels.umbriel.autostart.protected-badge")
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeXS
          wrapMode: Text.NoWrap
        }
      }
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.autostart.protected-description")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.editable && root.entries.length === 0
    text: I18n.tr("panels.umbriel.autostart.empty")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.editable && root.entries.length > 0

    Repeater {
      model: root.entries

      delegate: GridLayout {
        id: itemRow
        required property var modelData
        readonly property bool rowReady: root.editable

        Layout.fillWidth: true
        columns: root.wide ? 2 : 1
        columnSpacing: Style.marginS
        rowSpacing: Style.marginS

        NTextInput {
          id: itemInput
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          enabled: itemRow.rowReady
          label: ""
          description: ""
          placeholderText: root.placeholder
          fontFamily: Settings.data.ui.fontFixed
          inputMethodHints: Qt.ImhNone
          Component.onCompleted: {
            text = String(itemRow.modelData.value);
            if (inputItem)
              inputItem.Accessible.name = root.label + " " + String(itemRow.modelData.index + 1);
          }
          onEditingFinished: {
            const original = String(itemRow.modelData.value);
            const normalized = Logic.trimmed(text);
            text = normalized;
            if (!root.store.updateCommand(itemRow.modelData.index, normalized))
              text = original;
          }
        }

        NIconButton {
          Layout.alignment: root.wide ? Qt.AlignVCenter : Qt.AlignRight
          icon: "trash"
          tooltipText: I18n.tr("studioFields.ui.removeItem")
          enabled: itemRow.rowReady
          onClicked: root.removeCommand(itemRow.modelData.index)
        }
      }
    }
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.wide ? 2 : 1
    columnSpacing: Style.marginS
    rowSpacing: Style.marginS
    visible: root.editable

    NTextInput {
      id: newCommandInput
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      label: ""
      description: ""
      placeholderText: root.placeholder
      fontFamily: Settings.data.ui.fontFixed
      inputMethodHints: Qt.ImhNone
      onAccepted: root.addCommand()
      Component.onCompleted: {
        if (inputItem)
          inputItem.Accessible.name = root.addText;
      }
    }

    NButton {
      text: root.addText
      icon: "plus"
      outlined: true
      Layout.fillWidth: !root.wide
      Layout.alignment: root.wide ? Qt.AlignVCenter : Qt.AlignRight
      enabled: root.editable && newCommandInput.text.trim() !== ""
      onClicked: root.addCommand()
    }
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.ready && root.store.editable && root.store.provisioned

    NButton {
      text: I18n.tr("panels.umbriel.autostart.refresh")
      icon: "refresh"
      outlined: true
      backgroundColor: HydraColor.mPrimary
      enabled: root.ready
      onClicked: root.store.refresh()
    }

    NButton {
      text: I18n.tr("panels.umbriel.autostart.revert")
      icon: "restore"
      outlined: true
      backgroundColor: HydraColor.mOnSurfaceVariant
      enabled: root.store.canRevert
      onClicked: root.store.revert()
    }

    NButton {
      text: I18n.tr("panels.umbriel.autostart.undo")
      icon: "restore"
      outlined: true
      backgroundColor: HydraColor.mTertiary
      visible: root.store.previousCommands !== null
      enabled: root.store.canUndo && !root.studioBusy
      onClicked: root.askUndo()
    }

    NButton {
      text: I18n.tr("panels.umbriel.autostart.apply")
      icon: "check"
      backgroundColor: HydraColor.mPrimary
      enabled: root.store.canApply && !root.studioBusy
      onClicked: root.askApply()
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.ready && root.store.editable && root.store.provisioned
    text: I18n.tr("panels.umbriel.autostart.security-note")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  UmbrielAccessConfirmDialog {
    id: confirmDialog
    cancelLabel: I18n.tr("panels.umbriel.autostart.cancel")
    onConfirmed: root.performConfirmed()
    onCancelled: root.confirmMode = ""
  }
}
