pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

// Independent Umbriel page: a fixed transaction/ownership header over one
// scroll owned by the page. Navigation lives in the Settings sidebar category.
ColumnLayout {
  id: root

  property var ownershipUnits: []
  property bool showStoreHeader: true
  default property alias content: scrollContent.data
  readonly property alias scrollView: scroll
  readonly property var settingsStore: UmbrielSettingsStore
  readonly property var pageOwners: {
    if (!root.showStoreHeader || !root.ownershipUnits || root.ownershipUnits.length === 0)
      return [];
    const map = root.settingsStore.sectionOwners || ({});
    const result = [];
    for (const unit of root.ownershipUnits) {
      for (const owner of (map[unit] || [])) {
        if (result.indexOf(owner) === -1)
          result.push(owner);
      }
    }
    return result;
  }
  readonly property bool errorVisible: root.settingsStore.error !== "" && !root.settingsStore.dirty

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginM

  Component.onCompleted: {
    if (root.showStoreHeader && (!root.settingsStore.loaded || !root.settingsStore.dirty) && !root.settingsStore.busy)
      root.settingsStore.refresh();
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    readonly property bool loading: root.settingsStore.busy && !root.settingsStore.dirty
    visible: root.showStoreHeader && (loading || root.errorVisible || root.pageOwners.length > 0)

    NText {
      visible: parent.loading
      Layout.fillWidth: true
      text: I18n.tr("studio.page.loading")
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.errorVisible
      text: root.settingsStore.error
      color: HydraColor.mError
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: root.pageOwners.length > 0
      text: I18n.tr("panels.umbriel.externally-owned", {
                      "owners": root.pageOwners.join(", ")
                    })
      color: HydraColor.mError
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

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

    ColumnLayout {
      id: scrollContent
      width: scroll.availableWidth
      spacing: Style.marginL
    }
  }
}
