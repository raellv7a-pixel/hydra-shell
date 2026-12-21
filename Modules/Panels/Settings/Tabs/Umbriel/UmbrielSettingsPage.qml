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
    visible: root.showStoreHeader && (root.settingsStore.error !== "" || root.pageOwners.length > 0 || root.settingsStore.dirty || root.settingsStore.busy)

    NText {
      visible: root.settingsStore.error !== ""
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

    ColumnLayout {
      Layout.fillWidth: true
      visible: root.settingsStore.dirty || root.settingsStore.busy
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: root.settingsStore.busy ? I18n.tr("panels.umbriel.validating") : I18n.tr("panels.umbriel.unsaved")
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS
        Item {
          Layout.fillWidth: true
        }
        NButton {
          text: I18n.tr("panels.umbriel.revert")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          enabled: root.settingsStore.dirty && !root.settingsStore.busy
          onClicked: root.settingsStore.revert()
        }
        NButton {
          text: root.settingsStore.busy ? I18n.tr("panels.umbriel.validating") : I18n.tr("panels.umbriel.save")
          enabled: root.settingsStore.loaded && root.settingsStore.dirty && !root.settingsStore.busy
          onClicked: root.settingsStore.save()
        }
      }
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
