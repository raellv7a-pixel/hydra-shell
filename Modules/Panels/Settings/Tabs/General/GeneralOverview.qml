import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Services.System
import qs.Services.UI
import qs.Widgets

NBox {
  id: root

  property ShellScreen screen: null
  readonly property string screenName: screen?.name || ""
  property int wallpaperRevision: 0
  readonly property string wallpaperPath: {
    root.wallpaperRevision;
    return WallpaperService.getWallpaper(root.screenName);
  }
  readonly property bool solidWallpaper: WallpaperService.isSolidColorPath(wallpaperPath)
  signal wallpaperRequested
  signal colorsRequested
  signal keybindsRequested
  signal compositorKeybindsRequested

  Layout.fillWidth: true
  implicitHeight: overviewRow.implicitHeight + Style.margin2L
  color: HydraColor.mSurfaceContainerLow
  forceOpaque: true
  border.width: 0
  radius: Style.radiusL

  Connections {
    target: WallpaperService
    function onWallpaperChanged(screenName, path) {
      if (screenName === root.screenName)
        root.wallpaperRevision++;
    }
  }

  RowLayout {
    id: overviewRow
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginL

    NBox {
      Layout.preferredWidth: Math.min(root.width * 0.34, 220 * Style.uiScaleRatio)
      Layout.minimumWidth: 0
      Layout.preferredHeight: Layout.preferredWidth * 9 / 16
      visible: root.width >= 560 * Style.uiScaleRatio
      color: root.solidWallpaper ? WallpaperService.getSolidColor(root.wallpaperPath) : HydraColor.mSurfaceContainerHigh
      forceOpaque: true
      border.width: 0
      radius: Style.radiusM

      NImageRounded {
        anchors.fill: parent
        radius: Style.radiusM
        imagePath: root.solidWallpaper ? "" : root.wallpaperPath
        fallbackIcon: root.solidWallpaper ? "" : "settings-wallpaper"
        imageSourceSize: Qt.size(Math.round(width), Math.round(height))
        Accessible.ignored: true
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("panels.general.overview-quick-access")
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: ["Hydra", HostService.osPretty, root.screen ? root.screen.width + " × " + root.screen.height : ""].filter(value => value !== "").join(" · ")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NButton {
          text: I18n.tr("common.wallpaper")
          icon: "settings-wallpaper"
          backgroundColor: HydraColor.mSecondaryContainer
          textColor: HydraColor.mOnSecondaryContainer
          onClicked: root.wallpaperRequested()
        }

        NButton {
          text: I18n.tr("panels.color-scheme.title")
          icon: "settings-color-scheme"
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          onClicked: root.colorsRequested()
        }

        NButton {
          text: I18n.tr("panels.general.overview-internal-shortcuts")
          icon: "keyboard"
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          onClicked: root.keybindsRequested()
        }

        NButton {
          visible: CompositorService.isUmbriel
          text: I18n.tr("panels.general.overview-compositor-shortcuts")
          icon: "app-window"
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          onClicked: root.compositorKeybindsRequested()
        }
      }
    }
  }
}
