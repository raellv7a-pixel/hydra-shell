import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Item {
  id: root
  required property var launcher
  property var folder: launcher.activeFolder
  property real connectorX: width / 2
  readonly property var subfolders: folder?.children || []
  readonly property var entries: subfolders.concat(folder?.entries || [])
  readonly property bool manual: folder?.mode === "manual"
  readonly property int openAllCount: folder?.entries.length || 0
  readonly property int columns: Math.max(1, Math.min(3, Math.floor((width - launcher.metrics.padding * 2) / (240 * Style.uiScaleRatio))))
  readonly property real rowHeight: launcher.metrics.folderAppHeight + launcher.metrics.gapS
  readonly property real gridHeight: entries.length > 0 ? Math.max(1, Math.ceil(entries.length / columns)) * rowHeight - launcher.metrics.gapS : launcher.metrics.emptyStateHeight
  readonly property real actionHeight: Math.round(340 * Style.uiScaleRatio)
  readonly property string openAllConfirmText: I18n.trp("launcher-home.open-all-confirm", root.openAllCount)
  readonly property bool openAllButtonVisible: openAllButton.visible
  property bool confirmOpenAll: false
  implicitHeight: launcher.metrics.padding * 2 + headerRow.implicitHeight + launcher.metrics.gapL
                  + (confirmOpenAll ? confirmRow.implicitHeight + Style.margin2M + launcher.metrics.gapM : 0)
                  + (launcher.appPanelOpen ? actionHeight : gridHeight)
  Accessible.role: Accessible.Pane
  Accessible.name: folder?.name || ""

  onFolderChanged: {
    confirmOpenAll = false;
    refreshDropRegistration();
  }
  onVisibleChanged: if (!visible) confirmOpenAll = false
  Connections {
    target: root.launcher
    function onActiveFolderIdChanged() { root.refreshDropRegistration(); }
    function onActiveSubfolderIdChanged() { root.refreshDropRegistration(); }
  }
  Component.onCompleted: refreshDropRegistration()
  Component.onDestruction: root.launcher.unregisterDropTarget(root)

  function refreshDropRegistration() {
    if (!root.launcher || !root.folder)
      return;
    if (root.manual) {
      root.launcher.registerDropTarget(root, {
        "kind": "folderPanel",
        "folderId": root.launcher.activeFolderId,
        "childId": root.launcher.activeSubfolderId || "",
        "manual": true,
        "label": root.folder.name || "",
        "token": "folder-panel:" + root.launcher.activeFolderId + ":" + (root.launcher.activeSubfolderId || "")
      });
    } else {
      root.launcher.unregisterDropTarget(root);
    }
  }

  function requestOpenAll() {
    const apps = root.folder?.entries || [];
    if (apps.length === 0)
      return;
    if (apps.length === 1) {
      activateAll();
      return;
    }
    confirmOpenAll = true;
    Qt.callLater(() => { if (confirmCancel) confirmCancel.forceActiveFocus(); });
  }
  function cancelOpenAll() {
    confirmOpenAll = false;
    Qt.callLater(() => {
                   if (openAllButton && openAllButton.visible)
                     openAllButton.forceActiveFocus();
                   else if (closeButton)
                     closeButton.forceActiveFocus();
                 });
  }
  function activateAll() {
    const apps = (root.folder?.entries || []).slice();
    root.confirmOpenAll = false;
    for (const entry of apps)
      root.launcher.activateEntry(entry);
  }

  function focusFirst() {
    if (apps.count) {
      apps.currentIndex = 0;
      apps.positionViewAtBeginning();
      Qt.callLater(() => { if (apps.currentItem) apps.currentItem.forceActiveFocus(); });
    } else if (emptyAddButton.visible) {
      emptyAddButton.forceActiveFocus();
    } else closeButton.forceActiveFocus();
  }
  function focusApp(appId) {
    for (let i = 0; i < root.entries.length; ++i) {
      const entry = root.entries[i];
      if ((entry.appId || entry.usageKey || entry.id) === appId) {
        apps.currentIndex = i;
        apps.positionViewAtIndex(i, GridView.Contain);
        Qt.callLater(() => {
                       const item = apps.itemAtIndex(i);
                       if (item) {
                         item.forceActiveFocus();
                         root.launcher.ensureHomeItemVisible(item);
                       }
                     });
        return;
      }
    }
  }
  function focusSubfolder(folderId) {
    for (let i = 0; i < root.subfolders.length; ++i) {
      if (root.subfolders[i].id === folderId && apps.itemAtIndex(i)) {
        apps.currentIndex = i;
        apps.positionViewAtIndex(i, GridView.Contain);
        apps.itemAtIndex(i).forceActiveFocus();
        return;
      }
    }
  }
  function navigate(index, event) {
    if (launcher.appPanelOpen && launcher.handleAppPanelKeyPress(event)) return;
    if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier)) {
      launcher.handleHomeItemKey(event, apps.currentItem);
      return;
    }
    if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
      if (apps.currentItem && apps.currentItem.contextRequested)
        apps.currentItem.contextRequested();
      event.accepted = true;
      return;
    }
    let next = index;
    if (event.key === Qt.Key_Left) next--;
    else if (event.key === Qt.Key_Right) next++;
    else if (event.key === Qt.Key_Up) {
      if (index < columns && launcher.folderAnchor) {
        launcher.folderAnchor.forceActiveFocus();
        event.accepted = true;
        return;
      }
      next -= columns;
    } else if (event.key === Qt.Key_Down) next += columns;
    else if (event.key === Qt.Key_Home) next = 0;
    else if (event.key === Qt.Key_End) next = apps.count - 1;
    else { launcher.handleHomeItemKey(event, apps.currentItem); return; }
    apps.currentIndex = Math.max(0, Math.min(apps.count - 1, next));
    apps.positionViewAtIndex(apps.currentIndex, GridView.Contain);
    Qt.callLater(() => {
                   if (apps.currentItem) {
                     apps.currentItem.forceActiveFocus();
                     root.launcher.ensureHomeItemVisible(apps.currentItem);
                   }
                 });
    event.accepted = true;
  }
  function scrollContent(view, event) {
    if (!view.interactive) return false;
    const delta = event.pixelDelta.y || event.angleDelta.y / 120 * rowHeight;
    const next = Math.max(view.originY, Math.min(view.originY + Math.max(0, view.contentHeight - view.height), view.contentY - delta));
    if (Math.abs(next - view.contentY) < 0.5) return false;
    view.contentY = next;
    return true;
  }

  Rectangle {
    width: Style.margin2XL
    height: root.launcher.metrics.gapL + Style.radiusS
    radius: Style.radiusXS
    x: Math.max(Style.radiusL, Math.min(root.width - Style.radiusL - width, root.connectorX - width / 2))
    y: -root.launcher.metrics.gapL
    color: HydraColor.mPrimaryContainer
    Accessible.ignored: true
  }
  NBox {
    anchors.fill: parent
    forceOpaque: true
    color: Luminous.surface
    radius: Style.radiusL
    border.width: 0
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: root.launcher.metrics.padding
    spacing: root.launcher.metrics.gapM

    RowLayout {
      id: headerRow
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: root.launcher.metrics.gapM
      NIconButton {
        visible: root.launcher.activeSubfolderId !== ""
        icon: "arrow-left"
        tooltipText: I18n.tr("launcher-home.back")
        baseSize: Math.round(root.launcher.metrics.sectionHeaderHeight / Style.uiScaleRatio * 0.9)
        colorBg: "transparent"
        colorBorder: "transparent"
        colorFg: HydraColor.mOnSurfaceVariant
        colorBgHover: HydraColor.mPrimaryContainer
        colorFgHover: HydraColor.mOnPrimaryContainer
        onClicked: root.launcher.backToParentFolder()
        Keys.onPressed: event => root.launcher.handleHomeItemKey(event, root)
      }
      Loader {
        Layout.preferredWidth: Math.round(40 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        sourceComponent: root.folder?.mode === "pinned" ? pinnedIcon : folderIcon
        Component { id: pinnedIcon; NColorIcon { icon: "pin" } }
        Component { id: folderIcon; LauncherFolderIcon { folder: root.folder || { mode: "manual", icon: "folder" } } }
      }
      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 0
        NText { Layout.fillWidth: true; text: root.folder?.name || ""; color: HydraColor.mOnSurface; pointSize: Style.fontSizeL; font.weight: Style.fontWeightBold; elide: Text.ElideRight; maximumLineCount: 1 }
        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS
          NIcon {
            icon: root.folder?.mode === "smart" ? "star" : (root.folder?.mode === "pinned" ? "pin" : "user")
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            Accessible.ignored: true
          }
          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: I18n.trp("launcher-home.app-count", root.folder?.entries.length || 0) + " · " + I18n.tr(root.folder?.mode === "smart" ? "launcher-home.folder-type-smart" : (root.folder?.mode === "pinned" ? "launcher-home.folder-type-pinned" : "launcher-home.folder-type-personal"))
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
          }
        }
      }
      LauncherHomeButton {
        id: openAllButton
        launcher: root.launcher
        visible: root.openAllCount > 1 && !root.confirmOpenAll
        text: I18n.tr("launcher-home.open-all")
        implicitHeight: root.launcher.metrics.pillHeight
        padding: Style.marginS
        leftPadding: Style.marginM
        rightPadding: Style.marginM
        surface: HydraColor.mPrimaryContainer
        foreground: HydraColor.mOnPrimaryContainer
        cornerRadius: height / 2
        contentItem: RowLayout {
          spacing: Style.marginXS
          NIcon { icon: "apps"; pointSize: Style.fontSizeS; color: HydraColor.mOnPrimaryContainer }
          NText { text: I18n.tr("launcher-home.open-all"); pointSize: Style.fontSizeS; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnPrimaryContainer }
        }
        onClicked: root.requestOpenAll()
        Keys.onPressed: event => root.launcher.handleHomeItemKey(event, root)
      }
      NIconButton {
        visible: root.manual && root.launcher.activeSubfolderId === ""
        icon: "folder-plus"
        tooltipText: I18n.tr("launcher-home.new-subfolder")
        baseSize: Math.round(root.launcher.metrics.sectionHeaderHeight / Style.uiScaleRatio * 0.9)
        colorBg: "transparent"
        colorBorder: "transparent"
        colorFg: HydraColor.mOnSurfaceVariant
        colorBgHover: HydraColor.mPrimaryContainer
        colorFgHover: HydraColor.mOnPrimaryContainer
        onClicked: root.launcher.editFolder(null, "", root.launcher.activeFolderId)
        Keys.onPressed: event => root.launcher.handleHomeItemKey(event, root)
      }
      NIconButton {
        visible: root.manual
        icon: "edit"
        tooltipText: I18n.tr("launcher-home.edit-folder")
        baseSize: Math.round(root.launcher.metrics.sectionHeaderHeight / Style.uiScaleRatio * 0.9)
        colorBg: "transparent"
        colorBorder: "transparent"
        colorFg: HydraColor.mOnSurfaceVariant
        colorBgHover: HydraColor.mPrimaryContainer
        colorFgHover: HydraColor.mOnPrimaryContainer
        onClicked: root.launcher.editFolder(root.folder)
        Keys.onPressed: event => root.launcher.handleHomeItemKey(event, root)
      }
      NIconButton {
        id: closeButton
        icon: "x"
        tooltipText: I18n.tr("common.close")
        baseSize: Math.round(root.launcher.metrics.sectionHeaderHeight / Style.uiScaleRatio * 0.9)
        colorBg: "transparent"
        colorBorder: "transparent"
        colorFg: HydraColor.mOnSurfaceVariant
        colorBgHover: HydraColor.mPrimaryContainer
        colorFgHover: HydraColor.mOnPrimaryContainer
        onClicked: root.launcher.closeExpandedFolder()
        Keys.onPressed: event => root.launcher.handleHomeItemKey(event, root)
      }
    }

    // Explicit confirmation before launching every app in a collection.
    NBox {
      visible: root.confirmOpenAll
      Layout.fillWidth: true
      Layout.preferredHeight: confirmRow.implicitHeight + Style.margin2M
      color: HydraColor.mErrorContainer
      forceOpaque: true
      radius: Style.radiusM
      border.color: HydraColor.mError
      border.width: Style.borderS
      RowLayout {
        id: confirmRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.marginM
        anchors.rightMargin: Style.marginS
        spacing: Style.marginS
        NIcon { icon: "alert-triangle"; pointSize: Style.fontSizeL; color: HydraColor.mError; Accessible.ignored: true }
        NText { Layout.fillWidth: true; text: root.openAllConfirmText; pointSize: Style.fontSizeS; color: HydraColor.mOnErrorContainer; wrapMode: Text.WordWrap }
        LauncherHomeButton {
          id: confirmCancel
          launcher: root.launcher
          text: I18n.tr("common.cancel")
          implicitHeight: Math.round(root.launcher.metrics.pillHeight * 0.9)
          padding: Style.marginS
          leftPadding: Style.marginM
          rightPadding: Style.marginM
          surface: "transparent"
          cornerRadius: height / 2
          onClicked: root.cancelOpenAll()
          Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
              root.cancelOpenAll();
              event.accepted = true;
            } else
              root.launcher.handleHomeItemKey(event, root);
          }
        }
        LauncherHomeButton {
          id: confirmAccept
          launcher: root.launcher
          text: I18n.tr("common.confirm")
          implicitHeight: Math.round(root.launcher.metrics.pillHeight * 0.9)
          padding: Style.marginS
          leftPadding: Style.marginM
          rightPadding: Style.marginM
          surface: HydraColor.mError
          foreground: HydraColor.mOnError
          cornerRadius: height / 2
          onClicked: root.activateAll()
          Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
              root.cancelOpenAll();
              event.accepted = true;
            } else
              root.launcher.handleHomeItemKey(event, root);
          }
        }
      }
    }

    GridView {
      id: apps
      Layout.fillWidth: true
      Layout.preferredHeight: visible ? root.gridHeight : 0
      visible: !root.launcher.appPanelOpen && count > 0
      cellWidth: width / root.columns
      cellHeight: root.rowHeight
      model: root.entries
      boundsBehavior: Flickable.StopAtBounds
      interactive: false
      keyNavigationEnabled: false
      clip: false
      delegate: LauncherHomeButton {
        id: appButton
        required property var modelData
        required property int index
        readonly property bool isFolder: index < root.subfolders.length
        readonly property var badgeState: !isFolder && modelData.provider?.packageStateForItem ? modelData.provider.packageStateForItem(modelData) : ({})
        readonly property string appKey: isFolder ? modelData.id : (modelData.appId || modelData.usageKey || "")
        readonly property bool dropActive: root.launcher.dropTargetKind === "folderApp" && root.launcher.dropTargetId === appKey
        readonly property bool dropFolderActive: isFolder && root.launcher.dropTargetKind === "folder" && root.launcher.dropTargetId === appKey
        launcher: root.launcher
        width: apps.cellWidth - root.launcher.metrics.gapS
        height: apps.cellHeight - root.launcher.metrics.gapS
        padding: root.launcher.metrics.gapS
        cornerRadius: Style.radiusM
        surface: HydraColor.mSurfaceContainerHighest
        pressFeedback: true
        text: modelData.name
        pinItem: isFolder ? null : modelData
        reorderContext: (!isFolder && root.manual) ? ({ "kind": "folderApp", "folderId": root.launcher.activeFolderId, "childId": root.launcher.activeSubfolderId || "", "appId": appKey }) : null
        draggable: !isFolder
        dragItem: modelData
        dragKind: "folderApp"
        dragFolderId: root.launcher.activeFolderId
        dragChildId: root.launcher.activeSubfolderId || ""
        Component.onCompleted: {
          if (isFolder) {
            const parentFolder = root.launcher.browseModel.folders.find(folder => folder.id === root.launcher.activeFolderId);
            if (parentFolder && parentFolder.mode === "manual")
              root.launcher.registerDropTarget(appButton, { "kind": "folder", "id": modelData.id, "folderId": root.launcher.activeFolderId, "childId": modelData.id, "manual": true, "label": modelData.name || "", "token": "folder:" + modelData.id });
          } else if (root.manual) {
            root.launcher.registerDropTarget(appButton, { "kind": "folderApp", "id": appKey, "folderId": root.launcher.activeFolderId, "childId": root.launcher.activeSubfolderId || "", "appId": appKey, "manual": true, "label": modelData.name || "", "token": "folder-app:" + root.launcher.activeFolderId + ":" + appKey });
          }
        }
        Component.onDestruction: root.launcher.unregisterDropTarget(appButton)
        onClicked: isFolder ? launcher.openSubfolder(modelData.id) : launcher.activateEntry(modelData)
        onContextRequested: isFolder ? launcher.editFolder(modelData) : launcher.showHomeAppActions(modelData)
        Keys.onPressed: event => root.navigate(index, event)
        onActiveFocusChanged: if (activeFocus) root.launcher.ensureHomeItemVisible(appButton)
        Rectangle {
          anchors.fill: parent
          radius: appButton.cornerRadius
          color: "transparent"
          border.width: appButton.dropActive || appButton.dropFolderActive ? Style.borderM : 0
          border.color: appButton.dropFolderActive ? Luminous.echo : Luminous.accent
          visible: appButton.dropActive || appButton.dropFolderActive
          z: 2
          Accessible.ignored: true
        }
        LauncherPinButton {
          visible: !appButton.isFolder && root.launcher.isItemPinnable(appButton.modelData) && (appButton.hovered || appButton.visualFocus || appButton.activeFocus)
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: root.launcher.metrics.gapXS
          launcher: root.launcher
          entry: appButton.modelData
          compactSize: Math.round(24 * Style.uiScaleRatio)
          z: 3
        }
        contentItem: RowLayout {
          spacing: root.launcher.metrics.gapM
          Item {
            Layout.preferredWidth: Math.round(44 * Style.uiScaleRatio)
            Layout.preferredHeight: Layout.preferredWidth
            LauncherAppIcon { anchors.fill: parent; visible: !appButton.isFolder; appIcon: appButton.modelData.icon || "" }
            Loader { anchors.fill: parent; active: appButton.isFolder; sourceComponent: LauncherFolderIcon { folder: appButton.modelData } }
            NIcon { anchors.right: parent.right; anchors.bottom: parent.bottom; visible: !!appButton.badgeState.badgeIcon; icon: appButton.badgeState.badgeIcon || ""; pointSize: Style.fontSizeS; color: Luminous.accent }
          }
          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS
            NText { Layout.fillWidth: true; text: appButton.text; pointSize: Style.fontSizeM; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnSurface; elide: Text.ElideRight; maximumLineCount: 1 }
            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: appButton.isFolder ? I18n.trp("launcher-home.app-count", appButton.modelData.entries.length) : (appButton.modelData.description || I18n.tr("launcher-home.app"))
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              elide: Text.ElideRight
              maximumLineCount: 1
            }
          }
        }
      }
    }

    Item {
      visible: root.entries.length === 0 && !root.launcher.appPanelOpen
      Layout.fillWidth: true
      Layout.preferredHeight: visible ? root.launcher.metrics.emptyStateHeight : 0
      RowLayout {
        anchors.fill: parent
        spacing: Style.marginM
        NText {
          Layout.fillWidth: true
          text: I18n.tr("launcher-home.empty-folder")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }
        LauncherHomeButton {
          id: emptyAddButton
          visible: root.manual
          launcher: root.launcher
          text: I18n.tr("launcher-home.add-apps")
          implicitHeight: root.launcher.metrics.pillHeight
          padding: Style.marginS
          leftPadding: Style.marginM
          rightPadding: Style.marginM
          surface: HydraColor.mPrimaryContainer
          foreground: HydraColor.mOnPrimaryContainer
          cornerRadius: height / 2
          contentItem: RowLayout {
            spacing: Style.marginXS
            NIcon { icon: "folder-plus"; pointSize: Style.fontSizeS; color: HydraColor.mOnPrimaryContainer }
            NText { text: emptyAddButton.text; pointSize: Style.fontSizeS; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnPrimaryContainer }
          }
          onClicked: {
            root.launcher.editFolder(root.folder);
            root.launcher.folderEditorItem.pickingApps = true;
          }
        }
      }
    }

    Flickable {
      id: actionsScroll
      visible: root.launcher.appPanelOpen
      Layout.fillWidth: true
      Layout.fillHeight: true
      contentWidth: width
      contentHeight: actions.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      interactive: !Settings.data.appLauncher.ignoreMouseInput && contentHeight > height
      clip: true
      LauncherAppActionsPanel {
        id: actions
        width: parent.width
        launcher: root.launcher
        item: root.launcher.appPanelItem
        actions: root.launcher.appPanelActions
        propertiesApp: root.launcher.propertiesApp
        showingProperties: root.launcher.appPanelShowingProperties
        activeActionIndex: root.launcher.appPanelActionIndex
        confirmIndex: root.launcher.appPanelConfirmIndex
        connectedToEntry: false
        open: root.launcher.appPanelOpen
      }
      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        blocking: false
        onWheel: event => { blocking = root.scrollContent(actionsScroll, event); event.accepted = blocking; }
      }
    }
  }
}
