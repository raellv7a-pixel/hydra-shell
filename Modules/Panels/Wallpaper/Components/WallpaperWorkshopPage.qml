import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../Views"
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Oficina page: online providers already wired in the shell. Wallhaven,
// MoeWalls and MotionBGS keep their own download/apply flow; the panel's
// inspector previews and commits the current candidate.
NBox {
  id: root

  property int screenIndex: 0
  property string screenName: ""
  property string query: ""
  property var upscalePrompt: null
  property string sourceKey: "wallhaven"

  signal previewRequested(var candidate)
  signal wallhavenQueryChanged(string query)
  signal wallhavenSettingsRequested(var anchorItem)

  color: HydraColor.mSurfaceContainerLow
  radius: Style.radiusL

  readonly property var sources: [
    {
      "id": "wallhaven",
      "label": I18n.tr("wallpaper.panel.source-wallhaven"),
      "icon": "world"
    },
    {
      "id": "moewalls",
      "label": I18n.tr("wallpaper.panel.source-moewalls"),
      "icon": "player-play"
    },
    {
      "id": "motionbgs",
      "label": I18n.tr("wallpaper.panel.source-motionbgs"),
      "icon": "movie"
    }
  ]

  readonly property var wallhavenView: wallhavenLoader.item
  readonly property var moeWallsView: moeWallsLoader.item
  readonly property var motionBgsView: motionBgsLoader.item

  function activeVideoView() {
    return sourceKey === "moewalls" ? moeWallsView : (sourceKey === "motionbgs" ? motionBgsView : null);
  }

  function activateCurrentSourceIfNeeded() {
    if (!visible) {
      return;
    }
    const view = wallhavenView;
    if (sourceKey === "wallhaven" && view && (!view.initialized || view.wallpapers.length === 0)) {
      view.activate(false);
    }
  }

  onSourceKeyChanged: activateCurrentSourceIfNeeded()
  onVisibleChanged: if (visible) {
    activateCurrentSourceIfNeeded();
  }

  function searchWallhaven(text) {
    const view = wallhavenView;
    if (sourceKey === "wallhaven" && view) {
      Settings.data.wallpaper.wallhavenQuery = text;
      view.search(text);
    }
  }

  function candidateForIndex(index) {
    if (sourceKey === "wallhaven") {
      const view = wallhavenView;
      if (view && index >= 0 && index < view.wallpapers.length) {
        const item = view.wallpapers[index];
        return {
          "source": "wallhaven",
          "path": item.thumbs?.large || item.thumbs?.original || item.path || "",
          "title": item.id ? "Wallhaven #" + item.id : "",
          "data": item,
          "meta": {
            "resolution": item.resolution || "",
            "format": item.file_type || "",
            "sizeBytes": item.file_size || 0,
            "category": item.category || "",
            "purity": item.purity || "",
            "views": item.views || 0,
            "favorites": item.favorites || 0,
            "url": item.url || ""
          }
        };
      }
      return null;
    }
    const view = activeVideoView();
    if (!view) {
      return null;
    }
    const results = view.providerService?.currentResults || [];
    if (index >= 0 && index < results.length) {
      return view.candidateFor(results[index]);
    }
    return null;
  }

  function applyCandidate(candidate) {
    if (!candidate) {
      return;
    }
    if (candidate.source === "wallhaven") {
      wallhavenView?.downloadAndApply(candidate.data);
      return;
    }
    if (candidate.source === "video") {
      activeVideoView()?.downloadAndApply(candidate.data);
    }
  }

  function isApplying(candidate) {
    if (!candidate) {
      return false;
    }
    if (candidate.source === "wallhaven") {
      return WallhavenService.isDownloading(candidate.data?.id ?? "");
    }
    if (candidate.source === "video") {
      const view = activeVideoView();
      return !!view && view.applyingVideoId === String(candidate.data?.id ?? "");
    }
    return false;
  }

  function findSimilar(wallpaperId) {
    const view = wallhavenView;
    if (wallpaperId && view) {
      view.findSimilar(wallpaperId);
    }
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NText {
        text: I18n.tr("wallpaper.selector.workshop")
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnSurface
      }

      Item {
        Layout.fillWidth: true
      }

      NIconButton {
        id: wallhavenSettingsButton
        visible: root.sourceKey === "wallhaven"
        icon: "settings"
        tooltipText: I18n.tr("wallpaper.panel.wallhaven-settings-title")
        baseSize: Style.baseWidgetSize * 0.8
        colorBg: HydraColor.mSurfaceContainerHigh
        colorFg: HydraColor.mOnSurfaceVariant
        colorBorder: "transparent"
        colorBorderHover: "transparent"
          onClicked: root.wallhavenSettingsRequested(wallhavenSettingsButton)
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginXS

      Repeater {
        model: root.sources

        NButton {
          required property var modelData

          readonly property bool active: root.sourceKey === modelData.id

          text: modelData.label
          icon: modelData.icon
          fontSize: Style.fontSizeXS
          iconSize: Style.fontSizeS
          buttonRadius: Style.iRadiusM
          backgroundColor: active ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
          textColor: active ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
          onClicked: {
            root.sourceKey = modelData.id;
            root.previewRequested(null);
          }
        }
      }
    }

    StackLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      currentIndex: root.sourceKey === "moewalls" ? 1 : (root.sourceKey === "motionbgs" ? 2 : 0)

      Loader {
        id: wallhavenLoader

        Layout.fillWidth: true
        Layout.fillHeight: true
        active: root.visible && root.sourceKey === "wallhaven"
        sourceComponent: Component {
          WallhavenView {
            screenIndex: root.screenIndex
            upscalePrompt: root.upscalePrompt
            onSearchQueryRequested: query => root.wallhavenQueryChanged(query)
            onPreviewRequested: candidate => root.previewRequested(candidate)
          }
        }
        onLoaded: Qt.callLater(() => root.activateCurrentSourceIfNeeded())
      }

      Loader {
        id: moeWallsLoader

        Layout.fillWidth: true
        Layout.fillHeight: true
        active: root.visible && root.sourceKey === "moewalls"
        sourceComponent: Component {
          MoeWallsView {
            screenName: root.screenName
            onPreviewRequested: candidate => root.previewRequested(candidate)
          }
        }
      }

      Loader {
        id: motionBgsLoader

        Layout.fillWidth: true
        Layout.fillHeight: true
        active: root.visible && root.sourceKey === "motionbgs"
        sourceComponent: Component {
          MotionBgsView {
            screenName: root.screenName
            onPreviewRequested: candidate => root.previewRequested(candidate)
          }
        }
      }
    }
  }
}
