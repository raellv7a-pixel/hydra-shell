pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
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

  property var _searchHost: null
  property string _highlightKey: ""
  property string _lastRevealKey: ""

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginM

  Component.onCompleted: {
    root._attachSearchContext();
    if (!root.store.loaded || !root.store.dirty)
      root.store.refresh();
  }

  onParentChanged: {
    if (!root._searchHost)
      root._attachSearchContext();
  }

  Connections {
    target: root._searchHost
    ignoreUnknownSignals: true

    function onHighlightLabelKeyChanged() {
      root._highlightKey = root._searchHost ? String(root._searchHost.highlightLabelKey || "") : "";
      root._syncSearchReveal();
    }
  }

  Connections {
    target: SettingsSearchService

    function onStudioIndexRevisionChanged() {
      root._lastRevealKey = "";
      root._syncSearchReveal();
    }
  }

  function _attachSearchContext() {
    if (root._searchHost)
      return;
    const host = SettingsSearchService.settingsContentFor(root);
    if (!host)
      return;
    root._searchHost = host;
    root._highlightKey = String(host.highlightLabelKey || "");
    root._syncSearchReveal();
  }

  function _syncSearchReveal() {
    SettingsSearchService.syncStudioHighlight(root._highlightKey);
    root._applyPageReveal();
  }

  function _applyPageReveal() {
    if (root._highlightKey === "") {
      root._lastRevealKey = "";
      return;
    }
    if (root._highlightKey === root._lastRevealKey || root["advancedOpen"] !== false)
      return;
    const info = SettingsSearchService.studioTargetForKey(root._highlightKey);
    if (!info)
      return;
    root._lastRevealKey = root._highlightKey;
    const target = String(info.path || "");
    if (target === "")
      return;
    if (!root._hasStudioFieldPath(scrollContent, target))
      root["advancedOpen"] = true;
  }

  function _hasStudioFieldPath(item, target) {
    if (!item)
      return false;
    if (typeof item.hasStudioFieldPath === "function" && item.hasStudioFieldPath(target))
      return true;
    const children = item.children || [];
    for (let i = 0; i < children.length; i++) {
      if (root._hasStudioFieldPath(children[i], target))
        return true;
    }
    return false;
  }

  UmbrielStudioHeader {
    showStoreHeader: root.showStoreHeader
    store: root.store
    ownershipPaths: root.ownershipPaths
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
        // Lazy page sections keep their scroll position on the Loader.
        const content = item instanceof Loader ? item.item : item;
        if (!content || !content.visible)
          continue;
        const section = content instanceof NSettingsSection ? content
                      : Array.from(content.children).find(child => child instanceof NSettingsSection);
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
