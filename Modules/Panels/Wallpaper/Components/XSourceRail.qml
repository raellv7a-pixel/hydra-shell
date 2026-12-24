pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Left source rail for XExplore. Remote entries scroll in the main list;
// local library and favorites stay pinned at the bottom. Locked entries are
// informational; only actually available providers can be selected.
Item {
  id: root

  property var model: []
  property string currentSourceId: ""
  property bool deckAvailable: false

  readonly property var primaryModel: (root.model || []).filter(function (source) {
    return source && source.local !== true;
  })
  readonly property var localModel: (root.model || []).filter(function (source) {
    return source && source.local === true;
  })

  signal sourceSelected(string sourceId)

  function t(key, fallback) {
    const value = I18n.tr(key);
    return (!I18n.isLoaded || value === key || value.indexOf("!!") === 0) ? fallback : value;
  }

  Component {
    id: sourceRowComponent

    FocusScope {
      id: sourceRow

      required property var modelData

      readonly property bool active: modelData.id === root.currentSourceId
      readonly property bool locked: !modelData.available
      readonly property bool hovered: rowMouse.containsMouse

      Layout.fillWidth: true
      implicitHeight: Math.round(38 * Style.uiScaleRatio)
      opacity: locked ? 0.52 : 1.0
      activeFocusOnTab: !locked
      Accessible.role: Accessible.Button
      Accessible.name: (modelData.label || modelData.id) + (locked ? ", " + (modelData.reason || "") : "")
      Accessible.checked: active

      function activate() {
        if (locked || !modelData.available) {
          return;
        }
        root.sourceSelected(modelData.id);
      }

      Keys.onReturnPressed: event => {
        if (!event.isAutoRepeat)
          activate();
        event.accepted = true;
      }
      Keys.onEnterPressed: event => {
        if (!event.isAutoRepeat)
          activate();
        event.accepted = true;
      }
      Keys.onSpacePressed: event => {
        if (!event.isAutoRepeat)
          activate();
        event.accepted = true;
      }

      NStateLayer {
        id: rowSurface
        anchors.fill: parent
        radius: Style.iRadiusS
        baseColor: sourceRow.active ? HydraColor.mPrimaryContainer : (sourceRow.hovered && !sourceRow.locked ? HydraColor.mSurfaceContainerHigh : "transparent")
        stateColor: sourceRow.active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
        hovering: !sourceRow.locked && sourceRow.hovered
        pressed: rowMouse.pressed
        focus: true
        focusPolicy: Qt.StrongFocus

        RowLayout {
          anchors.fill: parent
          anchors.leftMargin: Style.marginS
          anchors.rightMargin: Style.marginS
          spacing: Style.marginS

          NIcon {
            icon: sourceRow.modelData.icon || "image"
            pointSize: Style.fontSizeM
            color: sourceRow.active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
          }

          NText {
            Layout.fillWidth: true
            text: sourceRow.modelData.label || sourceRow.modelData.id
            pointSize: Style.fontSizeS
            font.weight: sourceRow.active ? Style.fontWeightSemiBold : Style.fontWeightMedium
            color: sourceRow.active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
            elide: Text.ElideRight
          }

          NText {
            visible: sourceRow.locked
            text: root.t("wallpaper.x-explore.locked", "Ative nas configurações")
            pointSize: Style.fontSizeXXS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
            Layout.maximumWidth: 84 * Style.uiScaleRatio
          }

          NText {
            visible: !sourceRow.locked && sourceRow.modelData.count !== undefined && sourceRow.modelData.count !== null
            text: String(sourceRow.modelData.count)
            pointSize: Style.fontSizeXS
            color: sourceRow.active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
          }
        }
      }

      MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: !sourceRow.locked
        cursorShape: sourceRow.locked ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
          rowSurface.forceActiveFocus(Qt.MouseFocusReason);
          sourceRow.activate();
        }
      }
    }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: root.t("wallpaper.x-explore.sources", "Fontes")
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
      }

      NIcon {
        icon: root.deckAvailable ? "check" : "lock"
        pointSize: Style.fontSizeS
        color: root.deckAvailable ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
        Accessible.name: root.deckAvailable ? root.t("wallpaper.x-explore.deck-connected", "Deck connected") : root.t("wallpaper.x-explore.deck-unavailable", "Deck unavailable")
      }
    }

    NScrollView {
      id: sourceScroll
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.preferredHeight: 1
      Layout.minimumHeight: 0
      horizontalPolicy: ScrollBar.AlwaysOff
      verticalPolicy: ScrollBar.AsNeeded
      reserveScrollbarSpace: false
      showGradientMasks: false
      clip: true

      ColumnLayout {
        width: sourceScroll.availableWidth
        spacing: Style.marginXS

        Repeater {
          model: root.primaryModel
          delegate: sourceRowComponent
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 1
      color: Qt.alpha(HydraColor.mOutline, 0.5)
      visible: root.primaryModel.length > 0 && root.localModel.length === 0
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginXS
      visible: root.localModel.length > 0

      NDivider {
        Layout.fillWidth: true
        opacity: 0.3
      }

      Repeater {
        model: root.localModel
        delegate: sourceRowComponent
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: !root.deckAvailable

      NIcon {
        icon: "lock"
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
      }

      NText {
        Layout.fillWidth: true
        text: root.t("wallpaper.x-explore.deck-hint", "Conecte o Deck para liberar mais fontes.")
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
      }
    }
  }
}
