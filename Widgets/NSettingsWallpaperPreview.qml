pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI

// Read-only: getWallpaper() can inherit/write a monitor entry, so use slot lookup.
ColumnLayout {
  id: root
  property var screen: null
  property bool compact: false
  property int wallpaperRevision: 0
  readonly property string screenName: screen?.name || ""
  readonly property real screenAspect: screen && screen.height > 0 ? screen.width / screen.height : 16 / 9
  readonly property int compactWidth: Math.round(128 * Style.uiScaleRatio)
  readonly property int compactHeight: Math.round(72 * Style.uiScaleRatio)
  readonly property string wallpaperPath: {
    // Track in-place cache updates notified by wallpaperChanged.
    root.wallpaperRevision;
    return WallpaperService.getWallpaperPathForSlot(screenName, Settings.data.colorSchemes.darkMode ? "dark" : "light") || WallpaperService.defaultWallpaper;
  }
  readonly property bool solidWallpaper: WallpaperService.isSolidColorPath(wallpaperPath)
  readonly property int imageFillMode: {
    switch (Settings.data.wallpaper.fillMode) {
    case "center":
      return Image.Pad;
    case "fit":
      return Image.PreserveAspectFit;
    case "stretch":
      return Image.Stretch;
    case "repeat":
      return Image.Tile;
    default:
      return Image.PreserveAspectCrop;
    }
  }

  Layout.fillWidth: !root.compact
  Layout.preferredWidth: root.compact ? root.compactWidth : -1
  Layout.preferredHeight: root.compact ? root.compactHeight : -1
  Layout.maximumWidth: root.compact ? root.compactWidth : Number.POSITIVE_INFINITY
  Layout.maximumHeight: root.compact ? root.compactHeight : Number.POSITIVE_INFINITY
  spacing: root.compact ? 0 : Style.marginS
  Connections {
    target: WallpaperService
    function onWallpaperChanged(screenName, path) {
      if (screenName === root.screenName)
        root.wallpaperRevision++;
    }
  }

  NText {
    Layout.fillWidth: true
    visible: !root.compact
    text: I18n.tr("settings.content.shared.wallpaper-preview") + (root.screenName !== "" ? " · " + root.screenName : "")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
  }
  Loader {
    Layout.fillWidth: true
    Layout.preferredHeight: root.compact ? root.compactHeight : Math.min(180 * Style.uiScaleRatio, width / root.screenAspect)
    active: root.visible
    sourceComponent: Item {
      Rectangle {
        id: viewport
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height * root.screenAspect)
        height: parent.height
        radius: root.compact ? Luminous.radius : 0
        color: root.solidWallpaper ? WallpaperService.getSolidColor(root.wallpaperPath) : Settings.data.wallpaper.fillColor
        clip: true
        Accessible.ignored: true
        Image {
          id: wallpaperImage
          anchors.fill: parent
          visible: !root.compact
          source: (root.compact || root.solidWallpaper) ? "" : root.wallpaperPath
          sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
          fillMode: root.imageFillMode
          asynchronous: true
          smooth: true
          mipmap: true
        }
        Loader {
          id: compactImageLoader
          anchors.fill: parent
          active: root.compact && !root.solidWallpaper && root.visible
          visible: active
          sourceComponent: NImageRounded {
            radius: Luminous.radius
            imagePath: root.wallpaperPath
            imageFillMode: root.imageFillMode
            imageSourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
          }
        }
        NIcon {
          anchors.centerIn: parent
          icon: "photo-off"
          visible: root.compact ? (compactImageLoader.item !== null && compactImageLoader.item.status === Image.Error) : (wallpaperImage.status === Image.Error)
          color: HydraColor.mOnSurfaceVariant
          Accessible.name: I18n.tr("settings.content.preview-unavailable")
        }
      }
    }
  }
  NText {
    Layout.fillWidth: true
    visible: !root.compact
    text: I18n.tr("settings.content.shared.wallpaper-preview-description")
    pointSize: Style.fontSizeXS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
  }
}
