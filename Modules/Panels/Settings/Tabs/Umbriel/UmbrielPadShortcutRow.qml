pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var controller: null
  property int padIndex: 0
  property string kind: "toggle"
  property string title: ""
  property string description: ""
  property var managedBindings: []
  property var externalBindings: []
  property bool editable: false

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  readonly property var managed: Array.isArray(root.managedBindings) ? root.managedBindings : []
  readonly property var external: Array.isArray(root.externalBindings) ? root.externalBindings : []
  readonly property string chordText: root.managed.map(binding => binding.chord).join(" · ")
  readonly property string externalText: root.external.map(binding => binding.chord).join(" · ")
  readonly property var notice: root.controller
                                 ? root.controller.noticeFor(root.padIndex, "shortcut-" + root.kind)
                                 : ({
                                     "text": "",
                                     "error": false
                                   })

  NText {
    visible: root.title !== ""
    Layout.fillWidth: true
    text: root.title
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: root.description !== ""
    Layout.fillWidth: true
    text: root.description
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS

    NButton {
      text: root.chordText !== "" ? I18n.tr("studioPads.shortcut-recorded", {
                                              "chord": root.chordText
                                            }) : I18n.tr("studioPads.shortcut-record")
      icon: "keyboard"
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      enabled: root.editable
      onClicked: root.controller.startRecording(root.padIndex, root.kind)
    }

    NButton {
      visible: root.managed.length > 0
      text: I18n.tr("studioPads.shortcut-clear")
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurfaceVariant
      hoverColor: HydraColor.mSurfaceContainerHighest
      textHoverColor: HydraColor.mOnSurface
      enabled: root.editable
      onClicked: root.controller.clearShortcut(root.padIndex, root.kind)
    }
  }

  NText {
    visible: root.managed.length > 1
    Layout.fillWidth: true
    text: I18n.tr("studioPads.shortcut-multiple")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: root.external.length > 0
    Layout.fillWidth: true
    text: I18n.tr("studioPads.shortcut-external-note", {
                    "chords": root.externalText
                  })
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: (root.notice.text || "") !== ""
    Layout.fillWidth: true
    text: root.notice.text || ""
    pointSize: Style.fontSizeS
    color: root.notice.error ? HydraColor.mError : HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
