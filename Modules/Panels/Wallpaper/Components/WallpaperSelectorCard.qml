import QtQuick
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Wallpaper thumbnail tile shared by the expanded gallery modes and the
// favorites page. It owns thumbnail resolution so recycled delegates never
// show a stale image.
Item {
  id: root

  property var item: null
  property bool selected: false
  property bool current: false
  property bool showLabel: true
  property bool allowFavorite: true
  property bool poster: false
  property bool showBorder: true

  signal clicked
  signal doubleClicked
  signal favoriteToggled

  readonly property string path: item ? String(item.path || "") : ""
  readonly property string title: item ? String(item.name || item.title || path.split("/").pop() || "") : ""
  readonly property bool isVideo: item ? !!item.isVideo : false
  readonly property bool isFavorite: item ? !!item.isFavorite : false
  readonly property bool isRemote: path.indexOf("http://") === 0 || path.indexOf("https://") === 0
  readonly property bool hovered: hoverArea.containsMouse

  property string resolvedSource: ""
  property var thumbRequest: ({
                                "alive": true,
                                "generation": 0,
                                "path": ""
                              })

  function refreshThumbnail() {
    if (!thumbRequest) {
      return;
    }
    const request = thumbRequest;
    const generation = ++request.generation;
    request.path = path;
    if (path === "") {
      resolvedSource = "";
      return;
    }
    if (isRemote || !ImageCacheService.initialized) {
      resolvedSource = path;
      return;
    }
    resolvedSource = "";
    const requestedPath = path;
    ImageCacheService.getThumbnail(requestedPath, function (thumbPath, success) {
      if (!request.alive || generation !== request.generation || requestedPath !== request.path) {
        return;
      }
      root.resolvedSource = success && thumbPath !== "" ? thumbPath : requestedPath;
    });
  }

  Component.onDestruction: {
    if (thumbRequest) {
      thumbRequest.alive = false;
    }
  }
  onPathChanged: refreshThumbnail()
  Component.onCompleted: refreshThumbnail()

  GridView.onPooled: {
    if (thumbRequest) {
      thumbRequest.generation++;
      thumbRequest.path = "";
    }
    resolvedSource = "";
  }
  GridView.onReused: refreshThumbnail()

  Accessible.role: Accessible.ListItem
  Accessible.name: title
  Accessible.selected: selected || current

  Rectangle {
    anchors.fill: parent
    radius: root.poster ? Style.radiusS : Style.radiusM
    color: HydraColor.mSurfaceContainerHigh

    NIcon {
      anchors.centerIn: parent
      icon: root.isVideo ? "player-play" : "image"
      pointSize: Style.fontSizeXL
      color: HydraColor.mOnSurfaceVariant
    }
  }

  NImageRounded {
    id: thumb

    anchors.fill: parent
    radius: root.poster ? Style.radiusS : Style.radiusM
    imagePath: root.resolvedSource
    imageFillMode: Image.PreserveAspectCrop
    borderWidth: root.showBorder ? ((root.selected || root.current) ? Math.max(Style.borderM, 2) : Style.borderS) : 0
    borderColor: (root.selected || root.current) ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOutline, 0.25)
  }

  Rectangle {
    visible: root.showLabel
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    height: Math.round(44 * Style.uiScaleRatio)
    radius: root.poster ? Style.radiusS : Style.radiusM
    color: Qt.alpha(HydraColor.mShadow, root.hovered || root.current ? 0.62 : 0.38)

    NText {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: Style.marginS
      anchors.rightMargin: Style.marginS
      anchors.bottomMargin: Style.marginS
      text: root.title
      pointSize: Style.fontSizeXS
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnPrimary
      elide: Text.ElideMiddle
      verticalAlignment: Text.AlignVCenter
    }
  }

  Rectangle {
    visible: root.isVideo
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.margins: Style.marginS
    height: Math.round(18 * Style.uiScaleRatio)
    width: badgeRow.implicitWidth + Style.marginS * 2
    radius: height / 2
    color: Qt.alpha(HydraColor.mShadow, 0.65)

    Row {
      id: badgeRow
      anchors.centerIn: parent
      spacing: Style.marginXXS

      NIcon {
        anchors.verticalCenter: parent.verticalCenter
        icon: "player-play"
        pointSize: Style.fontSizeXXS
        color: HydraColor.mOnPrimary
      }

      NText {
        text: "LIVE"
        pointSize: Style.fontSizeXXS
        font.weight: Style.fontWeightBold
        color: HydraColor.mOnPrimary
      }
    }
  }

  Rectangle {
    visible: root.item && root.item.isApplied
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

  NIconButton {
    z: 3
    visible: root.allowFavorite && !root.isRemote
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: Style.marginXS
    baseSize: Math.round(26 * Style.uiScaleRatio)
    icon: root.isFavorite ? "heart-filled" : "heart"
    tooltipText: root.isFavorite ? I18n.tr("wallpaper.selector.remove-favorite") : I18n.tr("wallpaper.selector.add-favorite")
    colorBg: Qt.alpha(HydraColor.mSurfaceContainer, root.isFavorite ? 0.92 : 0.68)
    colorFg: root.isFavorite ? HydraColor.mError : HydraColor.mOnSurface
    colorBorder: "transparent"
    colorBorderHover: "transparent"
    onClicked: root.favoriteToggled()
  }

  MouseArea {
    id: hoverArea
    z: 2
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
    onDoubleClicked: root.doubleClicked()
  }
}
