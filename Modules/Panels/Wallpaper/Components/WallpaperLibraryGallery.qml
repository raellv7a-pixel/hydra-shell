import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Expanded library gallery. Four modes share one virtualized grid:
// Slices, Geometric (16:9), Wall (dense poster wall) and Sandy (airy cards).
ColumnLayout {
  id: root

  property var items: []
  property int currentIndex: -1
  property string mode: "geometric"
  property bool showHeader: true
  property bool showModeChips: true
  property bool localControls: false
  property bool scanning: false
  property string emptyTitle: I18n.tr("wallpaper.no-match")
  property string emptyBody: I18n.tr("wallpaper.try-different-search")

  signal indexSelected(int index)
  signal itemActivated(int index)
  signal favoriteToggled(var item)
  signal modeRequested(string mode)

  readonly property real ui: Style.uiScaleRatio
  readonly property int columns: {
    if (mode === "wall") {
      return Math.max(3, Math.floor(width / Math.max(110 * ui, 132 * ui)));
    }
    if (mode === "sandy") {
      return width >= 900 * ui ? 4 : (width >= 620 * ui ? 3 : 2);
    }
    return Math.max(2, Math.floor(width / Math.max(180 * ui, 208 * ui)));
  }
  readonly property real cellWidth: Math.floor((width - gridMargins * 2) / columns)
  readonly property real cellHeight: {
    if (mode === "wall") {
      return Math.round(cellWidth * 1.34);
    }
    if (mode === "sandy") {
      return Math.round(cellWidth * 0.64);
    }
    return Math.round(cellWidth * 0.58);
  }
  readonly property real gridMargins: Style.marginS
  readonly property int cardMargin: mode === "wall" ? 1 : (mode === "sandy" ? Style.marginS : Style.marginXS)
  readonly property bool hasItems: items && items.length > 0

  spacing: Style.marginS

  function moveBy(delta) {
    if (!hasItems) {
      return;
    }
    const next = Math.max(0, Math.min(items.length - 1, (currentIndex < 0 ? 0 : currentIndex) + delta));
    if (next !== currentIndex) {
      indexSelected(next);
    }
    grid.positionViewAtIndex(next, GridView.Contain);
  }

  function moveVertical(rowDelta) {
    moveBy(rowDelta * columns);
  }

  function activateCurrent() {
    if (hasItems && currentIndex >= 0 && currentIndex < items.length) {
      itemActivated(currentIndex);
    }
  }

  function focusCurrent() {
    if (currentIndex >= 0) {
      grid.positionViewAtIndex(currentIndex, GridView.Contain);
    }
  }

  function scrollToCurrent() {
    focusCurrent();
  }

  onCurrentIndexChanged: {
    if (grid.currentIndex !== currentIndex) {
      grid.currentIndex = currentIndex;
    }
    if (currentIndex >= 0) {
      grid.positionViewAtIndex(currentIndex, GridView.Contain);
    }
  }

  onItemsChanged: {
    if (grid.currentIndex !== currentIndex) {
      grid.currentIndex = currentIndex;
    }
  }

  readonly property var modeEntries: [
    {
      "id": "slices",
      "label": I18n.tr("wallpaper.selector.mode-slices")
    },
    {
      "id": "geometric",
      "label": I18n.tr("wallpaper.selector.mode-geometric")
    },
    {
      "id": "wall",
      "label": I18n.tr("wallpaper.selector.mode-wall")
    },
    {
      "id": "sandy",
      "label": I18n.tr("wallpaper.selector.mode-sandy")
    }
  ]

  readonly property var _sortCycle: ["name", "date_desc", "date_asc", "name_desc", "random"]

  function nextSortOrder() {
    const current = Settings.data.wallpaper.sortOrder || "name";
    const index = _sortCycle.indexOf(current);
    return _sortCycle[(index + 1) % _sortCycle.length];
  }

  function sortIcon() {
    switch (Settings.data.wallpaper.sortOrder || "name") {
    case "date_desc":
      return "clock";
    case "date_asc":
      return "history";
    case "name_desc":
      return "sort-descending";
    case "random":
      return "arrows-shuffle";
    default:
      return "sort-ascending";
    }
  }

  function viewModeIcon() {
    const value = Settings.data.wallpaper.viewMode;
    if (value === "recursive") {
      return "folders";
    }
    if (value === "browse") {
      return "folder-open";
    }
    return "folder";
  }

  function cycleViewMode() {
    const value = Settings.data.wallpaper.viewMode;
    Settings.data.wallpaper.viewMode = value === "single" ? "recursive" : (value === "recursive" ? "browse" : "single");
  }

  ColumnLayout {
    visible: root.showHeader
    Layout.fillWidth: true
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        text: I18n.tr("wallpaper.selector.mode-" + root.mode)
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
      }

      NText {
        text: I18n.tr("wallpaper.selector.result-count", {
                        "count": root.items ? root.items.length : 0
                      })
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnSurfaceVariant
      }

      Item {
        Layout.fillWidth: true
      }

      Row {
        visible: root.localControls
        spacing: Style.marginXXS

        NIconButton {
          icon: root.sortIcon()
          tooltipText: I18n.tr("wallpaper.panel.sorting-label")
          baseSize: Style.baseWidgetSize * 0.8
          onClicked: Settings.data.wallpaper.sortOrder = root.nextSortOrder()
        }

        NIconButton {
          icon: root.viewModeIcon()
          tooltipText: I18n.tr("panels.wallpaper.view-mode-cycle-tooltip").replace("{mode}", Settings.data.wallpaper.viewMode)
          baseSize: Style.baseWidgetSize * 0.8
          onClicked: root.cycleViewMode()
        }

        NIconButton {
          icon: Settings.data.wallpaper.hideWallpaperFilenames ? "id-off" : "id"
          tooltipText: Settings.data.wallpaper.hideWallpaperFilenames ? I18n.tr("panels.wallpaper.settings-hide-wallpaper-filenames-tooltip-show") : I18n.tr("panels.wallpaper.settings-hide-wallpaper-filenames-tooltip-hide")
          baseSize: Style.baseWidgetSize * 0.8
          onClicked: Settings.data.wallpaper.hideWallpaperFilenames = !Settings.data.wallpaper.hideWallpaperFilenames
        }

        NIconButton {
          icon: Settings.data.wallpaper.showHiddenFiles ? "eye" : "eye-closed"
          tooltipText: Settings.data.wallpaper.showHiddenFiles ? I18n.tr("panels.wallpaper.settings-show-hidden-files-tooltip-hide") : I18n.tr("panels.wallpaper.settings-show-hidden-files-tooltip-show")
          baseSize: Style.baseWidgetSize * 0.8
          onClicked: Settings.data.wallpaper.showHiddenFiles = !Settings.data.wallpaper.showHiddenFiles
        }

        NIconButton {
          icon: "refresh"
          tooltipText: I18n.tr("tooltips.refresh-wallpaper-list")
          baseSize: Style.baseWidgetSize * 0.8
          onClicked: WallpaperService.refreshWallpapersList()
        }
      }
    }

    Flow {
      visible: root.showModeChips
      Layout.fillWidth: true
      spacing: Style.marginXS

      Repeater {
        model: root.modeEntries

        NButton {
          required property var modelData

          readonly property bool active: root.mode === modelData.id

          text: modelData.label
          fontSize: Style.fontSizeXS
          fontWeight: Style.fontWeightMedium
          buttonRadius: Style.iRadiusM
          backgroundColor: active ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
          textColor: active ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
          onClicked: root.modeRequested(modelData.id)
        }
      }
    }
  }

  Item {
    Layout.fillWidth: true
    Layout.fillHeight: true
    clip: true

    GridView {
      id: grid

      anchors.fill: parent
      visible: root.hasItems && !root.scanning
      interactive: true
      boundsBehavior: Flickable.StopAtBounds
      keyNavigationEnabled: false
      focus: false
      highlightFollowsCurrentItem: false
      currentIndex: -1
      cacheBuffer: Math.round(720 * Style.uiScaleRatio)

      leftMargin: root.gridMargins
      rightMargin: root.gridMargins
      topMargin: root.gridMargins
      bottomMargin: root.gridMargins

      cellWidth: root.cellWidth
      cellHeight: root.cellHeight
      model: root.items

      onCurrentIndexChanged: {
        if (root.currentIndex !== currentIndex) {
          root.indexSelected(currentIndex);
        }
      }

      onCountChanged: {
        if (root.currentIndex >= count) {
          root.indexSelected(count > 0 ? count - 1 : -1);
        }
      }

      delegate: Item {
        id: cell

        required property int index
        required property var modelData

        width: grid.cellWidth
        height: grid.cellHeight

        WallpaperSelectorCard {
          anchors.fill: parent
          anchors.margins: root.cardMargin
          item: cell.modelData
          selected: root.currentIndex === cell.index
          current: root.currentIndex === cell.index
          poster: root.mode === "wall"
          showLabel: root.mode !== "wall"
          allowFavorite: true
          onClicked: root.indexSelected(cell.index)
          onDoubleClicked: {
            root.indexSelected(cell.index);
            root.itemActivated(cell.index);
          }
          onFavoriteToggled: root.favoriteToggled(cell.modelData)
        }
      }
    }

    ColumnLayout {
      anchors.centerIn: parent
      visible: !root.hasItems && !root.scanning
      width: Math.min(parent.width - Style.margin2L, Math.round(360 * Style.uiScaleRatio))
      spacing: Style.marginM

      NIcon {
        Layout.alignment: Qt.AlignHCenter
        icon: "photo-search"
        pointSize: Style.fontSizeXXXL
        color: HydraColor.mOnSurfaceVariant
      }

      NText {
        Layout.fillWidth: true
        text: root.emptyTitle
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
      }

      NText {
        Layout.fillWidth: true
        visible: root.emptyBody !== ""
        text: root.emptyBody
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
      }
    }

    ColumnLayout {
      anchors.centerIn: parent
      visible: root.scanning
      spacing: Style.marginM

      NBusyIndicator {
        Layout.alignment: Qt.AlignHCenter
        running: visible
        size: Math.round(28 * Style.uiScaleRatio)
      }

      NText {
        text: I18n.tr("wallpaper.selector.scanning")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
      }
    }
  }
}
