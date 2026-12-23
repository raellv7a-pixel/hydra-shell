import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Shared transaction/ownership header for native Umbriel Studio pages and
// NSettingsGroupPage headers. Save/revert actions live in the panel's global
// pending-changes bar.
ColumnLayout {
  id: root

  property var store: null
  property var ownershipPaths: []
  property bool showStoreHeader: true

  readonly property string storeError: root.store ? String(root.store.error || "") : ""
  readonly property bool storeLoaded: root.store ? root.store.loaded === true : false
  readonly property bool storeBusy: root.store ? root.store.busy === true : false
  readonly property bool storeDirty: root.store ? root.store.dirty === true : false
  readonly property bool storeErrorVisible: root.storeError !== "" && !root.storeDirty
  readonly property bool storeLoading: root.storeError === "" && !root.storeDirty
    && (!root.storeLoaded || root.storeBusy)
  readonly property var pageOwners: {
    if (!root.store || !root.ownershipPaths || root.ownershipPaths.length === 0)
      return [];
    return root.store.ownersFor(root.ownershipPaths);
  }

  Layout.fillWidth: true
  spacing: Style.marginS
  visible: root.showStoreHeader
    && (root.storeErrorVisible
        || root.pageOwners.length > 0
        || root.storeLoading)

  NText {
    visible: root.storeErrorVisible
    Layout.fillWidth: true
    text: root.storeError
    color: HydraColor.mError
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
    Accessible.role: Accessible.AlertMessage
  }

  NText {
    visible: root.storeLoaded && !root.storeBusy && root.pageOwners.length > 0
    Layout.fillWidth: true
    text: I18n.tr("studio.page.external-owned", { "owners": root.pageOwners.join(", ") })
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    visible: root.storeLoading
    Layout.fillWidth: true
    text: I18n.tr("studio.page.loading")
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
