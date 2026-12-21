pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Item {
  id: root

  property var controller: null
  property var pad: ({})
  property int padIndex: 0
  property var diagnostics: ({})
  property var liveWindows: []
  property bool expanded: false
  property bool padsEditable: false
  property bool rulesEditable: false
  property bool bindsEditable: false
  property bool liveAvailable: false
  property bool liveReady: false
  property bool liveBusy: false

  property bool editingName: false
  property bool deleteConfirm: false
  property string renameError: ""

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: content.implicitHeight + Style.marginM * 2

  readonly property string padName: root.pad ? String(root.pad.name ?? "") : ""
  readonly property var safeDiag: root.diagnostics && typeof root.diagnostics === "object"
                                    ? root.diagnostics : ({})
  readonly property int appCount: Array.isArray(root.safeDiag.apps) ? root.safeDiag.apps.length : 0
  readonly property int liveMemberCount: {
    const name = root.padName;
    if (!name || !Array.isArray(root.liveWindows))
      return 0;
    let count = 0;
    for (let i = 0; i < root.liveWindows.length; i++) {
      const window = root.liveWindows[i];
      if (window && window.scratchpad === name)
        count++;
    }
    return count;
  }
  readonly property bool duplicateName: !!root.safeDiag.duplicateName
  readonly property bool hasWarnings: !!root.safeDiag.hasWarnings
  readonly property bool hasBlockingWarning: root.duplicateName ||
                                             (Array.isArray(root.safeDiag.duplicateApps) && root.safeDiag.duplicateApps.length > 0) ||
                                             (Array.isArray(root.safeDiag.conflictingApps) && root.safeDiag.conflictingApps.length > 0)
  readonly property int deleteRuleCount: {
    const apps = Array.isArray(root.safeDiag.apps) ? root.safeDiag.apps : [];
    let count = 0;
    for (let i = 0; i < apps.length; i++)
      count += Number(apps[i].count || 0);
    return count;
  }
  readonly property int deleteShortcutCount: Array.isArray(root.safeDiag.managedBindings)
                                              ? root.safeDiag.managedBindings.length : 0
  readonly property bool deleteHasExternal: {
    const rules = Array.isArray(root.safeDiag.externalRules) ? root.safeDiag.externalRules.length : 0;
    const binds = Array.isArray(root.safeDiag.externalKeybinds) ? root.safeDiag.externalKeybinds.length : 0;
    return rules > 0 || binds > 0;
  }
  readonly property var renameNotice: root.controller
                                       ? root.controller.noticeFor(root.padIndex, "rename")
                                       : ({
                                           "text": "",
                                           "error": false
                                         })

  onPadIndexChanged: {
    root.editingName = false;
    root.deleteConfirm = false;
    root.renameError = "";
  }

  function startRename() {
    if (!root.padsEditable)
      return;
    root.deleteConfirm = false;
    root.renameError = "";
    root.editingName = true;
    Qt.callLater(() => {
                   if (!root.editingName)
                     return;
                   renameInput.text = root.padName;
                   renameInput.inputItem.forceActiveFocus();
                   renameInput.inputItem.selectAll();
                 });
  }

  function cancelRename() {
    root.editingName = false;
    root.renameError = "";
  }

  function commitRename() {
    if (!root.editingName)
      return;
    const result = root.controller.renamePad(root.padIndex, renameInput.text);
    if (result && result.ok) {
      root.editingName = false;
      root.renameError = "";
      return;
    }
    root.renameError = result && result.message
                       ? result.message
                       : root.controller.errorText(result && result.error ? result.error : "missing");
  }

  function toggleDeleteConfirm() {
    if (!root.padsEditable)
      return;
    root.editingName = false;
    root.renameError = "";
    root.deleteConfirm = !root.deleteConfirm;
  }

  Rectangle {
    anchors.fill: parent
    radius: Style.radiusL
    color: HydraColor.mSurfaceContainerLow
  }

  ColumnLayout {
    id: content
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      NIcon {
        icon: "app-window"
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeL
        Layout.alignment: Qt.AlignTop
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: root.padName !== "" ? root.padName : I18n.tr("studioPads.unnamed")
          pointSize: Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: root.liveAvailable
                ? I18n.tr("studioPads.card-summary-windows", {
                            "apps": String(root.appCount),
                            "windows": String(root.liveMemberCount)
                          })
                : I18n.tr("studioPads.card-summary", {
                            "apps": String(root.appCount)
                          })
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        text: root.expanded ? I18n.tr("studioPads.collapse") : I18n.tr("studioPads.edit-pad")
        icon: "settings"
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSecondaryContainer
        textHoverColor: HydraColor.mOnSecondaryContainer
        onClicked: root.controller.toggleExpanded(root.padIndex)
      }

      NButton {
        visible: !root.editingName
        text: I18n.tr("studioPads.rename")
        icon: "edit"
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        enabled: root.padsEditable
        onClicked: root.startRename()
      }

      NButton {
        visible: !root.editingName
        text: I18n.tr("studioPads.delete")
        icon: "trash"
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mError
        hoverColor: HydraColor.mErrorContainer
        textHoverColor: HydraColor.mOnErrorContainer
        enabled: root.padsEditable
        onClicked: root.toggleDeleteConfirm()
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS
      visible: root.editingName

      NTextInput {
        id: renameInput
        Layout.fillWidth: true
        label: I18n.tr("studioPads.name-label")
        placeholderText: I18n.tr("studioPads.name-placeholder")
        enabled: root.padsEditable
        onAccepted: root.commitRename()
      }

      NText {
        visible: root.renameError !== ""
        Layout.fillWidth: true
        text: root.renameError
        pointSize: Style.fontSizeS
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: I18n.tr("studioPads.save-name")
          icon: "check"
          enabled: root.padsEditable && renameInput.text.trim() !== ""
          onClicked: root.commitRename()
        }

        NButton {
          text: I18n.tr("studioPads.cancel")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.cancelRename()
        }
      }
    }

    NText {
      visible: (root.renameNotice.text || "") !== ""
      Layout.fillWidth: true
      text: root.renameNotice.text || ""
      pointSize: Style.fontSizeS
      color: root.renameNotice.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS
      visible: root.deleteConfirm

      NText {
        Layout.fillWidth: true
        text: root.duplicateName
              ? I18n.tr("studioPads.delete-duplicate-warning", {
                          "pad": root.padName !== "" ? root.padName : I18n.tr("studioPads.unnamed")
                        })
              : I18n.tr("studioPads.delete-confirm", {
                          "pad": root.padName !== "" ? root.padName : I18n.tr("studioPads.unnamed"),
                          "rules": String(root.deleteRuleCount),
                          "shortcuts": String(root.deleteShortcutCount)
                        })
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        visible: !root.duplicateName && root.deleteHasExternal
        Layout.fillWidth: true
        text: I18n.tr("studioPads.delete-external-warning")
        pointSize: Style.fontSizeS
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          text: I18n.tr("studioPads.delete-confirm-action")
          icon: "trash"
          backgroundColor: HydraColor.mError
          textColor: HydraColor.mOnError
          enabled: root.padsEditable
          onClicked: {
            root.deleteConfirm = false;
            root.controller.deletePad(root.padIndex);
          }
        }

        NButton {
          text: I18n.tr("studioPads.cancel")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.deleteConfirm = false
        }
      }
    }

    NText {
      visible: root.hasWarnings
      Layout.fillWidth: true
      text: I18n.tr("studioPads.card-warning")
      pointSize: Style.fontSizeS
      color: root.hasBlockingWarning ? HydraColor.mError : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Loader {
      id: editorLoader
      Layout.fillWidth: true
      active: root.expanded && root.controller !== null
      visible: active
      sourceComponent: editorComponent
    }
  }

  Component {
    id: editorComponent

    UmbrielPadEditor {
      controller: root.controller
      pad: root.pad
      padIndex: root.padIndex
      diagnostics: root.diagnostics
      liveWindows: root.liveWindows
      padsEditable: root.padsEditable
      rulesEditable: root.rulesEditable
      bindsEditable: root.bindsEditable
      liveAvailable: root.liveAvailable
      liveReady: root.liveReady
      liveBusy: root.liveBusy
    }
  }
}
