pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielConfigListLogic.js" as ListLogic

ColumnLayout {
  id: root

  readonly property var store: UmbrielIncludesStore
  readonly property bool active: typeof CompositorService !== "undefined" && CompositorService.isUmbriel
  readonly property bool ready: root.active && root.store.loaded && !root.store.busy
  readonly property bool canEdit: root.ready && root.store.editable
  readonly property bool loading: root.active && !root.store.loaded && root.store.error === ""
  readonly property bool working: root.store.busy && root.store.loaded
  readonly property var requiredRows: root.rowsFor(root.store.pendingRequired, true)
  readonly property var optionalRows: root.rowsFor(root.store.pendingOptional, false)
  readonly property bool studioAvailable: typeof UmbrielStudioStore !== "undefined"
  readonly property bool studioBusy: root.studioAvailable
    && (UmbrielStudioStore.busy || UmbrielStudioStore.transactionBusy
        || UmbrielStudioStore.outputPending || UmbrielAutostartStore.runningMode !== "")
  readonly property int previewLineLimit: 8
  readonly property int previewItemLimit: 80

  property string confirmMode: ""

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: {
    if (!root.store.busy)
      root.store.refresh();
  }

  function rowsFor(paths, required) {
    return (paths || []).map(path => {
      const value = String(path);
      const entry = root.store.committedEntry(value);
      return {
        "path": value,
        "managed": entry ? entry.managed === true : root.store.looksManaged(value),
        "exists": entry ? entry.exists === true : null,
        "added": entry === null,
        "required": required
      };
    });
  }

  function rowStatus(row) {
    const parts = [];
    if (row.managed)
      parts.push(I18n.tr("panels.umbriel.includes.managed-badge"));
    else if (row.added)
      parts.push(I18n.tr("panels.umbriel.includes.new-badge"));
    if (row.exists === false)
      parts.push(I18n.tr("panels.umbriel.includes.missing-badge"));
    return parts.join(" · ");
  }

  function rowStatusColor(row) {
    if (row.required && row.exists === false)
      return HydraColor.mError;
    if (row.managed)
      return HydraColor.mPrimary;
    if (row.added)
      return HydraColor.mTertiary;
    return HydraColor.mOnSurfaceVariant;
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
      + I18n.tr("panels.umbriel.includes.change-more", { "count": String(hidden) });
  }

  function changesFor(required, optional) {
    const lines = [];
    const afterRequired = required || [];
    const afterOptional = optional || [];
    const beforeRequired = root.store.committedRequiredPaths;
    const beforeOptional = root.store.committedOptionalPaths;
    if (ListLogic.orderChanged(beforeRequired, afterRequired)) {
      lines.push(I18n.tr("panels.umbriel.includes.change-order-required", {
        "count": String(afterRequired.length),
        "order": ListLogic.formatOrder(afterRequired)
      }));
    }
    if (ListLogic.orderChanged(beforeOptional, afterOptional)) {
      lines.push(I18n.tr("panels.umbriel.includes.change-order-optional", {
        "count": String(afterOptional.length),
        "order": ListLogic.formatOrder(afterOptional)
      }));
    }
    for (const path of afterRequired) {
      if (beforeRequired.indexOf(path) === -1) {
        lines.push(I18n.tr("panels.umbriel.includes.change-add-required", {
          "path": root.previewValue(path)
        }));
      }
    }
    for (const path of beforeRequired) {
      if (afterRequired.indexOf(path) === -1) {
        lines.push(I18n.tr("panels.umbriel.includes.change-remove-required", {
          "path": root.previewValue(path)
        }));
      }
    }
    for (const path of afterOptional) {
      if (beforeOptional.indexOf(path) === -1) {
        lines.push(I18n.tr("panels.umbriel.includes.change-add-optional", {
          "path": root.previewValue(path)
        }));
      }
    }
    for (const path of beforeOptional) {
      if (afterOptional.indexOf(path) === -1) {
        lines.push(I18n.tr("panels.umbriel.includes.change-remove-optional", {
          "path": root.previewValue(path)
        }));
      }
    }
    if (lines.length === 0)
      lines.push(I18n.tr("panels.umbriel.includes.change-none"));
    return root.previewLines(lines);
  }

  function addRequired() {
    if (root.store.addPath(requiredInput.text, true))
      requiredInput.text = "";
  }

  function addOptional() {
    if (root.store.addPath(optionalInput.text, false))
      optionalInput.text = "";
  }

  function askApply() {
    if (!root.store.canApply || root.studioBusy)
      return;
    const required = root.store.pendingRequired.slice();
    const optional = root.store.pendingOptional.slice();
    root.confirmMode = "apply";
    confirmDialog.ask(
      I18n.tr("panels.umbriel.includes.confirm-apply-title"),
      I18n.tr("panels.umbriel.includes.confirm-apply-body", {
        "master": root.store.masterFile,
        "changes": root.changesFor(required, optional)
      }),
      I18n.tr("panels.umbriel.includes.confirm-apply-action"),
      true);
  }

  function askUndo() {
    if (!root.store.canUndo || !root.store.previousLists || root.studioBusy)
      return;
    const required = root.store.previousLists.required.slice();
    const optional = root.store.previousLists.optional.slice();
    root.confirmMode = "undo";
    confirmDialog.ask(
      I18n.tr("panels.umbriel.includes.confirm-undo-title"),
      I18n.tr("panels.umbriel.includes.confirm-undo-body", {
        "master": root.store.masterFile,
        "changes": root.changesFor(required, optional)
      }),
      I18n.tr("panels.umbriel.includes.confirm-undo-action"),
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

  NSettingsSection {
    title: I18n.tr("panels.umbriel.includes.title")
    description: I18n.tr("panels.umbriel.includes.description")
    icon: "files"

    NText {
      Layout.fillWidth: true
      visible: !root.active
      text: I18n.tr("panels.umbriel.includes.unavailable")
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
          ? I18n.tr("panels.umbriel.includes.working")
          : I18n.tr("panels.umbriel.includes.loading")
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
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.AlertMessage
      }

      NButton {
        text: I18n.tr("panels.umbriel.includes.refresh")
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
      visible: root.store.loaded && !root.store.editable

      NSettingsIcon {
        icon: "shield-lock"
        size: Math.round(20 * Style.uiScaleRatio)
        color: HydraColor.mTertiary
        Layout.alignment: Qt.AlignTop
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("panels.umbriel.includes.read-only", {
                        "reason": root.store.unsupportedReason
                      })
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        Layout.alignment: Qt.AlignTop
        text: I18n.tr("panels.umbriel.includes.refresh")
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
      visible: root.store.loaded && root.store.editable && root.store.dirty
      text: I18n.tr("panels.umbriel.includes.pending-hint")
      color: HydraColor.mTertiary
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.store.loaded && root.store.editable && root.studioBusy
      text: I18n.tr("panels.umbriel.includes.studio-busy-hint")
      color: HydraColor.mTertiary
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.ready && root.store.editable

      NButton {
        text: I18n.tr("panels.umbriel.includes.refresh")
        icon: "refresh"
        outlined: true
        backgroundColor: HydraColor.mPrimary
        enabled: root.ready
        onClicked: root.store.refresh()
      }

      NButton {
        text: I18n.tr("panels.umbriel.includes.revert")
        icon: "restore"
        outlined: true
        backgroundColor: HydraColor.mOnSurfaceVariant
        enabled: root.store.canRevert
        onClicked: root.store.revert()
      }

      NButton {
        text: I18n.tr("panels.umbriel.includes.undo")
        icon: "restore"
        outlined: true
        backgroundColor: HydraColor.mTertiary
        visible: root.store.previousLists !== null
        enabled: root.store.canUndo && !root.studioBusy
        onClicked: root.askUndo()
      }

      NButton {
        text: I18n.tr("panels.umbriel.includes.apply")
        icon: "check"
        backgroundColor: HydraColor.mPrimary
        enabled: root.store.canApply && !root.studioBusy
        onClicked: root.askApply()
      }
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.includes.security-note")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.includes.reload-note")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.umbriel.includes.required-title")
    description: I18n.tr("panels.umbriel.includes.required-description")
    icon: "file-text"
    visible: root.active && (root.store.loaded || root.store.error !== "")

    NText {
      Layout.fillWidth: true
      visible: root.store.loaded && root.requiredRows.length === 0
      text: I18n.tr("panels.umbriel.includes.empty-required")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.requiredRows

      delegate: Rectangle {
        id: requiredRowCard
        required property var modelData

        Layout.fillWidth: true
        implicitHeight: requiredRowContent.implicitHeight + Style.marginM * 2
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
        border.width: 0

        RowLayout {
          id: requiredRowContent
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginM

          NIcon {
            icon: requiredRowCard.modelData.managed ? "lock" : "file-text"
            color: requiredRowCard.modelData.managed ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeM
            Layout.alignment: Qt.AlignTop
            Accessible.ignored: true
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: requiredRowCard.modelData.path
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
            }

            NText {
              id: requiredStatusText
              Layout.fillWidth: true
              visible: requiredStatusText.text !== ""
              text: root.rowStatus(requiredRowCard.modelData)
              color: root.rowStatusColor(requiredRowCard.modelData)
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          NIconButton {
            visible: root.active && root.store.editable && !requiredRowCard.modelData.managed
            icon: "arrow-right"
            tooltipText: I18n.tr("panels.umbriel.includes.move-optional-tooltip", {
                                   "path": requiredRowCard.modelData.path
                                 })
            enabled: root.canEdit
            onClicked: root.store.movePath(requiredRowCard.modelData.path, true)
          }

          NIconButton {
            visible: root.active && root.store.editable && !requiredRowCard.modelData.managed
            icon: "trash"
            tooltipText: I18n.tr("panels.umbriel.includes.remove-tooltip", {
                                   "path": requiredRowCard.modelData.path
                                 })
            enabled: root.canEdit
            onClicked: root.store.removePath(requiredRowCard.modelData.path, true)
          }
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.canEdit

      NTextInput {
        id: requiredInput
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.includes.add-required-label")
        description: I18n.tr("panels.umbriel.includes.add-required-description")
        placeholderText: I18n.tr("panels.umbriel.includes.add-placeholder")
        enabled: root.canEdit
        showClearButton: true
        onAccepted: root.addRequired()
      }

      NButton {
        Layout.alignment: Qt.AlignBottom
        text: I18n.tr("panels.umbriel.includes.add-required-action")
        icon: "plus"
        enabled: root.canEdit && requiredInput.text.trim() !== ""
        onClicked: root.addRequired()
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("panels.umbriel.includes.optional-title")
    description: I18n.tr("panels.umbriel.includes.optional-description")
    icon: "files"
    visible: root.active && (root.store.loaded || root.store.error !== "")

    NText {
      Layout.fillWidth: true
      visible: root.store.loaded && root.optionalRows.length === 0
      text: I18n.tr("panels.umbriel.includes.empty-optional")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.optionalRows

      delegate: Rectangle {
        id: optionalRowCard
        required property var modelData

        Layout.fillWidth: true
        implicitHeight: optionalRowContent.implicitHeight + Style.marginM * 2
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow
        border.width: 0

        RowLayout {
          id: optionalRowContent
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginM

          NIcon {
            icon: optionalRowCard.modelData.managed ? "lock" : "file-text"
            color: optionalRowCard.modelData.managed ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeM
            Layout.alignment: Qt.AlignTop
            Accessible.ignored: true
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: optionalRowCard.modelData.path
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              wrapMode: Text.WrapAnywhere
              elide: Text.ElideNone
            }

            NText {
              id: optionalStatusText
              Layout.fillWidth: true
              visible: optionalStatusText.text !== ""
              text: root.rowStatus(optionalRowCard.modelData)
              color: root.rowStatusColor(optionalRowCard.modelData)
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
          }

          NIconButton {
            visible: root.active && root.store.editable && !optionalRowCard.modelData.managed
            icon: "arrow-left"
            tooltipText: I18n.tr("panels.umbriel.includes.move-required-tooltip", {
                                   "path": optionalRowCard.modelData.path
                                 })
            enabled: root.canEdit
            onClicked: root.store.movePath(optionalRowCard.modelData.path, false)
          }

          NIconButton {
            visible: root.active && root.store.editable && !optionalRowCard.modelData.managed
            icon: "trash"
            tooltipText: I18n.tr("panels.umbriel.includes.remove-tooltip", {
                                   "path": optionalRowCard.modelData.path
                                 })
            enabled: root.canEdit
            onClicked: root.store.removePath(optionalRowCard.modelData.path, false)
          }
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.canEdit

      NTextInput {
        id: optionalInput
        Layout.fillWidth: true
        label: I18n.tr("panels.umbriel.includes.add-optional-label")
        description: I18n.tr("panels.umbriel.includes.add-optional-description")
        placeholderText: I18n.tr("panels.umbriel.includes.add-placeholder")
        enabled: root.canEdit
        showClearButton: true
        onAccepted: root.addOptional()
      }

      NButton {
        Layout.alignment: Qt.AlignBottom
        text: I18n.tr("panels.umbriel.includes.add-optional-action")
        icon: "plus"
        enabled: root.canEdit && optionalInput.text.trim() !== ""
        onClicked: root.addOptional()
      }
    }
  }

  UmbrielAccessConfirmDialog {
    id: confirmDialog
    cancelLabel: I18n.tr("panels.umbriel.includes.cancel")
    onConfirmed: root.performConfirmed()
    onCancelled: root.confirmMode = ""
  }
}
