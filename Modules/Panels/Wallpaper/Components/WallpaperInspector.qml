import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

// Right-hand X-Wallpaper inspector: destination monitor, search, filters,
// gallery presentation actions and the apply/cancel footer.
NBox {
  id: root

  property string query: ""
  property string currentScreenName: ""
  property int contentFilterIndex: 0
  property var colorFilter: null
  property bool onlyFavorites: false
  property string galleryMode: "slices"
  property bool galleryExpanded: false
  property bool presentationMode: false

  property bool previewIsVideo: false
  property bool previewPlaying: true
  property bool playbackPaused: false
  property bool playbackAvailable: false

  property bool isFavorite: false
  property bool canFavorite: false
  property bool applyEnabled: false
  property bool applying: false
  property string candidateTitle: ""
  property string candidateMeta: ""
  property bool candidateHasUrl: false
  property bool candidateIsWallhaven: false
  property int matchingCount: 0
  // Path of the focused candidate: a local path, file:// URL, video, solid://
  // color or an online (http/https) URL. Drives the details card.
  property string candidatePath: ""

  property bool filtersOpen: true
  property bool playbackOpen: false
  property bool downloadOpen: false

  signal searchQueryEdited(string query)
  signal searchSubmitted
  signal monitorAllRequested
  signal monitorRequested(string screenName)
  signal contentFilterSelected(int index)
  signal colorFilterSelected(var entry)
  signal onlyFavoritesToggled(bool enabled)
  signal modeRequested(string mode)
  signal expandRequested
  signal presentationRequested
  signal playPauseRequested
  signal favoriteToggleRequested
  signal exploreRequested
  signal importRequested
  signal applyRequested
  signal cancelRequested
  signal openCandidateUrlRequested
  signal findSimilarRequested

  color: Qt.alpha(HydraColor.mSurfaceContainerLow, 0.70)
  radius: Style.radiusL

  readonly property var contentFilters: [
    {
      "label": I18n.tr("wallpaper.selector.filter-all")
    },
    {
      "label": I18n.tr("wallpaper.selector.filter-static")
    },
    {
      "label": I18n.tr("wallpaper.selector.filter-animated")
    },
    {
      "label": I18n.tr("wallpaper.selector.filter-scenes")
    }
  ]

  readonly property var swatches: {
    var baseHue = HydraColor.mPrimary.hslHue;
    if (baseHue < 0) {
      baseHue = 0;
    }
    const list = [];
    for (let i = 0; i < 16; i++) {
      const hue = (baseHue + i / 16) % 1;
      list.push({
                  "key": "hue-" + i,
                  "color": Qt.hsla(hue, 0.60, 0.56, 1),
                  "hue": hue,
                  "neutral": false
                });
    }
    list.push({
                "key": "neutral-light",
                "color": HydraColor.mOnSurfaceVariant,
                "hue": -1,
                "neutral": true
              });
    list.push({
                "key": "neutral-dark",
                "color": HydraColor.mSurface,
                "hue": -1,
                "neutral": true
              });
    return list;
  }


  readonly property var modes: [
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

  function focusSearch() {
    if (searchInput.inputItem) {
      searchInput.inputItem.forceActiveFocus();
    }
  }

  function searchHasFocus() {
    return !!searchInput.inputItem?.activeFocus;
  }

  function submitSearch() {
    root.searchSubmitted();
  }

  // ---- Details card helpers ----

  readonly property string _kind: {
    const p = candidatePath;
    if (p === "") {
      return "none";
    }
    if (p.indexOf("solid://") === 0) {
      return "solid";
    }
    if (p.indexOf("http://") === 0 || p.indexOf("https://") === 0) {
      return "online";
    }
    if (_localPath(p) !== "") {
      return "local";
    }
    return "none";
  }

  function _localPath(p) {
    if (p.startsWith("/")) {
      return p;
    }
    if (p.startsWith("file://")) {
      try {
        const decoded = decodeURIComponent(p.slice(7));
        return decoded.startsWith("/") ? decoded : "";
      } catch (e) {
        return "";
      }
    }
    return "";
  }

  function _baseName(p) {
    const cut = p.lastIndexOf("/");
    return cut < 0 ? p : p.slice(cut + 1);
  }

  function _dirName(p) {
    const cut = p.lastIndexOf("/");
    if (cut <= 0) {
      return "/";
    }
    return p.slice(0, cut);
  }

  // Distinct from the `_extension` property: same-named members shadow each other.
  function _extensionOf(p) {
    const name = _baseName(p);
    const dot = name.lastIndexOf(".");
    return dot <= 0 ? "" : name.slice(dot + 1).toUpperCase();
  }

  readonly property string _localFile: _kind === "local" ? _localPath(candidatePath) : ""
  readonly property string _extension: _extensionOf(_localFile)
  readonly property bool _isVideoFile: ["MP4", "WEBM", "MKV", "MOV", "AVI", "M4V"].indexOf(_extension) >= 0

  readonly property string _typeKey: {
    if (_kind === "solid") {
      return "wallpaper.selector.details-type-solid";
    }
    if (_kind === "online") {
      return "wallpaper.selector.details-type-online";
    }
    if (_isVideoFile) {
      return "wallpaper.selector.details-type-video";
    }
    if (["JPG", "JPEG", "PNG", "WEBP", "AVIF", "BMP", "JXL", "HEIC", "SVG"].indexOf(_extension) >= 0) {
      return "wallpaper.selector.details-type-image";
    }
    if (_extension === "GIF") {
      return "wallpaper.selector.details-type-animated";
    }
    return "wallpaper.selector.details-type-file";
  }

  readonly property string _typeIcon: {
    switch (_kind) {
    case "solid":
      return "palette";
    case "online":
      return "world";
    default:
      return _isVideoFile ? "video" : "photo";
    }
  }

  readonly property string _detailTitle: {
    if (_kind === "local") {
      return _baseName(_localFile);
    }
    return candidateTitle;
  }

  readonly property string _solidValue: _kind === "solid" ? candidatePath.slice(8) : ""

  readonly property string _onlineHost: {
    if (_kind !== "online") {
      return "";
    }
    const rest = candidatePath.replace(/^https?:\/\//i, "");
    const end = rest.search(/[\/?#]/);
    return end < 0 ? rest : rest.slice(0, end);
  }

  function _formatBytes(bytes) {
    if (bytes < 1024) {
      return bytes + " B";
    }
    const units = ["KiB", "MiB", "GiB", "TiB"];
    let value = bytes / 1024;
    let unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return (value >= 100 ? value.toFixed(0) : value.toFixed(1)) + " " + units[unit];
  }

  function _formatDate(epoch) {
    if (!(epoch > 0)) {
      return "";
    }
    return Qt.formatDateTime(new Date(epoch * 1000), Qt.DefaultLocaleShortDate);
  }

  // Rows shown for a local file that stat resolved; never invented values.
  readonly property var _fileRows: {
    const rows = [];
    if (_kind !== "local") {
      return rows;
    }
    const ext = _extension;
    rows.push({
              "icon": "tag",
              "label": I18n.tr("wallpaper.selector.details-format"),
              "value": ext !== "" ? ext : "—"
            });
    if (fileInfo.hasResolution) {
      rows.push({
                "icon": "photo",
                "label": I18n.tr("wallpaper.selector.details-dimensions"),
                "value": fileInfo.resolutionText
              });
    }
    rows.push({
              "icon": "storage",
              "label": I18n.tr("wallpaper.selector.details-size"),
              "value": _formatBytes(fileInfo.fileBytes)
            });
    rows.push({
              "icon": "folder-open",
              "label": I18n.tr("wallpaper.selector.details-folder"),
              "value": _dirName(_localFile),
              "elide": true
            });
    const modified = _formatDate(fileInfo.modifiedEpoch);
    if (modified !== "") {
      rows.push({
                "icon": "clock",
                "label": I18n.tr("wallpaper.selector.details-modified"),
                "value": modified
              });
    }
    return rows;
  }

  readonly property var _detailRows: {
    if (_kind === "local") {
      return fileInfo.exists ? _fileRows : [];
    }
    if (_kind === "solid") {
      return [{
          "icon": "palette",
          "label": I18n.tr("wallpaper.selector.details-color"),
          "value": _solidValue !== "" ? _solidValue : "—"
        }];
    }
    if (_kind === "online") {
      return [{
          "icon": "world",
          "label": I18n.tr("wallpaper.selector.details-source"),
          "value": _onlineHost
        }];
    }
    return [];
  }

  WallpaperFileInfo {
    id: fileInfo

    path: root._localFile
  }


  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        text: I18n.tr("wallpaper.selector.title")
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
        Layout.fillWidth: true
      }

      Rectangle {
        visible: root.playbackAvailable
        Layout.preferredWidth: Math.round(8 * Style.uiScaleRatio)
        Layout.preferredHeight: Math.round(8 * Style.uiScaleRatio)
        radius: Math.round(4 * Style.uiScaleRatio)
        color: HydraColor.mPrimary
        Accessible.name: I18n.tr("wallpaper.selector.engine-connected")
      }
    }

    NScrollView {
      id: scroll

      Layout.fillWidth: true
      Layout.fillHeight: true
      horizontalPolicy: ScrollBar.AlwaysOff
      verticalPolicy: ScrollBar.AsNeeded
      gradientColor: Qt.alpha(HydraColor.mSurfaceContainerLow, 0.5)
      showGradientMasks: false
      // Keeps the scrollbar beside the content instead of over the search input.
      reserveScrollbarSpace: true

      ColumnLayout {
        width: scroll.availableWidth
        spacing: Style.marginL

        // Destination monitor
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          NText {
            text: I18n.tr("wallpaper.selector.destination-monitor")
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnSurfaceVariant
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginXS

            NButton {
              readonly property bool active: Settings.data.wallpaper.setWallpaperOnAllMonitors

              text: I18n.tr("wallpaper.selector.all-monitors")
              icon: "devices"
              fontSize: Style.fontSizeXS
              iconSize: Style.fontSizeS
              fontWeight: Style.fontWeightMedium
              buttonRadius: Style.iRadiusM
              backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainer
              textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
              onClicked: root.monitorAllRequested()
            }

            Repeater {
              model: Quickshell.screens

              NButton {
                required property var modelData

                readonly property bool active: !Settings.data.wallpaper.setWallpaperOnAllMonitors && modelData.name === root.currentScreenName

                text: modelData.name || I18n.tr("wallpaper.selector.monitor-fallback")
                icon: "device-desktop"
                fontSize: Style.fontSizeXS
                iconSize: Style.fontSizeS
                fontWeight: Style.fontWeightMedium
                buttonRadius: Style.iRadiusM
                backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainer
                textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                onClicked: root.monitorRequested(modelData.name)
              }
            }
          }
        }

        // Search with the focused candidate's favorite toggle beside it
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS

          NTextInput {
            id: searchInput

            property bool syncing: false

            Layout.fillWidth: true
            inputIconName: "search"
            placeholderText: I18n.tr("wallpaper.selector.search-placeholder")
            fontSize: Style.fontSizeS
            showClearButton: true
            text: root.query

            Component.onCompleted: syncing = false

            onTextChanged: {
              if (!syncing) {
                root.searchQueryEdited(text);
              }
            }

            onAccepted: root.searchSubmitted()

            Keys.onEscapePressed: event => {
              if (text !== "") {
                text = "";
                root.searchQueryEdited("");
                event.accepted = true;
              } else {
                event.accepted = false;
              }
            }
          }

          NIconButton {
            Layout.alignment: Qt.AlignVCenter
            icon: root.isFavorite ? "heart-filled" : "heart"
            enabled: root.canFavorite
            tooltipText: root.isFavorite ? I18n.tr("wallpaper.selector.remove-favorite") : I18n.tr("wallpaper.selector.add-favorite")
            baseSize: Math.round(30 * Style.uiScaleRatio)
            colorBg: root.isFavorite ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
            colorFg: root.isFavorite ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
            colorBorder: "transparent"
            colorBorderHover: "transparent"
            onClicked: root.favoriteToggleRequested()
          }
        }

        Connections {
          target: root

          function onQueryChanged() {
            const input = searchInput.inputItem;
            if (input && input.text !== root.query) {
              searchInput.syncing = true;
              searchInput.text = root.query;
              searchInput.syncing = false;
            }
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: 0

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.round(30 * Style.uiScaleRatio)
            radius: Style.iRadiusS
            color: filterHeaderArea.containsMouse ? Qt.alpha(HydraColor.mOnSurface, Style.stateHoverOpacity) : "transparent"

            RowLayout {
              anchors.fill: parent
              anchors.leftMargin: Style.marginXS
              anchors.rightMargin: Style.marginXS
              spacing: Style.marginS

              NText {
                text: I18n.tr("wallpaper.selector.filters-count", {
                                "count": root.matchingCount
                              })
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurface
                Layout.fillWidth: true
              }

              NIcon {
                icon: root.filtersOpen ? "chevron-up" : "chevron-down"
                pointSize: Style.fontSizeS
                color: HydraColor.mOnSurfaceVariant
              }
            }

            MouseArea {
              id: filterHeaderArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.filtersOpen = !root.filtersOpen
            }
          }

          Flow {
            visible: root.filtersOpen
            Layout.fillWidth: true
            Layout.topMargin: Style.marginS
            spacing: Style.marginXS

            Repeater {
              model: root.contentFilters

              NButton {
                required property var modelData
                required property int index

                readonly property bool active: root.contentFilterIndex === index

                text: modelData.label
                fontSize: Style.fontSizeXS
                fontWeight: Style.fontWeightMedium
                buttonRadius: Style.iRadiusM
                backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainer
                textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                onClicked: root.contentFilterSelected(index)
              }
            }
          }

          ColumnLayout {
            visible: root.filtersOpen
            Layout.fillWidth: true
            Layout.topMargin: Style.marginM
            spacing: Style.marginM

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS

              NText {
                text: I18n.tr("wallpaper.selector.by-color")
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightMedium
                color: HydraColor.mOnSurfaceVariant
                Layout.fillWidth: true
              }

              NButton {
                visible: root.colorFilter !== null && root.colorFilter !== undefined
                text: I18n.tr("wallpaper.selector.clear-filter")
                fontSize: Style.fontSizeXS
                fontWeight: Style.fontWeightMedium
                buttonRadius: Style.iRadiusM
                backgroundColor: HydraColor.mSurfaceContainer
                textColor: HydraColor.mOnSurfaceVariant
                onClicked: root.colorFilterSelected(null)
              }
            }

            Flow {
              Layout.fillWidth: true
              spacing: Math.round(6 * Style.uiScaleRatio)

              Repeater {
                model: root.swatches

                Rectangle {
                  required property var modelData

                  readonly property bool active: root.colorFilter !== null && root.colorFilter !== undefined && root.colorFilter.key === modelData.key

                  width: Math.round(20 * Style.uiScaleRatio)
                  height: width
                  radius: width / 2
                  color: modelData.color
                  border.width: active ? Math.max(Style.borderM, 2) : Style.borderS
                  border.color: active ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOnSurface, 0.25)

                  Rectangle {
                    visible: parent.active
                    anchors.centerIn: parent
                    width: Math.round(6 * Style.uiScaleRatio)
                    height: width
                    radius: width / 2
                    color: HydraColor.mOnPrimary
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.colorFilterSelected(parent.active ? null : parent.modelData)
                  }
                }
              }
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.marginXS

              NButton {
                readonly property bool active: root.onlyFavorites

                text: I18n.tr("wallpaper.selector.favorites")
                icon: "heart"
                fontSize: Style.fontSizeXS
                iconSize: Style.fontSizeS
                buttonRadius: Style.iRadiusM
                backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainer
                textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                onClicked: root.onlyFavoritesToggled(!root.onlyFavorites)
              }
            }
          }
        }

        // Gallery presentation cluster
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginM

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginXS

            Repeater {
              model: root.modes

              NButton {
                required property var modelData

                readonly property bool active: root.galleryExpanded ? root.galleryMode === modelData.id : modelData.id === "slices"

                text: modelData.label
                fontSize: Style.fontSizeXS
                fontWeight: Style.fontWeightMedium
                buttonRadius: Style.iRadiusM
                backgroundColor: active ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainer
                textColor: active ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                onClicked: root.modeRequested(modelData.id)
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginXS

            NButton {
              text: root.galleryExpanded ? I18n.tr("wallpaper.selector.collapse-gallery") : I18n.tr("wallpaper.selector.expand-gallery")
              icon: root.galleryExpanded ? "minimize" : "maximize"
              fontSize: Style.fontSizeXS
              fontWeight: Style.fontWeightMedium
              iconSize: Style.fontSizeS
              buttonRadius: Style.iRadiusM
              backgroundColor: HydraColor.mSurfaceContainer
              textColor: HydraColor.mOnSurface
              onClicked: root.expandRequested()
            }

            NButton {
              text: I18n.tr("wallpaper.selector.presentation")
              icon: "presentation"
              fontSize: Style.fontSizeXS
              fontWeight: Style.fontWeightMedium
              iconSize: Style.fontSizeS
              buttonRadius: Style.iRadiusM
              backgroundColor: root.presentationMode ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainer
              textColor: root.presentationMode ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
              onClicked: root.presentationRequested()
            }
          }
        }

        // Playback and download disclosures grouped tightly
        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginXS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginXS

            WallpaperCollapsibleRow {
              Layout.fillWidth: true
              title: I18n.tr("wallpaper.selector.playback")
              icon: "player-play"
              expanded: root.playbackOpen
              onToggled: root.playbackOpen = !root.playbackOpen
            }

            NIconButton {
              Layout.alignment: Qt.AlignVCenter
              icon: (root.playbackAvailable ? root.playbackPaused : !root.previewPlaying) ? "player-play" : "player-pause"
              enabled: root.playbackAvailable || root.previewIsVideo
              tooltipText: {
                if (root.playbackAvailable) {
                  return root.playbackPaused ? I18n.tr("wallpaper.selector.resume-playback") : I18n.tr("wallpaper.selector.pause-playback");
                }
                return root.previewPlaying ? I18n.tr("wallpaper.selector.pause-preview") : I18n.tr("wallpaper.selector.resume-preview");
              }
              baseSize: Math.round(30 * Style.uiScaleRatio)
              colorBg: HydraColor.mSurfaceContainer
              colorFg: HydraColor.mOnSurfaceVariant
              colorBorder: "transparent"
              colorBorderHover: "transparent"
              onClicked: root.playPauseRequested()
            }
          }

          XWallpaperControls {
            visible: root.playbackOpen
            Layout.fillWidth: true
            showPause: true
            screenName: root.currentScreenName
          }

          WallpaperCollapsibleRow {
            Layout.fillWidth: true
            title: I18n.tr("wallpaper.selector.download")
            icon: "download"
            expanded: root.downloadOpen
            onToggled: root.downloadOpen = !root.downloadOpen
          }

          ColumnLayout {
            visible: root.downloadOpen
            Layout.fillWidth: true
            Layout.topMargin: Style.marginXS
            spacing: Style.marginXS

            NButton {
              Layout.fillWidth: true
              text: I18n.tr("wallpaper.selector.explore-and-download")
              icon: "world"
              fontSize: Style.fontSizeXS
              iconSize: Style.fontSizeS
              backgroundColor: HydraColor.mSurfaceContainer
              textColor: HydraColor.mOnSurface
              onClicked: root.exploreRequested()
            }

            NButton {
              Layout.fillWidth: true
              text: I18n.tr("wallpaper.selector.import-local")
              icon: "folder-open"
              fontSize: Style.fontSizeXS
              iconSize: Style.fontSizeS
              backgroundColor: HydraColor.mSurfaceContainer
              textColor: HydraColor.mOnSurface
              onClicked: root.importRequested()
            }

            NButton {
              visible: root.candidateIsWallhaven
              Layout.fillWidth: true
              text: I18n.tr("wallpaper.wallhaven.find-similar")
              icon: "photo-search"
              fontSize: Style.fontSizeXS
              iconSize: Style.fontSizeS
              backgroundColor: HydraColor.mSurfaceContainer
              textColor: HydraColor.mOnSurface
              onClicked: root.findSimilarRequested()
            }

            NButton {
              visible: root.candidateHasUrl
              Layout.fillWidth: true
              text: I18n.tr("wallpaper.selector.open-source-page")
              icon: "external-link"
              fontSize: Style.fontSizeXS
              iconSize: Style.fontSizeS
              backgroundColor: HydraColor.mSurfaceContainer
              textColor: HydraColor.mOnSurface
              onClicked: root.openCandidateUrlRequested()
            }
          }
        }

        // Details card for the focused candidate
        Rectangle {
          id: detailsCard

          readonly property bool localPending: root._kind === "local" && fileInfo.pending

          visible: root._kind !== "none"
          Layout.fillWidth: true
          implicitHeight: detailsLayout.implicitHeight + Style.marginM * 2
          radius: Style.iRadiusM
          color: HydraColor.mSurfaceContainerHigh

          ColumnLayout {
            id: detailsLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.marginM
            anchors.rightMargin: Style.marginM
            spacing: Style.marginM

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS

              NText {
                Layout.fillWidth: true
                text: I18n.tr("wallpaper.selector.details-title")
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurfaceVariant
                elide: Text.ElideRight
              }

              Rectangle {
                radius: height / 2
                implicitHeight: Math.round(20 * Style.uiScaleRatio)
                implicitWidth: typePill.implicitWidth + Style.marginS * 2
                color: HydraColor.mPrimaryContainer

                RowLayout {
                  id: typePill

                  anchors.centerIn: parent
                  spacing: Math.round(3 * Style.uiScaleRatio)

                  NIcon {
                    icon: root._typeIcon
                    pointSize: Style.fontSizeXS
                    color: HydraColor.mOnPrimaryContainer
                  }

                  NText {
                    text: I18n.tr(root._typeKey)
                    pointSize: Style.fontSizeXS
                    font.weight: Style.fontWeightSemiBold
                    color: HydraColor.mOnPrimaryContainer
                  }
                }
              }
            }

            NText {
              Layout.fillWidth: true
              text: root._detailTitle
              wrapMode: Text.WrapAnywhere
              maximumLineCount: 2
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              elide: Text.ElideRight
            }

            ColumnLayout {
              visible: detailsCard.localPending || (root._kind === "local" && !fileInfo.pending && !fileInfo.exists) || root._detailRows.length > 0
              Layout.fillWidth: true
              spacing: Style.marginS

              WallpaperDetailRow {
                visible: detailsCard.localPending
                icon: "clock"
                value: I18n.tr("wallpaper.selector.details-loading")
              }

              NText {
                visible: root._kind === "local" && !fileInfo.pending && !fileInfo.exists
                Layout.fillWidth: true
                text: I18n.tr("wallpaper.selector.details-unavailable")
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
                elide: Text.ElideRight
              }

              Repeater {
                model: root._detailRows

                WallpaperDetailRow {
                  required property var modelData

                  icon: modelData.icon
                  label: modelData.label
                  value: modelData.value
                  elideMiddle: modelData.elide === true
                }
              }
            }
          }
        }
      }
    }

    // Footer actions
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NButton {
        text: I18n.tr("common.cancel")
        outlined: true
        backgroundColor: HydraColor.mOnSurfaceVariant
        fontSize: Style.fontSizeS
        onClicked: root.cancelRequested()
      }

      Item {
        Layout.fillWidth: true
      }

      NButton {
        text: root.applying ? I18n.tr("wallpaper.wallhaven.downloading") : I18n.tr("common.apply")
        icon: root.applying ? "loader-2" : "check"
        enabled: root.applyEnabled && !root.applying
        fontSize: Style.fontSizeS
        backgroundColor: HydraColor.mPrimary
        textColor: HydraColor.mOnPrimary
        onClicked: root.applyRequested()
      }
    }
  }
}
