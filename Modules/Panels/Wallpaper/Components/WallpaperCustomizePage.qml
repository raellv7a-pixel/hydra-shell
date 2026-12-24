import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Personalizações page: hosts the existing image grading card and the color
// palette editor, preserving their complete workflows.
NBox {
  id: root

  property string wallpaperPath: ""
  property string screenName: ""
  property var screen: null
  property int tabIndex: 0

  signal paletteOverrideChanged(var scheme)

  color: HydraColor.mSurfaceContainerLow
  radius: Style.radiusL

  function syncPaletteOverride() {
    paletteOverrideChanged(root.tabIndex === 1 ? paletteSheet.editingScheme : null);
  }

  onTabIndexChanged: syncPaletteOverride()

  StackLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    currentIndex: root.tabIndex

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      ColumnLayout {
        anchors.fill: parent
        spacing: Style.marginS

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginXS

          NButton {
            readonly property bool active: root.tabIndex === 0

            text: I18n.tr("wallpaper.selector.customize-grading")
            icon: "adjustments"
            fontSize: Style.fontSizeXS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            backgroundColor: active ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: active ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            onClicked: root.tabIndex = 0
          }

          NButton {
            readonly property bool active: root.tabIndex === 1

            text: I18n.tr("wallpaper.selector.customize-palette")
            icon: "palette"
            fontSize: Style.fontSizeXS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            backgroundColor: active ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: active ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            onClicked: root.tabIndex = 1
          }

          Item {
            Layout.fillWidth: true
          }
        }

        WallpaperGradingCard {
          Layout.fillWidth: true
          Layout.fillHeight: true
          wallpaperPath: root.wallpaperPath
          screenName: root.screenName
        }
      }
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      ColumnLayout {
        anchors.fill: parent
        spacing: Style.marginS

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginXS

          NButton {
            readonly property bool active: root.tabIndex === 0

            text: I18n.tr("wallpaper.selector.customize-grading")
            icon: "adjustments"
            fontSize: Style.fontSizeXS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            backgroundColor: active ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: active ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            onClicked: root.tabIndex = 0
          }

          NButton {
            readonly property bool active: root.tabIndex === 1

            text: I18n.tr("wallpaper.selector.customize-palette")
            icon: "palette"
            fontSize: Style.fontSizeXS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            backgroundColor: active ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: active ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            onClicked: root.tabIndex = 1
          }

          Item {
            Layout.fillWidth: true
          }
        }

        WallpaperPaletteSheet {
          id: paletteSheet
          Layout.fillWidth: true
          Layout.fillHeight: true
          screen: root.screen
          wallpaperPath: root.wallpaperPath
          screenName: root.screenName
          onEditingSchemeChanged: root.syncPaletteOverride()
        }
      }
    }
  }
}
