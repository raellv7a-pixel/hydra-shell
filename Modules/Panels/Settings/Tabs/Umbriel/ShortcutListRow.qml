pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

Item {
  id: root

  property var row: ({})
  property string mod: "Super"
  property string meta: ""
  property bool modified: false
  property bool restorable: false
  property bool conflict: false
  property bool imported: false
  property string issueText: ""
  property bool unassigned: false
  property bool busy: false
  property bool customOnly: false
  property bool originalMode: false

  signal editRequested()
  signal chordEditRequested()
  signal behaviorEditRequested()
  signal favoriteRequested()
  signal toggleRequested(bool next)
  signal removeRequested()
  signal restoreRequested()
  signal hoverChanged(bool hovered)

  readonly property bool isCustom: !!(row && (row.custom === true || row.category === "Personalizados" || String(row.id || "").startsWith("custom.")))
  readonly property bool enabledValue: !row || row.enabled !== false
  readonly property bool favoriteValue: !!(row && row.favorite === true)
  readonly property string labelText: row ? StudioText.rowName(row) : ""
  readonly property string chordText: row && String(row.chord || "") !== ""
                                           ? StudioText.chord(String(row.chord || ""), root.mod)
                                           : ""
  readonly property string chordHint: root.chordText !== ""
                                           ? root.chordText
                                           : StudioText.t("No shortcut", "Sem combinação")
  readonly property color ink: enabledValue ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant

  readonly property var chips: {
    const list = [];
    if (root.unassigned) {
      list.push({ text: StudioText.t("Available", "Disponível"), tone: "accent" });
      return list;
    }
    if (root.modified)
      list.push({ text: StudioText.t("Modified", "Modificado"), tone: "accent" });
    if (root.imported)
      list.push({ text: StudioText.t("Imported", "Importado"), tone: "warn" });
    if (root.conflict)
      list.push({ text: StudioText.t("Conflict", "Conflito"), tone: "error" });
    if (!root.enabledValue)
      list.push({ text: StudioText.t("Disabled", "Desativado"), tone: "muted" });
    if (root.isCustom && !root.customOnly)
      list.push({ text: StudioText.t("Custom", "Personalizado"), tone: "muted" });
    return list;
  }

  function toneInk(tone) {
    if (tone === "error")
      return HydraColor.mError;
    if (tone === "warn")
      return HydraColor.mTertiary;
    if (tone === "accent")
      return Luminous.accent;
    return HydraColor.mOnSurfaceVariant;
  }

  function toneBackground(tone) {
    if (tone === "error")
      return Qt.alpha(HydraColor.mError, 0.14);
    if (tone === "warn")
      return Qt.alpha(HydraColor.mTertiary, 0.14);
    if (tone === "accent")
      return Qt.alpha(Luminous.accent, 0.14);
    return HydraColor.mSurfaceContainerHigh;
  }

  implicitHeight: rowLayout.implicitHeight + Style.marginS * 2

  HoverHandler {
    id: rowHover
    onHoveredChanged: root.hoverChanged(hovered)
  }

  Rectangle {
    anchors.fill: parent
    radius: Luminous.radius
    color: rowHover.hovered ? Luminous.hover : "transparent"
    border.width: root.conflict || root.modified ? Style.borderS : 0
    border.color: root.conflict ? Qt.alpha(HydraColor.mError, 0.45)
                                : (root.modified ? Qt.alpha(Luminous.accent, 0.35) : "transparent")

    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }

    Behavior on border.color {
      enabled: Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
  }

  RowLayout {
    id: rowLayout
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: Style.marginM
    anchors.rightMargin: Style.marginXS
    anchors.topMargin: Style.marginS
    spacing: Style.marginM

    Item {
      id: chordClick
      Layout.alignment: Qt.AlignVCenter
      Layout.preferredWidth: chordColumn.implicitWidth
      implicitHeight: chordColumn.implicitHeight
      activeFocusOnTab: !!root.row && !root.busy
      Accessible.role: Accessible.Button
      Accessible.name: root.chordHint
      Accessible.description: StudioText.t("Edit shortcut", "Editar combinação")
      Accessible.onPressAction: if (!root.busy)
                                  root.chordEditRequested()
      Keys.onReturnPressed: if (!root.busy)
                              root.chordEditRequested()
      Keys.onSpacePressed: if (!root.busy)
                             root.chordEditRequested()

      Rectangle {
        anchors.fill: parent
        anchors.margins: -Style.marginXS
        radius: Style.iRadiusS
        color: chordClick.activeFocus ? Qt.alpha(Luminous.accent, 0.12) : "transparent"
        border.width: chordClick.activeFocus ? Style.borderS : 0
        border.color: Luminous.accent

        Behavior on color {
          enabled: Luminous.motion
          ColorAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
      }

      ColumnLayout {
        id: chordColumn
        anchors.left: parent.left
        anchors.top: parent.top
        spacing: Style.marginXS

        NKeyChord {
          visible: root.row && String(root.row.chord || "") !== ""
          chord: root.row ? String(root.row.chord || "") : ""
          mod: root.mod
          opacity: root.enabledValue ? 1.0 : 0.62
        }

        NText {
          visible: root.unassigned || !root.row || String(root.row.chord || "") === ""
          text: root.unassigned ? StudioText.t("Unassigned", "Sem atalho") : StudioText.t("No shortcut", "Sem combinação")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
        }
      }

      MouseArea {
        id: chordMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: !root.busy
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          chordClick.forceActiveFocus(Qt.MouseFocusReason);
          root.chordEditRequested();
        }
        onEntered: TooltipService.show(chordMouse, StudioText.t("Edit shortcut", "Editar combinação"))
        onExited: TooltipService.hide()
      }
    }

    Item {
      id: bodyClick
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.alignment: Qt.AlignVCenter
      implicitHeight: bodyColumn.implicitHeight
      activeFocusOnTab: !!root.row && !root.busy
      Accessible.role: Accessible.Button
      Accessible.name: root.labelText
      Accessible.description: StudioText.t("Edit action", "Editar ação")
      Accessible.onPressAction: if (!root.busy)
                                  root.editRequested()
      Keys.onReturnPressed: if (!root.busy)
                              root.editRequested()
      Keys.onSpacePressed: if (!root.busy)
                             root.editRequested()

      Rectangle {
        anchors.fill: parent
        anchors.margins: -Style.marginXS
        radius: Style.iRadiusS
        color: bodyClick.activeFocus ? Qt.alpha(Luminous.accent, 0.10) : "transparent"
        border.width: bodyClick.activeFocus ? Style.borderS : 0
        border.color: Luminous.accent

        Behavior on color {
          enabled: Luminous.motion
          ColorAnimation {
            duration: Luminous.fast
            easing.type: Easing.OutCubic
          }
        }
      }

      ColumnLayout {
        id: bodyColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.marginXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.labelText
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: root.ink
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          maximumLineCount: 2
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.meta !== ""
          text: root.meta
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          maximumLineCount: 2
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.issueText !== ""
          text: root.issueText
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          color: HydraColor.mError
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        Flow {
          Layout.fillWidth: true
          visible: root.chips.length > 0
          spacing: Style.marginXS

          Repeater {
            model: root.chips

            delegate: Rectangle {
              id: chip
              required property var modelData
              readonly property color ink: root.toneInk(modelData.tone)

              implicitWidth: chipText.implicitWidth + Style.marginS * 2
              implicitHeight: chipText.implicitHeight + Style.marginXS
              radius: height / 2
              color: root.toneBackground(modelData.tone)
              border.width: Style.borderS
              border.color: Qt.alpha(ink, 0.3)

              NText {
                id: chipText
                anchors.centerIn: parent
                text: chip.modelData.text
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightMedium
                color: chip.ink
                elide: Text.ElideNone
              }
            }
          }
        }
      }

      MouseArea {
        id: bodyMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: !root.busy
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          bodyClick.forceActiveFocus(Qt.MouseFocusReason);
          root.editRequested();
        }
        onEntered: TooltipService.show(bodyMouse, StudioText.t("Edit action", "Editar ação"))
        onExited: TooltipService.hide()
      }
    }

    RowLayout {
      Layout.alignment: Qt.AlignVCenter
      spacing: Style.marginXS
      visible: !root.unassigned

      NIconButton {
        icon: root.favoriteValue ? "star" : "star-off"
        tooltipText: root.favoriteValue ? StudioText.t("Remove favorite", "Remover dos favoritos")
                                        : StudioText.t("Add to favorites", "Adicionar aos favoritos")
        colorFg: root.favoriteValue ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
        enabled: !root.busy
        onClicked: root.favoriteRequested()
      }

      Item {
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: enabledToggle.implicitWidth
        implicitHeight: enabledToggle.implicitHeight

        NToggle {
          id: enabledToggle
          anchors.fill: parent
          checked: root.enabledValue
          enabled: !root.busy
          onToggled: checked => root.toggleRequested(checked)
        }
      }

      NIconButton {
        icon: "settings"
        tooltipText: StudioText.t("Adjust behavior", "Ajustar comportamento")
        enabled: !root.busy
        onClicked: root.behaviorEditRequested()
      }

      NIconButton {
        visible: root.isCustom
        icon: "trash"
        tooltipText: StudioText.t("Delete custom shortcut", "Excluir atalho personalizado")
        colorFg: HydraColor.mError
        enabled: !root.busy
        onClicked: root.removeRequested()
      }

      NIconButton {
        visible: root.restorable && root.modified
        icon: "restore"
        tooltipText: StudioText.t("Restore original", "Restaurar original")
        enabled: !root.busy
        onClicked: root.restoreRequested()
      }
    }

    NButton {
      visible: root.unassigned
      Layout.alignment: Qt.AlignVCenter
      text: StudioText.t("Bind", "Vincular")
      icon: "add"
      fontSize: Style.fontSizeS
      iconSize: Style.fontSizeS
      luminous: true
      enabled: !root.busy
      onClicked: root.editRequested()
    }
  }
}
