pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

UmbrielSettingsPage {
  id: page

  property bool customOnly: false
  showStoreHeader: false
  readonly property real hostHeight: Math.max(0, scrollView.availableHeight)

  Component.onCompleted: {
    scrollView.topPadding = 0;
    scrollView.bottomPadding = 0;
    scrollView.showGradientMasks = false;
  }

  UmbrielKeybindsCard {
    Layout.fillWidth: true
    Layout.preferredHeight: Math.max(340, page.hostHeight)
    customOnly: page.customOnly
  }
}
