import QtQuick
import "../Views"
import qs.Commons
import qs.Widgets

// Gerenciar page: keeps the full local gallery (browse folders, sorting,
// view modes, hidden files, refresh) available as its own surface.
NBox {
  id: root

  property var targetScreen: null
  property string filterText: ""
  property var upscalePrompt: null

  signal previewRequested(var candidate)

  color: HydraColor.mSurfaceContainerLow
  radius: Style.radiusL

  WallpaperLocalGallery {
    anchors.fill: parent
    anchors.margins: Style.marginL
    targetScreen: root.targetScreen
    filterText: root.filterText
    upscalePrompt: root.upscalePrompt
    onPreviewRequested: candidate => root.previewRequested(candidate)
  }
}
