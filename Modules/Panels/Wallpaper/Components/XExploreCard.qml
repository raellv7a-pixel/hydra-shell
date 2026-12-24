import QtQuick
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Single result tile for XExplore's virtualized grid.
Item {
  id: root

  property var item: null
  property string thumb: ""
  property bool current: false
  property bool busy: false
  property bool downloaded: false

  readonly property bool hovered: mouseArea.containsMouse
  readonly property bool isVideo: root.item !== null && root.item.media === "video"
  readonly property bool localItem: root.item !== null && root.item.kind === "local"
  readonly property string localPath: root.localItem ? String(root.item.path || root.item.id || "") : ""
  readonly property string displayThumb: root.localItem ? root._cachedThumb : root.thumb

  property string _cachedThumb: ""
  property int _thumbGeneration: 0

  function refreshThumbnail() {
    const generation = ++root._thumbGeneration;
    if (!root.localItem) {
      root._cachedThumb = "";
      return;
    }
    const requestedPath = root.localPath;
    if (requestedPath === "") {
      root._cachedThumb = "";
      return;
    }
    if (!ImageCacheService.initialized) {
      root._cachedThumb = requestedPath;
      return;
    }
    root._cachedThumb = "";
    ImageCacheService.getThumbnail(requestedPath, function (path, success) {
      if (generation !== root._thumbGeneration || requestedPath !== root.localPath) {
        return;
      }
      root._cachedThumb = success && path !== "" ? path : requestedPath;
    });
  }

  Component.onCompleted: refreshThumbnail()
  onItemChanged: refreshThumbnail()
  onLocalPathChanged: refreshThumbnail()
  onLocalItemChanged: refreshThumbnail()

  GridView.onPooled: {
    root._thumbGeneration++;
    root._cachedThumb = "";
  }
  GridView.onReused: refreshThumbnail()

  signal activated

  activeFocusOnTab: false
  Accessible.role: Accessible.ListItem
  Accessible.name: root.item ? (root.item.title || root.item.id || "") : ""
  Accessible.onPressAction: root.activated()

  Rectangle {
    id: frame
    anchors.fill: parent
    radius: Style.radiusXS
    color: HydraColor.mSurfaceContainerHigh
    clip: true

    NImageRounded {
      anchors.fill: parent
      radius: Style.radiusXS
      imagePath: root.displayThumb
      fallbackIcon: root.isVideo ? "video" : "image"
      fallbackIconSize: Style.fontSizeXL
      imageFillMode: Image.PreserveAspectCrop
      imageSourceSize: Qt.size(Math.max(1, Math.round(width * 1.4)), Math.max(1, Math.round(height * 1.4)))
    }

    Rectangle {
      anchors.fill: parent
      radius: Style.radiusXS
      color: Qt.alpha(HydraColor.mPrimary, 0.08)
      visible: root.hovered && !root.current
    }

    Rectangle {
      anchors.fill: parent
      radius: Style.radiusXS
      color: "transparent"
      border.width: root.current ? Style.borderM : (root.hovered ? Style.borderS : 0)
      border.color: root.current ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOnSurface, 0.45)
    }

    Rectangle {
      visible: root.isVideo
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.margins: Style.marginS
      width: Math.round(24 * Style.uiScaleRatio)
      height: width
      radius: width / 2
      color: Qt.rgba(HydraColor.mSurfaceContainerLowest.r, HydraColor.mSurfaceContainerLowest.g, HydraColor.mSurfaceContainerLowest.b, 0.72)

      NIcon {
        anchors.centerIn: parent
        icon: "player-play"
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnSurface
      }
    }

    Rectangle {
      visible: root.downloaded && !root.busy
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.marginS
      width: Math.round(22 * Style.uiScaleRatio)
      height: width
      radius: width / 2
      color: HydraColor.mPrimary

      NIcon {
        anchors.centerIn: parent
        icon: "check"
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnPrimary
      }
    }

    Rectangle {
      anchors.fill: parent
      visible: root.busy
      color: Qt.rgba(HydraColor.mSurfaceContainerLowest.r, HydraColor.mSurfaceContainerLowest.g, HydraColor.mSurfaceContainerLowest.b, 0.55)

      NBusyIndicator {
        anchors.centerIn: parent
        running: Style.motionEnabled
        size: Math.round(24 * Style.uiScaleRatio)
        color: HydraColor.mOnSurface
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.activated()
  }
}
