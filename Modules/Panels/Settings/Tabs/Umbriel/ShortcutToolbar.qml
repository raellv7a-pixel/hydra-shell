pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var categories: []
  property string category: "Todas"
  property var filters: []
  property string filter: "all"
  property bool busy: false

  signal searchEdited(string text)
  signal categorySelected(string value)
  signal filterSelected(string value)

  function displayCategory(value) {
    return StudioText.category(value);
  }

  Layout.fillWidth: true
  enabled: !root.busy
  spacing: Style.marginS

  UmbrielSearchField {
    id: searchField
    Layout.fillWidth: true
    label: I18n.tr("panels.umbriel.keybind-search")
    placeholderText: StudioText.t("Search by name, combination, app or action…",
                                  "Buscar por nome, combinação, app ou ação…")
    onTextChanged: root.searchEdited(text)
  }

  // Horizontal category rail. Kept in one scrollable line so the list keeps
  // its vertical space on narrow panels.
  Flickable {
    id: categoryRail
    Layout.fillWidth: true
    Layout.preferredHeight: categoryRow.implicitHeight
    contentWidth: categoryRow.implicitWidth
    contentHeight: categoryRow.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.HorizontalFlick
    interactive: contentWidth > width

    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: event => {
        const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
        const max = Math.max(0, categoryRail.contentWidth - categoryRail.width);
        categoryRail.contentX = Math.max(0, Math.min(max, categoryRail.contentX - delta));
        event.accepted = true;
      }
    }

    Row {
      id: categoryRow
      width: implicitWidth
      height: implicitHeight
      spacing: Style.marginXS

      Repeater {
        model: root.categories

        delegate: NButton {
          id: categoryChip
          required property string modelData
          readonly property bool selected: root.category === modelData

          text: root.displayCategory(modelData)
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeS
          fontWeight: selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
          luminous: true
          backgroundColor: selected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
          textColor: selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
          hoverColor: selected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
          textHoverColor: selected ? HydraColor.mOnPrimary : HydraColor.mOnSurface
          enabled: !root.busy
          onClicked: root.categorySelected(modelData)
        }
      }
    }
  }

  Flickable {
    id: filterRail
    Layout.fillWidth: true
    Layout.preferredHeight: filterRow.implicitHeight
    contentWidth: filterRow.implicitWidth
    contentHeight: filterRow.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.HorizontalFlick
    interactive: contentWidth > width

    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: event => {
        const delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
        const max = Math.max(0, filterRail.contentWidth - filterRail.width);
        filterRail.contentX = Math.max(0, Math.min(max, filterRail.contentX - delta));
        event.accepted = true;
      }
    }

    Row {
      id: filterRow
      width: implicitWidth
      height: implicitHeight
      spacing: Style.marginXS

      Repeater {
        model: root.filters

        delegate: NButton {
          required property var modelData
          readonly property bool selected: root.filter === modelData.key

          text: modelData.name
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeS
          fontWeight: selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
          luminous: true
          backgroundColor: selected ? Qt.alpha(Luminous.accent, 0.16) : HydraColor.mSurfaceContainerHigh
          textColor: selected ? Luminous.accent : HydraColor.mOnSurfaceVariant
          hoverColor: selected ? Qt.alpha(Luminous.accent, 0.22) : HydraColor.mSurfaceContainerHighest
          textHoverColor: selected ? Luminous.accent : HydraColor.mOnSurface
          enabled: !root.busy
          onClicked: root.filterSelected(modelData.key)
        }
      }
    }
  }
}
