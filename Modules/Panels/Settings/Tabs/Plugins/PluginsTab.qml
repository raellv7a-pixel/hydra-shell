import QtQuick
import qs.Widgets

NSettingsGroupPage {
  id: root
  pageKey: "plugins"
  groups: [
    { key: "installed", labelKey: "common.installed", icon: "plugin", content: installedContent },
    { key: "available", labelKey: "common.available", icon: "download", content: availableContent },
    { key: "sources", labelKey: "common.sources", icon: "world", content: sourcesContent }
  ]

  Component {
    id: installedContent
    InstalledSubTab {
      onOpenCatalogRequested: root.selectGroup("available")
    }
  }
  Component { id: availableContent; AvailableSubTab {} }
  Component { id: sourcesContent; SourcesSubTab {} }
}
