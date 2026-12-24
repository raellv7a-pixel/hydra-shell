import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Flickable {
  id: root
  required property var launcher
  readonly property var browse: launcher.browseModel
  readonly property bool wide: width >= 560 * Style.uiScaleRatio
  readonly property int pinnedColumns: Math.max(1, Math.min(6, Math.floor((pinnedBody.width || width) / Math.max(1, root.launcher.metrics.gridCell))))
  readonly property int pinnedLimit: Math.max(6, pinnedColumns * 1)
  property var displayedFolder: null
  readonly property var expandedView: expansion.status === Loader.Ready ? expansion.item : null
  readonly property real pinnedTop: body.y + (pinnedPanel.parent ? pinnedPanel.parent.y : 0) + pinnedPanel.y
  readonly property real foldersTop: body.y + folderCards.y
  readonly property real recentTop: body.y + (recentPanel.parent ? recentPanel.parent.y : 0) + recentPanel.y
  readonly property real expansionTop: body.y + expansion.y
  readonly property real expansionHeight: expansion.height

  function revealExpanded() {
    if (!expandedView) return;
    const next = Math.max(0, Math.min(contentHeight - height, folderCards.y));
    if (Math.abs(next - contentY) > 0.5) {
      if (Luminous.motion) {
        revealScroll.from = contentY;
        revealScroll.to = next;
        revealScroll.restart();
      } else {
        revealScroll.stop();
        contentY = next;
      }
    }
  }
  function focusExpanded() {
    revealExpanded();
    if (expandedView) expandedView.focusFirst();
  }
  function findFolderCard(id) {
    return folderCards.revealFolder(id);
  }
  function focusSubfolderEntry(id) {
    if (expandedView && expandedView.focusSubfolder)
      expandedView.focusSubfolder(id);
  }
  function focusPinnedApp(appId) {
    for (let i = 0; i < pinnedRepeater.count; ++i) {
      const item = pinnedRepeater.itemAt(i);
      if (item && (item.modelData?.appId || item.modelData?.usageKey) === appId) {
        item.forceActiveFocus();
        return true;
      }
    }
    return false;
  }
  function focusFolderEntry(appId) {
    if (expandedView && expandedView.focusApp)
      expandedView.focusApp(appId);
  }
  Connections {
    target: root.launcher
    function onActiveFolderChanged() {
      if (root.launcher.activeFolder) root.displayedFolder = root.launcher.activeFolder;
    }
    function onFolderExpandedChanged() {
      if (root.launcher.folderExpanded) {
        closeDelay.stop();
        Qt.callLater(root.focusExpanded);
      } else if (expansion.active) {
        revealScroll.stop();
        closeDelay.restart();
      }
    }
  }
  Timer { id: closeDelay; interval: Luminous.motion ? Style.animationFast : 0 }
  NumberAnimation { id: revealScroll; target: root; property: "contentY"; duration: Luminous.motion ? Style.animationNormal : 0; easing.type: Easing.OutCubic }
  onDraggingChanged: if (dragging) revealScroll.stop()
  onVisibleChanged: if (!visible) revealScroll.stop()
  onHeightChanged: if (launcher.folderExpanded) Qt.callLater(root.revealExpanded)
  contentWidth: width
  contentHeight: body.implicitHeight + launcher.metrics.gapM
  implicitHeight: contentHeight
  flickableDirection: Flickable.VerticalFlick
  boundsBehavior: Flickable.StopAtBounds
  interactive: !Settings.data.appLauncher.ignoreMouseInput && contentHeight > height
  clip: true

  function focusFirst() {
    if (pinnedRepeater.count > 0 && pinnedRepeater.itemAt(0)) pinnedRepeater.itemAt(0).forceActiveFocus();
    else if (folderCards.count > 0) folderCards.focusIndex(0);
    else if (pinnedAllApps.visible) pinnedAllApps.forceActiveFocus();
    else launcher.focusSearchInput();
  }
  function navigateFolder(index, event) {
    if ((event.modifiers & Qt.AltModifier) && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
      const folders = browse.folders;
      const target = index + (event.key === Qt.Key_Left ? -1 : 1);
      if (folders[index]?.mode === "manual" && folders[target]?.mode === "manual") {
        const before = folders[target < index ? target : target + 1];
        if (browse.moveManualFolder(folders[index].id, before?.id || ""))
          Qt.callLater(() => folderCards.focusIndex(target));
      }
      event.accepted = true;
      return true;
    }
    if (event.key === Qt.Key_Up) launcher.focusSearchInput();
    else if (event.key === Qt.Key_Down) {
      if (launcher.folderExpanded) focusExpanded();
      else pinnedAllApps.forceActiveFocus();
    }
    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
      const target = index + (event.key === Qt.Key_Left ? -1 : 1);
      if (target < 0) {
        if (pinnedRepeater.count > 0 && pinnedRepeater.itemAt(0)) pinnedRepeater.itemAt(0).forceActiveFocus();
        else launcher.focusSearchInput();
      } else if (target >= folderCards.count) pinnedAllApps.forceActiveFocus();
      else folderCards.focusIndex(target);
    } else return false;
    event.accepted = true;
    return true;
  }
  function scrollVertically(event) {
    if (!interactive) return false;
    revealScroll.stop();
    const delta = event.pixelDelta.y || event.angleDelta.y / 120 * Style.baseWidgetSize;
    const next = Math.max(0, Math.min(contentHeight - height, contentY - delta));
    const consumed = Math.abs(next - contentY) > 0.5;
    if (!consumed) return false;
    if (Luminous.motion && Settings.data.general.smoothScrollEnabled) {
      smoothScroll.to = next;
      smoothScroll.restart();
    } else {
      contentY = next;
    }
    return true;
  }
  function ensureVisible(item) {
    if (item.folderIndex !== undefined) folderCards.containIndex(item.folderIndex);
    const position = item.mapToItem(body, 0, 0);
    if (position.y < 0) return;
    if (position.y < contentY) contentY = position.y;
    else if (position.y + item.height > contentY + height) contentY = position.y + item.height - height;
  }
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    enabled: root.interactive
    blocking: false
    onWheel: event => {
      blocking = root.scrollVertically(event);
      event.accepted = blocking;
    }
  }
  NumberAnimation { id: smoothScroll; target: root; property: "contentY"; duration: Luminous.motion ? Style.animationFast : 0; easing.type: Easing.OutCubic }

  ColumnLayout {
    id: body
    width: root.width
    spacing: root.launcher.metrics.gapM

    // ------------------------------------------------------------
    // Pinned first, with the All apps entry point in its header.
    Item {
      Layout.fillWidth: true
      Layout.preferredHeight: pinnedPanel.implicitHeight
      NDropShadow {
        anchors.fill: pinnedPanel
        source: pinnedPanel
        autoPaddingEnabled: true
        shadowColor: HydraColor.mShadow
        shadowOpacity: Style.shadowOpacity * Style.opacityLight
        shadowHorizontalOffset: 0
        shadowVerticalOffset: Style.marginXXS
      }
      NBox {
        id: pinnedPanel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        implicitHeight: pinnedBody.implicitHeight + root.launcher.metrics.padding * 2
        forceOpaque: true
        color: Luminous.surface
        border.width: 0
        radius: Style.radiusL
      }
      ColumnLayout {
        id: pinnedBody
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.launcher.metrics.padding
        spacing: root.browse.pinned.length ? root.launcher.metrics.gapM : root.launcher.metrics.gapXS
        RowLayout {
          Layout.fillWidth: true
          Layout.minimumHeight: root.launcher.metrics.sectionHeaderHeight
          spacing: root.launcher.metrics.gapS
          NIcon { icon: "pin"; pointSize: Style.fontSizeL; color: Luminous.accent }
          NText { text: I18n.tr("launcher-home.pinned"); pointSize: Style.fontSizeL; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnSurface }
          Item { Layout.fillWidth: true }
          NIconButton {
            visible: root.browse.pinned.length > 6
            icon: "arrow-right"
            tooltipText: I18n.tr("launcher-home.view-pinned")
            baseSize: Math.round(root.launcher.metrics.sectionHeaderHeight / Style.uiScaleRatio * 0.85)
            colorBg: "transparent"
            colorBorder: "transparent"
            colorFg: HydraColor.mOnSurfaceVariant
            colorFgHover: HydraColor.mOnPrimaryContainer
            colorBgHover: HydraColor.mPrimaryContainer
            onClicked: launcher.openPinned(pinnedAllApps)
          }
          LauncherHomeButton {
            id: pinnedAllApps
            launcher: root.launcher
            text: I18n.tr("launcher-home.all-apps")
            implicitHeight: root.launcher.metrics.pillHeight
            padding: Style.marginS
            leftPadding: Style.marginM
            rightPadding: Style.marginM
            surface: HydraColor.mPrimaryContainer
            foreground: HydraColor.mOnPrimaryContainer
            cornerRadius: height / 2
            contentItem: RowLayout {
              spacing: Style.marginXS
              NIcon { icon: "apps"; pointSize: Style.fontSizeM; color: HydraColor.mOnPrimaryContainer }
              NText { text: pinnedAllApps.text; pointSize: Style.fontSizeS; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnPrimaryContainer }
            }
            onClicked: launcher.openAllApps("all")
          }
        }
        GridLayout {
          visible: root.browse.pinned.length > 0
          Layout.fillWidth: true
          columns: root.pinnedColumns
          rowSpacing: root.launcher.metrics.gapS
          columnSpacing: root.launcher.metrics.gapXS
          Repeater {
            id: pinnedRepeater
            model: root.browse.pinned.slice(0, root.pinnedLimit)
            LauncherHomeButton {
              id: pinnedApp
              required property var modelData
              readonly property string appKey: modelData.appId || modelData.usageKey || ""
              readonly property bool dropActive: root.launcher.dropTargetKind === "pinned" && root.launcher.dropTargetId === appKey
              launcher: root.launcher
              text: modelData.name
              Layout.fillWidth: true
              Layout.preferredHeight: root.launcher.metrics.pinnedHeight
              padding: root.launcher.metrics.gapXS
              surface: "transparent"
              pressFeedback: true
              draggable: true
              dragItem: modelData
              dragKind: "pinned"
              pinItem: modelData
              reorderContext: ({ "kind": "pinned", "appId": appKey })
              Component.onCompleted: root.launcher.registerDropTarget(pinnedApp, {
                "kind": "pinned",
                "appId": appKey,
                "label": modelData.name || "",
                "token": "pinned:" + appKey
              })
              Component.onDestruction: root.launcher.unregisterDropTarget(pinnedApp)
              onClicked: launcher.activateEntry(modelData)
              onContextRequested: launcher.showHomeAppActions(modelData)
              Rectangle {
                anchors.fill: parent
                radius: Style.radiusM
                color: "transparent"
                border.width: pinnedApp.dropActive ? Style.borderM : 0
                border.color: Luminous.accent
                visible: pinnedApp.dropActive
                Accessible.ignored: true
              }
              LauncherPinButton {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: root.launcher.metrics.gapXS
                launcher: root.launcher
                entry: pinnedApp.modelData
                z: 2
                visible: root.launcher.isItemPinnable(pinnedApp.modelData) && (pinnedApp.hovered || pinnedApp.visualFocus || pinnedApp.activeFocus)
                compactSize: Math.round(24 * Style.uiScaleRatio)
              }
              contentItem: ColumnLayout {
                spacing: root.launcher.metrics.gapXS
                LauncherAppIcon { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: root.launcher.metrics.pinnedIconSize; Layout.preferredHeight: Layout.preferredWidth; appIcon: pinnedApp.modelData.icon }
                NText { Layout.fillWidth: true; text: pinnedApp.text; pointSize: Style.fontSizeS; color: HydraColor.mOnSurface; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; maximumLineCount: 1 }
              }
            }
          }
        }
        NText { visible: root.browse.pinned.length === 0; Layout.fillWidth: true; text: I18n.tr("launcher-home.no-pinned"); color: HydraColor.mOnSurfaceVariant; wrapMode: Text.Wrap; pointSize: Style.fontSizeS }
      }
    }

    // ------------------------------------------------------------
    // Folders and inline expanded collection share the same single scroll.
    RowLayout {
      Layout.fillWidth: true
      Layout.minimumHeight: root.launcher.metrics.sectionHeaderHeight
      spacing: root.launcher.metrics.gapS
      NIcon { icon: "folder"; pointSize: Style.fontSizeL; color: Luminous.accent }
      NText { text: I18n.tr("launcher-home.folders-title"); pointSize: Style.fontSizeL; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnSurface }
      Item { Layout.fillWidth: true }
      Repeater {
        model: folderCards.overflowing ? [-1, 1] : []
        NIconButton {
          required property int modelData
          icon: modelData < 0 ? "chevron-left" : "chevron-right"
          tooltipText: I18n.tr(modelData < 0 ? "common.previous" : "common.next")
          baseSize: root.launcher.metrics.pillHeight / Style.uiScaleRatio
          enabled: modelData < 0 ? !folderCards.atXBeginning : !folderCards.atXEnd
          onClicked: folderCards.page(modelData)
        }
      }
      LauncherHomeButton {
        launcher: root.launcher
        text: I18n.tr("launcher-home.new-folder")
        implicitHeight: root.launcher.metrics.pillHeight
        padding: Style.marginS
        leftPadding: Style.marginM
        rightPadding: Style.marginM
        surface: "transparent"
        cornerRadius: height / 2
        contentItem: RowLayout {
          spacing: Style.marginXS
          NIcon { icon: "folder-plus"; pointSize: Style.fontSizeS; color: HydraColor.mOnSurfaceVariant }
          NText { text: I18n.tr("launcher-home.new-folder"); pointSize: Style.fontSizeS; color: HydraColor.mOnSurface }
        }
        onClicked: launcher.editFolder(null)
      }
    }
    LauncherFolderCarousel {
      id: folderCards
      launcher: root.launcher
      homeView: root
      visible: count > 0
      Layout.fillWidth: true
      Layout.preferredHeight: implicitHeight
    }
    Loader {
      id: expansion
      Layout.fillWidth: true
      Layout.preferredHeight: active ? Math.max(0, item?.implicitHeight || 0) : 0
      visible: active
      active: root.launcher.folderExpanded || closeDelay.running
      opacity: root.launcher.folderExpanded ? 1 : 0
      Behavior on opacity {
        enabled: Luminous.motion
        OpacityAnimator { duration: Luminous.fast; easing.type: Easing.OutCubic }
      }
      sourceComponent: LauncherCollectionFlyout {
        launcher: root.launcher
        folder: root.displayedFolder
        connectorX: {
          const anchor = root.launcher.folderAnchor;
          if (!anchor) return width / 2;
          if (anchor.folderIndex !== undefined)
            return folderCards.x + anchor.x - folderCards.contentX + anchor.width / 2;
          return anchor.mapToItem(root, anchor.width / 2, 0).x;
        }
      }
    }

    // ------------------------------------------------------------
    // Recents stay compact below folders.
    Item {
      Layout.fillWidth: true
      Layout.preferredHeight: recentPanel.implicitHeight
      NDropShadow {
        anchors.fill: recentPanel
        source: recentPanel
        autoPaddingEnabled: true
        shadowColor: HydraColor.mShadow
        shadowOpacity: Style.shadowOpacity * Style.opacityLight
        shadowHorizontalOffset: 0
        shadowVerticalOffset: Style.marginXXS
      }
      NBox {
        id: recentPanel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        implicitHeight: recentBody.implicitHeight + root.launcher.metrics.padding * 2
        forceOpaque: true
        color: Luminous.surface
        border.width: 0
        radius: Style.radiusL
      }
      ColumnLayout {
        id: recentBody
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.launcher.metrics.padding
        spacing: root.launcher.metrics.gapS
        RowLayout {
          Layout.fillWidth: true
          Layout.minimumHeight: root.launcher.metrics.sectionHeaderHeight
          spacing: root.launcher.metrics.gapS
          NIcon { icon: "clock"; pointSize: Style.fontSizeL; color: Luminous.accent }
          NText { text: I18n.tr("launcher-home.recent"); pointSize: Style.fontSizeL; font.weight: Style.fontWeightSemiBold; color: HydraColor.mOnSurface }
          Item { Layout.fillWidth: true }
          LauncherHomeButton {
            launcher: root.launcher
            visible: root.browse.recentItems.length > 0 || root.browse.recentApps.length > 0
            text: I18n.tr("launcher-home.clear")
            implicitHeight: root.launcher.metrics.pillHeight
            padding: Style.marginS
            leftPadding: Style.marginM
            rightPadding: Style.marginM
            surface: "transparent"
            cornerRadius: height / 2
            onClicked: root.browse.clearRecents()
          }
        }
        Repeater {
          model: (root.browse.recentItems.length ? root.browse.recentItems : root.browse.recentApps).slice(0, 3)
          LauncherHomeButton {
            id: recentItem
            readonly property string documentGroup: ["image", "video", "audio"].includes((modelData.mime || "").split("/")[0]) ? modelData.mime.split("/")[0] : "documents"
            required property var modelData
            launcher: root.launcher
            text: modelData.name
            Accessible.description: modelData.mime || modelData.description || ""
            Layout.fillWidth: true
            Layout.preferredHeight: root.launcher.metrics.recentHeight
            surface: "transparent"
            padding: root.launcher.metrics.gapXS
            cornerRadius: Style.radiusS
            pinItem: recentItem.modelData.appId ? recentItem.modelData : null
            draggable: !!recentItem.modelData.appId
            dragItem: recentItem.modelData
            dragKind: "recent"
            onClicked: {
              if (modelData.uri) {
                if (Qt.openUrlExternally(modelData.uri)) launcher.close();
              } else launcher.activateEntry(modelData);
            }
            onContextRequested: if (modelData.appId) launcher.showHomeAppActions(modelData)
            contentItem: RowLayout {
              spacing: root.launcher.metrics.gapS
              NIcon { visible: !!recentItem.modelData.uri; Layout.preferredWidth: Math.round(20 * Style.uiScaleRatio); Layout.preferredHeight: Layout.preferredWidth; icon: recentItem.modelData.icon; color: Luminous.accent }
              LauncherAppIcon { visible: !recentItem.modelData.uri; Layout.preferredWidth: Math.round(20 * Style.uiScaleRatio); Layout.preferredHeight: Layout.preferredWidth; appIcon: recentItem.modelData.icon }
              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0
                NText { Layout.fillWidth: true; text: recentItem.text; pointSize: Style.fontSizeS; elide: Text.ElideMiddle }
                NText { Layout.fillWidth: true; visible: !recentItem.modelData.uri; text: recentItem.modelData.description || I18n.tr("launcher-home.app"); color: HydraColor.mOnSurfaceVariant; pointSize: Style.fontSizeXS; elide: Text.ElideRight }
              }
              NText { visible: !!recentItem.modelData.modifiedAt || !!recentItem.modelData.lastOpenedAt; text: Time.formatRelativeTime(new Date(recentItem.modelData.modifiedAt || recentItem.modelData.lastOpenedAt)); color: HydraColor.mOnSurfaceVariant; pointSize: Style.fontSizeXS }
              LauncherPinButton {
                launcher: root.launcher
                entry: recentItem.modelData
                visible: root.launcher.isItemPinnable(recentItem.modelData) && (recentItem.hovered || recentItem.visualFocus || recentItem.activeFocus)
                compactSize: Math.round(24 * Style.uiScaleRatio)
              }
            }
          }
        }
        NText { visible: !root.browse.recentItems.length && !root.browse.recentApps.length; text: I18n.tr("launcher-home.no-recent"); Layout.fillWidth: true; color: HydraColor.mOnSurfaceVariant; pointSize: Style.fontSizeS; wrapMode: Text.Wrap }
      }
    }
  }
}
