pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "UmbrielPadLogic.js" as PadLogic
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var controller: null
  property var pad: ({})
  property int padIndex: 0
  property var diagnostics: ({})
  property bool padsEditable: false
  property bool bindsEditable: false
  property bool duplicateName: false

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginL

  readonly property bool padsOwned: root.controller ? root.controller.padsOwned : false
  readonly property bool bindsOwned: root.controller ? root.controller.bindsOwned : false
  readonly property var moveManaged: PadLogic.managedForCommand(root.diagnostics || ({}), "move")
  readonly property string moveCommand: PadLogic.commandForKind("move")
  readonly property var moveExternal: {
    const list = root.diagnostics && Array.isArray(root.diagnostics.externalKeybinds)
                 ? root.diagnostics.externalKeybinds : [];
    return list.filter(binding => binding && binding.command === root.moveCommand);
  }

  NSettingsSection {
    title: I18n.tr("studioPads.behavior-title")
    description: I18n.tr("studioPads.behavior-description")
    icon: "settings"

    NText {
      visible: root.padsOwned
      Layout.fillWidth: true
      text: I18n.tr("studioPads.pads-owned-section-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioPads.modal-label")
      description: I18n.tr("studioPads.modal-description")
      checked: root.pad ? (root.pad.modal ?? true) : true
      enabled: root.padsEditable
      onToggled: checked => root.controller.updatePadField(root.padIndex, "modal", checked ? undefined : false)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioPads.sticky-label")
      description: I18n.tr("studioPads.sticky-description")
      checked: root.pad ? (root.pad.sticky ?? false) : false
      enabled: root.padsEditable
      onToggled: checked => root.controller.updatePadField(root.padIndex, "sticky", checked ? true : undefined)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioPads.proportional-label")
      description: I18n.tr("studioPads.proportional-description")
      checked: root.pad ? (root.pad.proportional_size ?? false) : false
      enabled: root.padsEditable
      onToggled: checked => root.controller.updatePadField(root.padIndex, "proportional_size", checked ? true : undefined)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioPads.capture-label")
      description: I18n.tr("studioPads.capture-description")
      checked: root.pad ? (root.pad.capture_launches ?? true) : true
      enabled: root.padsEditable
      onToggled: checked => root.controller.updatePadField(root.padIndex, "capture_launches", checked ? undefined : false)
    }

    NToggle {
      Layout.fillWidth: true
      label: I18n.tr("studioPads.hide-empty-label")
      description: I18n.tr("studioPads.hide-empty-description")
      checked: root.pad ? (root.pad.hide_when_empty ?? false) : false
      enabled: root.padsEditable
      onToggled: checked => root.controller.updatePadField(root.padIndex, "hide_when_empty", checked ? true : undefined)
    }
  }

  NSettingsSection {
    title: I18n.tr("studioPads.layout-title")
    description: I18n.tr("studioPads.layout-description")
    icon: "layout-grid"

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioPads.layout-default-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielStudioFields {
      Layout.fillWidth: true
      enabled: root.padsEditable
      path: "scratchpad[].layout"
      values: root.pad && root.pad.layout ? root.pad.layout : ({})
      onEdited: (key, value) => root.controller.updateLayout(root.padIndex, key, value)
    }
  }

  NSettingsSection {
    title: I18n.tr("studioPads.shortcut-move-section-title")
    description: I18n.tr("studioPads.shortcut-move-section-description")
    icon: "keyboard"

    NText {
      visible: root.bindsOwned
      Layout.fillWidth: true
      text: I18n.tr("studioPads.binds-owned-section-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.duplicateName && !root.bindsOwned
      Layout.fillWidth: true
      text: I18n.tr("studioPads.shortcut-duplicate-name-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielPadShortcutRow {
      controller: root.controller
      padIndex: root.padIndex
      kind: "move"
      title: I18n.tr("studioPads.shortcut-move-title")
      description: I18n.tr("studioPads.shortcut-move-description")
      managedBindings: root.moveManaged
      externalBindings: root.moveExternal
      editable: root.bindsEditable && !root.duplicateName
    }
  }

}
