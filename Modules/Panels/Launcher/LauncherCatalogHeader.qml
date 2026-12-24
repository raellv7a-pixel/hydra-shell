import QtQuick
import qs.Commons
import qs.Widgets

NBox {
  id: root
  required property var launcher
  color: Luminous.surface
  forceOpaque: true
  border.width: 0
  radius: Style.radiusL
  LauncherCover {
    anchors.fill: parent
    visible: root.launcher.hasCoverBanner && path !== ""
    path: root.launcher.profileWallpaperPath
    radius: root.radius
    Accessible.ignored: true
  }
  // Compact contrast guard keeps the image-only banner readable underneath.
  Rectangle {
    anchors.fill: parent
    radius: root.radius
    color: Qt.alpha(HydraColor.mShadow, 0.12)
    visible: root.launcher.hasCoverBanner && root.launcher.profileWallpaperPath !== ""
    Accessible.ignored: true
  }
}
