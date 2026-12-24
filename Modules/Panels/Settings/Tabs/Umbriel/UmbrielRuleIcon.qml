pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.Commons
import qs.Widgets

// Application artwork shared by rule targets, pickers and demonstrations.
// Falls back to a monochrome Tabler icon when the theme has no app image.
Item {
  id: root

  property string appId: ""
  property string iconName: ""
  property string fallbackIcon: "apps"
  property real iconSize: 20
  property color fallbackColor: HydraColor.mOnSurface

  readonly property string source: root.resolveSource()
  readonly property bool hasImage: root.source !== ""

  implicitWidth: Math.round(root.iconSize * Style.uiScaleRatio)
  implicitHeight: implicitWidth

  function resolveSource() {
    try {
      if (typeof ThemeIcons === "undefined")
        return "";
      if (root.iconName !== "") {
        const byName = ThemeIcons.iconFromName(root.iconName, "application-x-executable");
        if (byName)
          return String(byName);
      }
      if (root.appId !== "") {
        const byApp = ThemeIcons.iconForAppId(root.appId.toLowerCase(), "application-x-executable");
        if (byApp)
          return String(byApp);
      }
    } catch (error) {}
    return "";
  }

  IconImage {
    anchors.fill: parent
    visible: root.hasImage
    source: root.hasImage ? root.source : ""
    asynchronous: true
    Accessible.ignored: true
  }

  NIcon {
    anchors.centerIn: parent
    visible: !root.hasImage
    icon: root.fallbackIcon
    pointSize: Math.max(1, root.iconSize * 0.82)
    color: root.fallbackColor
    Accessible.ignored: true
  }
}
