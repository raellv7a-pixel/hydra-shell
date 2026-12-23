import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root
  readonly property alias scrollView: scroll
  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginM

  NScrollView {
    id: scroll
    Layout.fillWidth: true
    Layout.fillHeight: true
    horizontalPolicy: ScrollBar.AlwaysOff
    verticalPolicy: ScrollBar.AsNeeded
    leftPadding: 0
    topPadding: 0
    bottomPadding: Style.marginL
    userRightPadding: 0
    reserveScrollbarSpace: true
    showGradientMasks: true
    gradientColor: HydraColor.mSurfaceContainer

    KeybindsSubTab {
      width: scroll.availableWidth
    }
  }
}
