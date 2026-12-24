pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "General"
import qs.Widgets

NSettingsGroupPage {
  id: root
  property ShellScreen screen: null
  signal wallpaperRequested()
  signal colorsRequested()
  signal interfaceRequested()
  pageKey: "general"
  groups: [
    {
      key: "basics",
      labelKey: "panels.general.tab-basics",
      icon: "settings",
      content: basicsContent
    }
  ]

  Component {
    id: basicsContent
    BasicsSubTab {
      onWallpaperRequested: root.wallpaperRequested()
      onColorsRequested: root.colorsRequested()
      onInterfaceRequested: root.interfaceRequested()
    }
  }
}
