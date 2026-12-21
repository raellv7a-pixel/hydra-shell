pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

// Base for every native Umbriel Studio page: fixed transaction/ownership
// header over one vertical page scroll. Navigation lives in the sidebar.
ColumnLayout {
  id: root

  property var ownershipPaths: []
  property bool showStoreHeader: true
  readonly property var store: UmbrielStudioStore
  readonly property alias scrollView: scroll
  default property alias content: scrollContent.data
  readonly property var pageOwners: {
    if (!root.showStoreHeader || !root.ownershipPaths || root.ownershipPaths.length === 0)
      return [];
    return root.store.ownersFor(root.ownershipPaths);
  }

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginM

  Component.onCompleted: {
    if (!root.store.loaded || !root.store.dirty)
      root.store.refresh();
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    visible: root.showStoreHeader && (root.store.error !== ""
                                      || root.pageOwners.length > 0
                                      || root.store.dirty
                                      || root.store.busy
                                      || !root.store.loaded)

    NText {
      visible: root.store.error !== ""
      Layout.fillWidth: true
      text: root.store.error
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
      Accessible.role: Accessible.AlertMessage
    }

    NText {
      visible: root.store.loaded && !root.store.busy && root.pageOwners.length > 0
      Layout.fillWidth: true
      text: I18n.tr("studio.page.external-owned", { "owners": root.pageOwners.join(", ") })
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: !root.store.loaded && root.store.error === ""
      Layout.fillWidth: true
      text: I18n.tr("studio.page.loading")
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    ColumnLayout {
      Layout.fillWidth: true
      visible: root.store.loaded && (root.store.dirty || root.store.busy)
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: root.store.busy
              ? (root.store.dirty ? I18n.tr("studio.page.validating") : I18n.tr("studio.page.loading"))
              : I18n.tr("studio.page.unsaved")
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginS
        Item { Layout.fillWidth: true }
        NButton {
          text: I18n.tr("studio.page.revert")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          enabled: root.store.dirty && !root.store.busy
          onClicked: root.store.revert()
        }
        NButton {
          text: root.store.busy ? I18n.tr("studio.page.validating") : I18n.tr("studio.page.save")
          enabled: root.store.loaded && root.store.dirty && !root.store.busy
          onClicked: root.store.save()
        }
      }
    }
  }

  NComboBox {
    Layout.fillWidth: true
    minimumWidth: 320
    label: I18n.tr("studio.page.jump")
    visible: model.length > 1
    model: {
      const sections = [];
      for (const item of scrollContent.children) {
        if (!item.visible)
          continue;
        const section = item instanceof NSettingsSection ? item
                      : Array.from(item.children).find(child => child instanceof NSettingsSection);
        if (section && section.visible && section.title)
          sections.push({ key: String(sections.length), name: section.title, target: item });
      }
      return sections;
    }
    currentKey: {
      const y = scroll.contentItem.contentY + Style.marginL;
      for (let i = model.length - 1; i > 0; --i) {
        if (model[i].target.y <= y)
          return model[i].key;
      }
      return model.length ? model[0].key : "";
    }
    onSelected: key => {
      const section = model[Number(key)];
      if (section)
        scroll.contentItem.contentY = scroll.clampScrollY(section.target.y - Style.marginM);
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
      enabled: root.store.loaded && !root.store.busy
    }
  }
}
