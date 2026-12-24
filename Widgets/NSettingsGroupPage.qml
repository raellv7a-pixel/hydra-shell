pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets
import "../Helpers/SettingsNavigation.js" as SettingsNavigation

// Grouped settings page with a fixed header, fixed internal tabs and only the
// active tab's content visible. Each tab keeps its own scroll position.
ColumnLayout {
  id: root

  required property string pageKey
  property var groups: []
  property Component header: null
  property Component footer: null
  property var scrollView: null
  property bool luminous: Luminous.inSettings(root)
  default property alias content: extras.data

  readonly property var availableGroups: groups.filter(group => group.available !== false)
  readonly property var navigationGroups: availableGroups.map(group => ({
    key: group.key,
    title: group.title || I18n.tr(group.labelKey),
    icon: group.icon
  }))

  property string activeGroupKey: {
    const saved = SettingsPanelService.settingsGroupActive[pageKey];
    if (saved && availableGroups.some(group => group.key === saved))
      return saved;
    return availableGroups.length > 0 ? availableGroups[0].key : "";
  }
  property var loadedGroups: ({})
  property var _scrolls: ({})
  property int _groupDirection: 1
  property string _groupEntryKey: ""

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginM

  function selectGroup(key) {
    if (!key || !availableGroups.some(group => group.key === key))
      return;
    if (root.activeGroupKey === key) {
      root.persistActive();
      return;
    }
    const currentIndex = root.availableGroups.findIndex(group => group.key === root.activeGroupKey);
    const nextIndex = root.availableGroups.findIndex(group => group.key === key);
    root._groupDirection = nextIndex >= currentIndex ? 1 : -1;
    root._groupEntryKey = key;
    root.saveScroll(root.activeGroupKey);
    const nextLoaded = Object.assign({}, root.loadedGroups);
    if (root.activeGroupKey)
      nextLoaded[root.activeGroupKey] = true;
    nextLoaded[key] = true;
    root.loadedGroups = nextLoaded;
    root.activeGroupKey = key;
    root.persistActive();
    navigationTimer.groupKey = key;
    navigationTimer.restart();
  }

  function persistActive() {
    if (!root.activeGroupKey)
      return;
    SettingsPanelService.settingsGroupActive = Object.assign({}, SettingsPanelService.settingsGroupActive, {
                                                               [root.pageKey]: root.activeGroupKey
                                                             });
  }

  function revealSettingsGroup(key) {
    root.selectGroup(key);
  }

  function navigateToSettingsGroup(index) {
    const key = SettingsNavigation.groupKeyForIndex(root.groups, index);
    if (key !== "")
      root.selectGroup(key);
  }

  function jump(key) {
    root.selectGroup(key);
  }

  function registerScroll(key, view) {
    const next = Object.assign({}, root._scrolls);
    next[key] = view;
    root._scrolls = next;
    if (key === root.activeGroupKey)
      root.publishScroll();
  }

  function unregisterScroll(key) {
    const next = Object.assign({}, root._scrolls);
    delete next[key];
    root._scrolls = next;
    if (key === root.activeGroupKey)
      root.publishScroll();
  }

  function publishScroll() {
    const view = root._scrolls[root.activeGroupKey] || null;
    if (root.scrollView !== view)
      root.scrollView = view;
  }

  function saveScroll(key) {
    if (!key)
      return;
    const view = root._scrolls[key];
    if (!view || !view.contentItem)
      return;
    const mapKey = root.pageKey + ":" + key;
    if (SettingsPanelService.settingsGroupScroll[mapKey] === view.contentItem.contentY)
      return;
    SettingsPanelService.settingsGroupScroll = Object.assign({}, SettingsPanelService.settingsGroupScroll, {
                                                               [mapKey]: view.contentItem.contentY
                                                             });
  }

  function restoreScroll(key) {
    const view = root._scrolls[key];
    if (!view || !view.contentItem)
      return;
    const saved = SettingsPanelService.settingsGroupScroll[root.pageKey + ":" + key] ?? 0;
    if (saved <= 0)
      return;
    restoreTimer.groupKey = key;
    restoreTimer.restart();
  }

  function applyRestoreScroll(key) {
    const view = root._scrolls[key];
    if (!view || !view.contentItem)
      return;
    const saved = SettingsPanelService.settingsGroupScroll[root.pageKey + ":" + key] ?? 0;
    if (saved <= 0)
      return;
    const flick = view.contentItem;
    flick.contentY = Math.max(0, Math.min(saved, Math.max(0, flick.contentHeight - flick.height)));
  }

  function initializeState() {
    if (root.activeGroupKey) {
      const next = Object.assign({}, root.loadedGroups);
      next[root.activeGroupKey] = true;
      root.loadedGroups = next;
      root.persistActive();
      navigationTimer.groupKey = root.activeGroupKey;
      navigationTimer.restart();
    }
  }

  // Lifecycle children keep derived pages free to use their own root handlers.
  Timer {
    id: initTimer
    interval: 0
    repeat: false
    running: true
    onTriggered: root.initializeState()
  }

  Timer {
    id: navigationTimer
    interval: 0
    repeat: false
    property string groupKey: ""
    onTriggered: {
      root.publishScroll();
      root.restoreScroll(navigationTimer.groupKey);
    }
  }

  Timer {
    id: restoreTimer
    interval: 0
    repeat: false
    property string groupKey: ""
    onTriggered: root.applyRestoreScroll(restoreTimer.groupKey)
  }

  Item {
    id: lifecycle
    visible: false
    width: 0
    height: 0
    Component.onDestruction: root.saveScroll(root.activeGroupKey)
  }

  Loader {
    id: headerLoader
    Layout.fillWidth: true
    active: root.header !== null
    visible: active
    sourceComponent: root.header
  }

  NSettingsGroupNav {
    Layout.fillWidth: true
    visible: root.availableGroups.length > 1
    luminous: root.luminous
    groups: root.navigationGroups
    selectedKey: root.activeGroupKey
    onGroupSelected: key => root.selectGroup(key)
  }

  Item {
    id: contentArea
    Layout.fillWidth: true
    Layout.fillHeight: true

    Repeater {
      id: groupRepeater
      model: root.groups
      delegate: Item {
        id: groupHolder
        required property var modelData
        required property int index
        readonly property bool available: modelData.available !== false
        readonly property bool active: available && modelData.key === root.activeGroupKey
        anchors.fill: parent
        visible: active
        enabled: active

        property real entryOffset: 0
        property real entryOpacity: 1
        opacity: entryOpacity
        transform: Translate {
          x: groupHolder.entryOffset
        }

        ParallelAnimation {
          id: entryAnimation
          NumberAnimation {
            target: groupHolder
            property: "entryOffset"
            from: root._groupDirection * Math.round(12 * Style.uiScaleRatio)
            to: 0
            duration: Luminous.travel
            easing.type: Easing.OutCubic
          }
          NumberAnimation {
            target: groupHolder
            property: "entryOpacity"
            from: 0.7
            to: 1
            duration: Luminous.travel
            easing.type: Easing.OutCubic
          }
        }

        onActiveChanged: {
          if (!active) {
            entryAnimation.stop();
            groupHolder.entryOffset = 0;
            groupHolder.entryOpacity = 1;
            return;
          }
          if (root._groupEntryKey === groupHolder.modelData.key) {
            root._groupEntryKey = "";
            if (root.luminous && Luminous.motion) {
              entryAnimation.restart();
              return;
            }
          }
          entryAnimation.stop();
          groupHolder.entryOffset = 0;
          groupHolder.entryOpacity = 1;
        }

        NScrollView {
          id: groupScroll
          anchors.fill: parent
          horizontalPolicy: ScrollBar.AlwaysOff
          verticalPolicy: ScrollBar.AsNeeded
          leftPadding: 0
          topPadding: 0
          bottomPadding: Style.marginL
          userRightPadding: 0
          reserveScrollbarSpace: true
          showGradientMasks: true
          gradientColor: HydraColor.mSurfaceContainer

          Component.onCompleted: root.registerScroll(groupHolder.modelData.key, groupScroll)
          Component.onDestruction: root.unregisterScroll(groupHolder.modelData.key)

          Connections {
            target: groupScroll.contentItem

            function onMovementEnded() {
              root.saveScroll(groupHolder.modelData.key);
            }
          }

          Loader {
            id: groupLoader
            active: groupHolder.available && (groupHolder.active || root.loadedGroups[groupHolder.modelData.key] === true)
            sourceComponent: groupHolder.modelData.content
            width: groupScroll.availableWidth
            onLoaded: {
              root.restoreScroll(groupHolder.modelData.key);
            }
          }
        }
      }
    }
  }

  Loader {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    active: root.footer !== null
    visible: active
    sourceComponent: root.footer
  }

  // Popup, model and Component declarations in the owning page do not take layout space.
  Item {
    id: extras
    Layout.fillWidth: true
    implicitHeight: 0
  }
}
