import QtQuick
import Quickshell
import "Helpers/LauncherArtwork.js" as LauncherArtwork
import qs.Commons
import qs.Widgets

Item {
  id: root
  required property var folder
  property real iconSize: Settings.data.appLauncher.folderIconSize
  readonly property string colorKey: LauncherArtwork.folderColor(folder)
  readonly property color plateColor: {
    switch (root.colorKey) {
    case "secondary":
      return HydraColor.mSecondaryContainer;
    case "tertiary":
      return HydraColor.mTertiaryContainer;
    case "neutral":
      return HydraColor.mSurfaceContainerHighest;
    default:
      return HydraColor.mPrimaryContainer;
    }
  }
  readonly property var semanticNames: ({ tools: ["applications-utilities", "applications-system"], productivity: ["applications-office"], creativity: ["applications-graphics"], social: ["applications-internet"], games: ["applications-games"], media: ["applications-multimedia"] })
  readonly property var manualNames: ({ folder: "folder", briefcase: "folder-documents", code: "applications-development", palette: "applications-graphics", music: "folder-music", users: "folder-publicshare", "device-gamepad": "applications-games", star: "folder-favorites" })
  readonly property string systemSource: {
    if (Settings.data.appLauncher.folderIconSource !== "system") return "";
    const names = folder.mode === "smart" ? semanticNames[folder.id] || [] : [manualNames[folder.icon] || folder.icon || "folder"];
    for (const name of names) {
      const source = Quickshell.iconPath(name, true);
      if (source) return source;
    }
    return "";
  }
  readonly property bool useSystem: systemSource !== "" && systemImage.status !== Image.Error
  readonly property string artworkIcon: LauncherArtwork.folderIcon(folder)
  implicitWidth: Math.round(Math.max(24, Math.min(48, iconSize)) * Style.uiScaleRatio)
  implicitHeight: implicitWidth
  Accessible.ignored: true
  Rectangle {
    anchors.fill: parent
    radius: Math.round(root.implicitWidth * 0.28)
    color: Qt.alpha(root.plateColor, 0.72)
    border.width: Style.borderS
    border.color: Qt.alpha(HydraColor.mOutline, 0.18)
  }
  Image {
    id: systemImage
    anchors.fill: parent
    anchors.margins: Math.round(root.implicitWidth * 0.13)
    source: root.systemSource
    visible: root.useSystem
    sourceSize: Qt.size(root.implicitWidth, root.implicitWidth)
    fillMode: Image.PreserveAspectFit
    asynchronous: true
  }
  NColorIcon {
    anchors.fill: parent
    anchors.margins: Math.round(root.implicitWidth * 0.11)
    visible: !root.useSystem && root.folder.mode !== "manual"
    icon: visible ? root.artworkIcon : ""
    size: root.implicitWidth
  }
  NIcon {
    anchors.centerIn: parent
    visible: !root.useSystem && root.folder.mode === "manual"
    icon: visible ? root.folder.icon || "folder" : ""
    pointSize: root.implicitWidth * 0.62 * 72 / (Screen.logicalPixelDensity * 25.4)
    applyUiScale: false
    color: root.colorKey === "secondary" ? HydraColor.mOnSecondaryContainer
         : root.colorKey === "tertiary" ? HydraColor.mOnTertiaryContainer
         : root.colorKey === "neutral" ? HydraColor.mOnSurface : HydraColor.mOnPrimaryContainer
  }
}
