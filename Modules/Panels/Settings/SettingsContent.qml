import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Modules.Panels.Settings.Tabs
import qs.Modules.Panels.Settings.Tabs.About
import qs.Modules.Panels.Settings.Tabs.Audio
import qs.Modules.Panels.Settings.Tabs.Bar
import qs.Modules.Panels.Settings.Tabs.ColorScheme
import qs.Modules.Panels.Settings.Tabs.Connections
import qs.Modules.Panels.Settings.Tabs.ControlCenter
import qs.Modules.Panels.Settings.Tabs.Display
import qs.Modules.Panels.Settings.Tabs.Dock
import qs.Modules.Panels.Settings.Tabs.Hooks
import qs.Modules.Panels.Settings.Tabs.Idle
import qs.Modules.Panels.Settings.Tabs.Launcher
import qs.Modules.Panels.Settings.Tabs.LockScreen
import qs.Modules.Panels.Settings.Tabs.Notifications
import qs.Modules.Panels.Settings.Tabs.Osd
import qs.Modules.Panels.Settings.Tabs.Plugins
import qs.Modules.Panels.Settings.Tabs.Region
import qs.Modules.Panels.Settings.Tabs.Security
import qs.Modules.Panels.Settings.Tabs.SessionMenu
import qs.Modules.Panels.Settings.Tabs.SystemMonitor
import qs.Modules.Panels.Settings.Tabs.Umbriel
import qs.Modules.Panels.Settings.Tabs.UserInterface
import qs.Modules.Panels.Settings.Tabs.Wallpaper
import qs.Services.Compositor
import qs.Services.Power
import qs.Services.System
import qs.Services.UI
import qs.Widgets
import "../../../Helpers/SettingsNavigation.js" as SettingsNavigation

Item {
  id: root

  Component.onDestruction: SystemStatService.unregisterComponent("settings")

  // Screen reference for child components
  property var screen

  // Input: which tab to show initially
  property int requestedTab: 0
  property int requestedSubTab: -1

  // Exposed state for parent to access
  property int currentTabIndex: 0
  property var tabsModel: []
  property var activeScrollView: null
  property var activeTabContent: null
  property int _activePageIndex: -1
  property bool sidebarExpanded: true
  // Sidebar categories expand and collapse independently.
  property var expandedSections: ({})
  readonly property string currentSection: tabsModel[currentTabIndex]?.section ?? ""
  readonly property string currentCategoryLabel: root.currentSection !== "" ? I18n.tr(root.currentSection) : ""
  readonly property var sectionIcons: ({
    "common.appearance": "palette",
    "settings.sidebar.workspace": "layout-dashboard",
    "settings.sidebar.shell-interface": "settings-2",
    "panels.umbriel.title": "app-window",
    "settings.sidebar.session-security": "shield-lock",
    "common.devices": "device-desktop",
    "panels.system.title": "settings",
    "settings.sidebar.integrations": "plugin"
  })
  // Legacy IPC settings openTab umbriel/0..5 keeps the old tab order.
  readonly property var legacyUmbrielTabs: [
    SettingsPanel.Tab.Umbriel,
    SettingsPanel.Tab.UmbrielOverview,
    SettingsPanel.Tab.UmbrielSwitcher,
    SettingsPanel.Tab.UmbrielInteraction,
    SettingsPanel.Tab.UmbrielHotCorners,
    SettingsPanel.Tab.UmbrielSharing
  ]

  function setSectionExpanded(section, open) {
    if (!section)
      return;
    const next = Object.assign({}, root.expandedSections);
    if (open)
      next[section] = true;
    else
      delete next[section];
    root.expandedSections = next;
  }

  function revealPage() {
    if (root.currentTabIndex < 0)
      return;
    // currentSection may still reflect the previous page during indexChanged.
    const section = tabsModel[currentTabIndex]?.section;
    if (section && !root.expandedSections[section]) {
      const next = Object.assign({}, root.expandedSections);
      next[section] = true;
      root.expandedSections = next;
    }
    sidebarRevealTimer.targetIndex = root.currentTabIndex;
    sidebarRevealTimer.restart();
  }

  function resultPath(entry) {
    return SettingsNavigation.searchResultPath(entry, root.tabsModel, key => I18n.tr(key));
  }

  // Track if sidebar was collapsed before searching started
  property bool wasCollapsedBeforeSearch: false

  // Search state
  property string searchText: ""
  property var searchResults: []
  property int searchSelectedIndex: 0
  property string highlightLabelKey: ""
  property bool navigatingFromSearch: false
  property bool awaitingGroupedHighlight: false

  // Mouse hover suppression during keyboard navigation
  property bool ignoreMouseHover: false
  property real _lastMouseX: 0
  property real _lastMouseY: 0
  property bool _mouseInitialized: false

  onSearchResultsChanged: {
    searchSelectedIndex = 0;
    ignoreMouseHover = true;
    _mouseInitialized = false;
  }

  // Signal when close button is clicked
  signal closeRequested

  // Search function
  onSearchTextChanged: {
    if (searchText.trim() === "") {
      searchResults = [];
      if (wasCollapsedBeforeSearch) {
        root.sidebarExpanded = false;
        wasCollapsedBeforeSearch = false;
      }
      return;
    }

    // Auto-expand sidebar when searching
    if (!root.sidebarExpanded) {
      if (root.activeFocus) {
        // If we are typing and the sidebar is collapsed and focused, we assume the user is typing to search
        wasCollapsedBeforeSearch = true;
      }
      root.sidebarExpanded = true;
    }

    if (SettingsSearchService.searchIndex.length === 0) {
      searchResults = SettingsNavigation.prependExactMatches(root.searchText, root.tabsModel, [], [], key => I18n.tr(key));
      return;
    }

    // Build searchable items with resolved translations, filtering out invisible entries
    let items = [];
    for (let j = 0; j < SettingsSearchService.searchIndex.length; j++) {
      const entry = SettingsSearchService.searchIndex[j];
      if (!SettingsSearchService.isEntryVisible(entry))
        continue;
      items.push({
                   "labelKey": entry.labelKey,
                   "descriptionKey": entry.descriptionKey,
                   "widget": entry.widget,
                   "tab": entry.tab,
                   "tabLabel": entry.tabLabel,
                   "subTab": entry.subTab,
                   "subTabLabel": entry.subTabLabel || null,
                   "group": entry.group || "",
                   "label": I18n.tr(entry.labelKey),
                   "description": entry.descriptionKey ? I18n.tr(entry.descriptionKey) : "",
                   "subTabName": entry.subTabLabel ? I18n.tr(entry.subTabLabel) : "",
                   "pageName": I18n.tr(entry.tabLabel)
                 });
    }

    const results = FuzzySort.go(searchText.trim(), items, {
                                   "keys": ["label", "subTabName", "pageName", "description"],
                                   "limit": 20,
                                   "scoreFn": function (r) {
                                     // r[0]=label, r[1]=subTabName, r[2]=pageName, r[3]=description
                                     const labelScore = r[0].score;
                                     const subTabScore = r[1].score * 1.5;
                                     const pageScore = r[2].score * 1.25;
                                     const descScore = r[3].score;
                                     return Math.max(labelScore, subTabScore, pageScore, descScore);
                                   }
                                 });

    let extracted = [];
    for (let i = 0; i < results.length; i++) {
      extracted.push(results[i].obj);
    }
    searchResults = SettingsNavigation.prependExactMatches(root.searchText, root.tabsModel, items, extracted, key => I18n.tr(key));
  }

  // Navigate to a search result
  property int _pendingTabId: -1
  property int _pendingSubTab: -1
  property string _pendingGroup: ""
  property bool _searchSelectingGroup: false

  function clearPendingNavigation() {
    root._pendingTabId = -1;
    root._pendingSubTab = -1;
    root._pendingGroup = "";
  }

  function applyPendingNavigation(item) {
    if (!item || root._pendingTabId === -1)
      return;
    root._pendingTabId = -1;
    const wasSelectingGroup = root._searchSelectingGroup;
    root._searchSelectingGroup = true;
    try {
      if (root._pendingGroup !== "") {
        const groupKey = root._pendingGroup;
        root._pendingGroup = "";
        if (item.revealSettingsGroup)
          item.revealSettingsGroup(groupKey);
      }
      if (root._pendingSubTab >= 0) {
        const subTabIndex = root._pendingSubTab;
        root._pendingSubTab = -1;
        root.setSubTabIndex(subTabIndex);
      }
    } finally {
      root._searchSelectingGroup = wasSelectingGroup;
    }
    if (root.highlightLabelKey !== "") {
      highlightScrollTimer.targetKey = root.highlightLabelKey;
      highlightScrollTimer.restart();
    }
  }

  function navigateToResult(entry) {
    if (!entry)
      return;
    // Match the page identity, not its display index (Umbriel can be filtered out).
    const tabIndex = SettingsNavigation.findTabIndexByLabel(root.tabsModel, entry.tabLabel);
    if (tabIndex < 0)
      return;

    root.clearSearch();
    if (entry.pageMatch) {
      root.clearPendingNavigation();
      root.clearHighlightImmediately();
      const alreadyOnTab = (currentTabIndex === tabIndex);
      if (!alreadyOnTab) {
        navigatingFromSearch = true;
        currentTabIndex = tabIndex;
        navigatingFromSearch = false;
      }
      revealPage();
      return;
    }
    highlightLabelKey = entry.labelKey;
    _pendingTabId = root.tabsModel[tabIndex].id;
    _pendingSubTab = (entry.subTab !== null && entry.subTab !== undefined) ? entry.subTab : -1;
    _pendingGroup = entry.group || "";
    awaitingGroupedHighlight = !!_pendingGroup;

    const alreadyOnTab = (currentTabIndex === tabIndex);
    if (!alreadyOnTab) {
      navigatingFromSearch = true;
      currentTabIndex = tabIndex;
      navigatingFromSearch = false;
    } else {
      revealPage();
    }
    if (alreadyOnTab && activeTabContent && root._activePageIndex === currentTabIndex)
      applyPendingNavigation(activeTabContent);
  }

  // Navigate to a tab and optionally a subtab (simpler than navigateToResult, no highlighting)
  function resolveNavigationTarget(tabId, subTabIndex) {
    return SettingsNavigation.resolveUmbrielRoute(tabId, subTabIndex,
                                                  SettingsPanel.Tab.Umbriel,
                                                  root.legacyUmbrielTabs);
  }

  function navigateToTab(tabId, subTabIndex) {
    const resolved = root.resolveNavigationTarget(tabId, subTabIndex);
    const targetTab = resolved.tab;
    const targetSubTab = resolved.subTab;
    const tabIndex = SettingsNavigation.findTabIndexById(root.tabsModel, targetTab);
    if (tabIndex < 0)
      return;

    root.clearSearch();
    const hasSubTab = targetSubTab >= 0;
    _pendingTabId = root.tabsModel[tabIndex].id;
    _pendingSubTab = hasSubTab ? targetSubTab : -1;
    _pendingGroup = "";

    const alreadyOnTab = (currentTabIndex === tabIndex);
    if (!alreadyOnTab) {
      currentTabIndex = tabIndex;
    } else {
      revealPage();
      if (activeTabContent && root._activePageIndex === currentTabIndex)
        applyPendingNavigation(activeTabContent);
    }
  }

  function searchSelectNext() {
    if (searchResults.length === 0)
      return;
    ignoreMouseHover = true;
    _mouseInitialized = false;
    searchSelectedIndex = Math.min(searchSelectedIndex + 1, searchResults.length - 1);
    searchResultsList.positionViewAtIndex(searchSelectedIndex, ListView.Contain);
  }

  function searchSelectPrevious() {
    if (searchResults.length === 0)
      return;
    ignoreMouseHover = true;
    _mouseInitialized = false;
    searchSelectedIndex = Math.max(searchSelectedIndex - 1, 0);
    searchResultsList.positionViewAtIndex(searchSelectedIndex, ListView.Contain);
  }

  function searchActivate() {
    if (searchSelectedIndex >= 0 && searchSelectedIndex < searchResults.length)
      navigateToResult(searchResults[searchSelectedIndex]);
  }

  function setSubTabIndex(subTabIndex) {
    if (activeTabContent && activeTabContent.navigateToSettingsGroup) {
      activeTabContent.navigateToSettingsGroup(subTabIndex);
      return true;
    }
    return false;
  }

  function attachPage(item, legacyScroll, pageIndex) {
    if (!item)
      return;
    if (item.hasOwnProperty("screen"))
      item.screen = root.screen;
    if (pageIndex !== undefined && pageIndex !== root.currentTabIndex)
      return;
    root.activeTabContent = item;
    root._activePageIndex = pageIndex !== undefined ? pageIndex : root.currentTabIndex;
    if (legacyScroll)
      root.activeScrollView = legacyScroll;
    else if (item.hasOwnProperty("scrollView"))
      root.activeScrollView = item.scrollView;
    const pageId = root.tabsModel[root._activePageIndex]?.id ?? -1;
    if (root._pendingTabId !== -1 && !SettingsNavigation.pendingTargetMatches(root._pendingTabId, pageId))
      return;
    root.applyPendingNavigation(item);
  }

  function detachPage(pageIndex) {
    if (root._activePageIndex !== pageIndex)
      return;
    root.activeTabContent = null;
    root.activeScrollView = null;
    root._activePageIndex = -1;
  }

  function clearSearch() {
    if (root.searchText === "" && searchInput.text === "")
      return;
    root.searchText = "";
    if (searchInput.text !== "")
      searchInput.text = "";
  }

  onCurrentTabIndexChanged: {
    if (root.currentTabIndex < 0) {
      clearHighlightImmediately();
      return;
    }
    revealPage();
    if (!navigatingFromSearch) {
      clearHighlightImmediately();
      clearSearch();
    }
  }

  function clearHighlightImmediately() {
    highlightClearTimer.stop();
    highlightScrollTimer.stop();
    highlightScrollTimer.targetKey = "";
    highlightScrollTimer.attempts = 0;
    highlightOverlayTimer.stop();
    highlightOverlayTimer.targetKey = "";
    awaitingGroupedHighlight = false;
    highlightAnimation.stop();
    highlightLabelKey = "";
    highlightOverlay.opacity = 0;
  }

  function isEffectivelyVisible(item) {
    var current = item;
    while (current) {
      if (current.visible === false)
        return false;
      if (current.opacity !== undefined && current.opacity <= 0)
        return false;
      current = current.parent;
    }
    return true;
  }

  // Find and highlight a widget by its label key.
  function findAndHighlightWidget(item, labelKey) {
    if (!item)
      return null;

    // Skip hidden branches to avoid highlighting controls that are not on screen.
    if (!isEffectivelyVisible(item))
      return null;

    // Section titles can retain a search destination when a label becomes a heading.
    const matchingLabel = item.hasOwnProperty("label") && item.label === I18n.tr(labelKey);
    const matchingSection = item.toString().startsWith("NSettingsSection") && item.title === I18n.tr(labelKey);
    if ((matchingLabel || matchingSection) && item.width > 0 && item.height > 0) {
      return item;
    }

    // Recursively search children
    if (item.children) {
      for (let i = 0; i < item.children.length; i++) {
        const found = findAndHighlightWidget(item.children[i], labelKey);
        if (found)
          return found;
      }
    }
    return null;
  }

  Timer {
    id: sidebarRevealTimer
    interval: 0
    repeat: false
    property int targetIndex: -1
    onTriggered: {
      if (root.currentTabIndex !== targetIndex || targetIndex < 0)
        return;
      if (targetIndex === 0)
        sidebarList.positionViewAtBeginning();
      else
        sidebarList.positionViewAtIndex(targetIndex, ListView.Contain);
    }
  }

  Timer {
    id: initializeFocusTimer
    interval: 0
    repeat: false
    property bool focusSearch: true
    onTriggered: {
      if (initializeFocusTimer.focusSearch) {
        if (searchInput.inputItem)
          searchInput.inputItem.forceActiveFocus();
      } else {
        root.forceActiveFocus();
      }
    }
  }

  Timer {
    id: searchFocusTimer
    interval: 0
    repeat: false
    property bool moveCursorToEnd: false
    onTriggered: {
      if (!searchInput.inputItem)
        return;
      searchInput.inputItem.forceActiveFocus();
      if (searchFocusTimer.moveCursorToEnd)
        searchInput.inputItem.cursorPosition = 1;
    }
  }

  function requestSearchFocus(moveCursorEnd) {
    searchFocusTimer.moveCursorToEnd = !!moveCursorEnd;
    searchFocusTimer.restart();
  }

  Timer {
    id: highlightClearTimer
    interval: 3000
    onTriggered: root.highlightLabelKey = ""
  }

  Timer {
    id: highlightScrollTimer
    interval: root.awaitingGroupedHighlight ? Style.animationNormal + Style.animationFast + 40 : 333
    property string targetKey: ""
    property int attempts: 0
    onTriggered: {
      const widget = targetKey ? root.findAndHighlightWidget(root.activeTabContent, targetKey) : null;
      if (!widget || !root.activeScrollView) {
        if (targetKey && ++attempts < 12) {
          restart();
        } else {
          root.clearHighlightImmediately();
        }
        return;
      }

      const key = targetKey;
      const flickable = root.activeScrollView.contentItem;
      const mapped = widget.mapToItem(flickable.contentItem, 0, 0);
      const targetY = mapped.y - flickable.height / 3;
      flickable.contentY = Math.max(0, Math.min(targetY, flickable.contentHeight - flickable.height));
      targetKey = "";
      attempts = 0;

      // Wait until group layout and the programmatic scroll have settled.
      highlightOverlayTimer.targetKey = key;
      highlightOverlayTimer.restart();
    }
  }

  Timer {
    id: highlightOverlayTimer
    interval: 0
    repeat: false
    property string targetKey: ""
    onTriggered: {
      if (root.highlightLabelKey !== targetKey)
        return;
      const widget = targetKey ? root.findAndHighlightWidget(root.activeTabContent, targetKey) : null;
      if (!widget)
        return;
      const overlayPos = widget.mapToItem(tabContentArea, 0, 0);
      highlightOverlay.x = overlayPos.x - Style.marginM;
      highlightOverlay.y = overlayPos.y - Style.marginM;
      highlightOverlay.width = widget.width + Style.margin2M;
      highlightOverlay.height = widget.height + Style.margin2M;
      highlightAnimation.restart();
      root.awaitingGroupedHighlight = false;
      highlightClearTimer.restart();
    }
  }

  // Clear highlight when the user scrolls so the outline doesn't stay in place
  Connections {
    target: root.activeScrollView ? root.activeScrollView.contentItem : null
    enabled: root.highlightLabelKey !== "" && !root.awaitingGroupedHighlight && !highlightScrollTimer.running
    function onContentYChanged() {
      root.clearHighlightImmediately();
    }
  }

  Connections {
    target: root.activeTabContent
    ignoreUnknownSignals: true
    function onScrollViewChanged() {
      if (root.activeTabContent && root.activeTabContent.scrollView)
        root.activeScrollView = root.activeTabContent.scrollView;
    }
    function onActiveGroupKeyChanged() {
      if (!root._searchSelectingGroup)
        root.clearHighlightImmediately();
    }
  }

  // Save sidebar state when it changes
  onSidebarExpandedChanged: {
    ShellState.setSettingsSidebarExpanded(sidebarExpanded);
    revealPage();
    if (!sidebarExpanded) {
      root.searchText = "";
      searchInput.text = "";
      root.forceActiveFocus();
    }
  }

  Component.onCompleted: {
    SystemStatService.registerComponent("settings");
    // Restore sidebar state
    sidebarExpanded = ShellState.getSettingsSidebarExpanded();
  }

  // Tab components
  Component {
    id: generalTab
    GeneralTab {
      onWallpaperRequested: root.navigateToTab(SettingsPanel.Tab.Wallpaper, 0)
      onColorsRequested: root.navigateToTab(SettingsPanel.Tab.ColorScheme, 0)
      onUmbrielKeybindsRequested: root.navigateToTab(SettingsPanel.Tab.Umbriel, 0)
    }
  }
  Component {
    id: launcherTab
    LauncherTab {}
  }
  Component {
    id: barTab
    BarTab {}
  }
  Component {
    id: audioTab
    AudioTab {}
  }
  Component {
    id: displayTab
    DisplayTab {}
  }
  Component {
    id: osdTab
    OsdTab {}
  }
  Component {
    id: connectionsTab
    ConnectionsTab {}
  }
  Component {
    id: regionTab
    RegionTab {}
  }
  Component {
    id: colorSchemeTab
    ColorSchemeTab {}
  }
  Component {
    id: wallpaperTab
    WallpaperTab {}
  }
  Component {
    id: aboutTab
    AboutTab {}
  }
  Component {
    id: hooksTab
    HooksTab {}
  }
  Component {
    id: idleTab
    IdleTab {}
  }
  Component {
    id: dockTab
    DockTab {}
  }
  Component {
    id: notificationsTab
    NotificationsTab {}
  }
  Component {
    id: controlCenterTab
    ControlCenterTab {}
  }
  Component {
    id: userInterfaceTab
    UserInterfaceTab {}
  }
  Component {
    id: lockScreenTab
    LockScreenTab {}
  }
  Component {
    id: sessionMenuTab
    SessionMenuTab {}
  }
  Component {
    id: systemMonitorTab
    SystemMonitorTab {}
  }
  Component {
    id: pluginsTab
    PluginsTab {}
  }
  Component {
    id: desktopWidgetsTab
    DesktopWidgetsTab {}
  }
  Component {
    id: securityTab
    SecurityTab {}
  }
  Component {
    id: umbrielKeybindsTab
    UmbrielKeybindsPage {}
  }
  Component {
    id: umbrielOverviewTab
    UmbrielOverviewPage {}
  }
  Component {
    id: umbrielWorkspacesTab
    UmbrielWorkspacesPage {}
  }
  Component {
    id: umbrielFocusTab
    UmbrielFocusPage {}
  }
  Component {
    id: umbrielSwitcherTab
    UmbrielSwitcherPage {}
  }
  Component {
    id: umbrielInteractionTab
    UmbrielInteractionPage {}
  }
  Component {
    id: umbrielHotCornersTab
    UmbrielHotCornersPage {}
  }
  Component {
    id: umbrielSharingTab
    UmbrielSharingPage {}
  }
  Component {
    id: umbrielLayoutTab
    UmbrielLayoutPage {}
  }
  Component {
    id: umbrielInputTab
    UmbrielInputPage {}
  }
  Component {
    id: umbrielRulesTab
    UmbrielRulesPage {}
  }
  Component {
    id: umbrielScratchpadsTab
    UmbrielScratchpadsPage {}
  }
  Component {
    id: umbrielAnimationTab
    UmbrielAnimationPage {}
  }
  Component {
    id: umbrielAppearanceTab
    UmbrielAppearancePage {}
  }
  Component {
    id: umbrielLayersTab
    UmbrielLayersPage {}
  }
  Component {
    id: umbrielPermissionsTab
    UmbrielPermissionsPage {}
  }
  Component {
    id: umbrielDiagnosticsTab
    UmbrielDiagnosticsPage {}
  }

  Connections {
    target: UmbrielStudioStore
    function onOpenPage(name) {
      const pages = ({
                       "layout": SettingsPanel.Tab.UmbrielLayout,
                       "input": SettingsPanel.Tab.UmbrielInput,
                       "rules": SettingsPanel.Tab.UmbrielRules,
                       "scratchpads": SettingsPanel.Tab.UmbrielScratchpads,
                       "animation": SettingsPanel.Tab.UmbrielAnimation,
                       "appearance": SettingsPanel.Tab.UmbrielAppearance,
                       "layers": SettingsPanel.Tab.UmbrielLayers,
                       "permissions": SettingsPanel.Tab.UmbrielPermissions,
                       "diagnostics": SettingsPanel.Tab.UmbrielDiagnostics
                     });
      if (pages[name] !== undefined)
        root.navigateToTab(pages[name], -1);
    }
  }

  function updateTabsModel() {
    let newTabs = [
          {
            "id": SettingsPanel.Tab.General,
            "label": "common.general",
            "section": "",
            "icon": "settings-general",
            "source": generalTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UserInterface,
            "label": "panels.user-interface.title",
            "section": "common.appearance",
            "icon": "settings-user-interface",
            "source": userInterfaceTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.ColorScheme,
            "label": "panels.color-scheme.title",
            "section": "common.appearance",
            "icon": "settings-color-scheme",
            "source": colorSchemeTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Wallpaper,
            "label": "common.wallpaper",
            "section": "common.appearance",
            "icon": "settings-wallpaper",
            "source": wallpaperTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Bar,
            "label": "panels.bar.title",
            "section": "settings.sidebar.workspace",
            "icon": "settings-bar",
            "source": barTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Dock,
            "label": "panels.dock.title",
            "section": "settings.sidebar.workspace",
            "icon": "settings-dock",
            "source": dockTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Launcher,
            "label": "panels.launcher.title",
            "section": "settings.sidebar.workspace",
            "icon": "settings-launcher",
            "source": launcherTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.DesktopWidgets,
            "label": "panels.desktop-widgets.title",
            "section": "settings.sidebar.workspace",
            "icon": "clock",
            "source": desktopWidgetsTab,
            "ownsScroll": false
          },
          {
            "id": SettingsPanel.Tab.ControlCenter,
            "label": "panels.control-center.title",
            "section": "settings.sidebar.shell-interface",
            "icon": "settings-control-center",
            "source": controlCenterTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Notifications,
            "label": "common.notifications",
            "section": "settings.sidebar.shell-interface",
            "icon": "settings-notifications",
            "source": notificationsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.OSD,
            "label": "panels.osd.title",
            "section": "settings.sidebar.shell-interface",
            "icon": "settings-osd",
            "source": osdTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Umbriel,
            "label": "panels.umbriel.tab-keybinds",
            "section": "panels.umbriel.title",
            "icon": "keyboard",
            "source": umbrielKeybindsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielOverview,
            "label": "panels.umbriel.tab-overview",
            "section": "panels.umbriel.title",
            "icon": "layout-dashboard",
            "source": umbrielOverviewTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielWorkspaces,
            "label": "panels.umbriel.tab-workspaces",
            "section": "panels.umbriel.title",
            "icon": "layout-grid",
            "source": umbrielWorkspacesTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielFocus,
            "label": "panels.umbriel.tab-focus",
            "section": "panels.umbriel.title",
            "icon": "mouse",
            "source": umbrielFocusTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielSwitcher,
            "label": "panels.umbriel.tab-switcher",
            "section": "panels.umbriel.title",
            "icon": "stack-2",
            "source": umbrielSwitcherTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielInteraction,
            "label": "panels.umbriel.tab-interaction",
            "section": "panels.umbriel.title",
            "icon": "bolt",
            "source": umbrielInteractionTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielHotCorners,
            "label": "panels.umbriel.tab-corners",
            "section": "panels.umbriel.title",
            "icon": "focus-2",
            "source": umbrielHotCornersTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielSharing,
            "label": "panels.umbriel.tab-sharing",
            "section": "panels.umbriel.title",
            "icon": "screen-share",
            "source": umbrielSharingTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielLayout,
            "label": "studio.tab-layout",
            "section": "panels.umbriel.title",
            "icon": "layout-columns",
            "source": umbrielLayoutTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielInput,
            "label": "studio.tab-input",
            "section": "panels.umbriel.title",
            "icon": "adjustments-horizontal",
            "source": umbrielInputTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielRules,
            "label": "studio.tab-rules",
            "section": "panels.umbriel.title",
            "icon": "list-details",
            "source": umbrielRulesTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielScratchpads,
            "label": "studio.tab-scratchpads",
            "section": "panels.umbriel.title",
            "icon": "window",
            "source": umbrielScratchpadsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielAnimation,
            "label": "studio.tab-animation",
            "section": "panels.umbriel.title",
            "icon": "wind",
            "source": umbrielAnimationTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielAppearance,
            "label": "studio.tab-appearance",
            "section": "panels.umbriel.title",
            "icon": "brush",
            "source": umbrielAppearanceTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielLayers,
            "label": "studio.tab-layers",
            "section": "panels.umbriel.title",
            "icon": "layers-intersect",
            "source": umbrielLayersTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielPermissions,
            "label": "studio.tab-permissions",
            "section": "panels.umbriel.title",
            "icon": "shield-check",
            "source": umbrielPermissionsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.UmbrielDiagnostics,
            "label": "studio.tab-diagnostics",
            "section": "panels.umbriel.title",
            "icon": "stethoscope",
            "source": umbrielDiagnosticsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.SessionMenu,
            "label": "session-menu.title",
            "section": "settings.sidebar.session-security",
            "icon": "settings-session-menu",
            "source": sessionMenuTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Security,
            "label": "panels.security.title",
            "section": "settings.sidebar.session-security",
            "icon": "shield-lock",
            "source": securityTab,
            "ownsScroll": false
          },
          {
            "id": SettingsPanel.Tab.LockScreen,
            "label": "panels.lock-screen.title",
            "section": "settings.sidebar.session-security",
            "icon": "settings-lock-screen",
            "source": lockScreenTab,
            "ownsScroll": false
          },
          {
            "id": SettingsPanel.Tab.Idle,
            "label": "panels.idle.title",
            "section": "settings.sidebar.session-security",
            "icon": "settings-idle",
            "source": idleTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Audio,
            "label": "panels.audio.title",
            "section": "common.devices",
            "icon": "settings-audio",
            "source": audioTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Display,
            "label": "panels.display.title",
            "section": "common.devices",
            "icon": "settings-display",
            "source": displayTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Connections,
            "label": "panels.connections.title",
            "section": "",
            "icon": "settings-network",
            "source": connectionsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Location,
            "label": "panels.region.title",
            "section": "panels.system.title",
            "icon": "settings-location",
            "source": regionTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.System,
            "label": "system-monitor.title",
            "section": "panels.system.title",
            "icon": "settings-system-monitor",
            "source": systemMonitorTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Plugins,
            "label": "panels.plugins.title",
            "section": "settings.sidebar.integrations",
            "icon": "plugin",
            "source": pluginsTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.Hooks,
            "label": "panels.hooks.title",
            "section": "settings.sidebar.integrations",
            "icon": "settings-hooks",
            "source": hooksTab,
            "ownsScroll": true
          },
          {
            "id": SettingsPanel.Tab.About,
            "label": "panels.about.title",
            "section": "",
            "icon": "settings-about",
            "source": aboutTab,
            "ownsScroll": true
          }
        ];

    newTabs = newTabs.filter(t => t.section !== "panels.umbriel.title" || CompositorService.isUmbriel);

    root.tabsModel = newTabs;
  }

  function selectTabById(tabId) {
    for (var i = 0; i < tabsModel.length; i++) {
      if (tabsModel[i].id === tabId) {
        currentTabIndex = i;
        return;
      }
    }
    currentTabIndex = 0;
  }

  function initialize(entry = null) {
    ProgramCheckerService.checkAllPrograms();
    root.clearPendingNavigation();
    root.clearHighlightImmediately();
    root.clearSearch();
    root.currentTabIndex = -1;
    updateTabsModel();

    let targetIndex = -1;
    if (entry) {
      // Search indexes describe display order, not SettingsPanel.Tab enum values.
      const entryIndex = SettingsNavigation.findTabIndexByLabel(root.tabsModel, entry.tabLabel);
      targetIndex = entryIndex >= 0 ? entryIndex : (root.tabsModel.length > 0 ? 0 : -1);
    } else {
      const resolved = root.resolveNavigationTarget(root.requestedTab, root.requestedSubTab);
      const requestedIndex = SettingsNavigation.findTabIndexById(root.tabsModel, resolved.tab);
      targetIndex = requestedIndex >= 0 ? requestedIndex : (root.tabsModel.length > 0 ? 0 : -1);
      if (resolved.subTab >= 0 && targetIndex >= 0) {
        root._pendingTabId = root.tabsModel[targetIndex].id;
        root._pendingSubTab = resolved.subTab;
        root._pendingGroup = "";
      }
    }
    root.requestedSubTab = -1;
    if (targetIndex >= 0)
      root.currentTabIndex = targetIndex;
    revealPage();
    // Skip auto-focus on Nvidia GPUs - cursor blink causes UI choppiness
    const isNvidia = SystemStatService.gpuType === "nvidia";
    initializeFocusTimer.focusSearch = root.sidebarExpanded && !isNvidia;
    initializeFocusTimer.restart();
  }

  // Handle typing when sidebar is collapsed
  focus: true
  Keys.onPressed: event => {
    if (!sidebarExpanded && event.text.length > 0 && event.text.trim() !== "") {
      // Only capture if it looks like visible text
      if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
        return;

      // Explicitly ignore backspace and similar keys that might have text but shouldn't trigger search
      if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete || event.key === Qt.Key_Escape)
        return;

      wasCollapsedBeforeSearch = true;
      sidebarExpanded = true;
      searchInput.text = event.text;
      root.requestSearchFocus(true);
      event.accepted = true;
    }
  }

  // Scroll functions
  function scrollDown() {
    if (activeScrollView && activeScrollView.ScrollBar.vertical) {
      const scrollBar = activeScrollView.ScrollBar.vertical;
      const stepSize = activeScrollView.height * 0.1;
      scrollBar.position = Math.min(scrollBar.position + stepSize / activeScrollView.contentHeight, 1.0 - scrollBar.size);
    }
  }

  function scrollUp() {
    if (activeScrollView && activeScrollView.ScrollBar.vertical) {
      const scrollBar = activeScrollView.ScrollBar.vertical;
      const stepSize = activeScrollView.height * 0.1;
      scrollBar.position = Math.max(scrollBar.position - stepSize / activeScrollView.contentHeight, 0);
    }
  }

  function scrollPageDown() {
    if (activeScrollView && activeScrollView.ScrollBar.vertical) {
      const scrollBar = activeScrollView.ScrollBar.vertical;
      const pageSize = activeScrollView.height * 0.9;
      scrollBar.position = Math.min(scrollBar.position + pageSize / activeScrollView.contentHeight, 1.0 - scrollBar.size);
    }
  }

  function scrollPageUp() {
    if (activeScrollView && activeScrollView.ScrollBar.vertical) {
      const scrollBar = activeScrollView.ScrollBar.vertical;
      const pageSize = activeScrollView.height * 0.9;
      scrollBar.position = Math.max(scrollBar.position - pageSize / activeScrollView.contentHeight, 0);
    }
  }

  // Tab navigation functions
  function selectNextTab() {
    if (tabsModel.length > 0) {
      currentTabIndex = (currentTabIndex + 1) % tabsModel.length;
    }
  }

  function selectPreviousTab() {
    if (tabsModel.length > 0) {
      currentTabIndex = (currentTabIndex - 1 + tabsModel.length) % tabsModel.length;
    }
  }

  // Shared page cycling for panel and window hosts.
  Shortcut {
    sequence: "Ctrl+Tab"
    enabled: !PanelService.isKeybindRecording
    onActivated: root.selectNextTab()
  }

  Shortcut {
    sequence: "Ctrl+Shift+Tab"
    enabled: !PanelService.isKeybindRecording
    onActivated: root.selectPreviousTab()
  }

  // Main UI
  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginXL
    spacing: 0

    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: Style.marginL

      // Sidebar
      Item {
        id: sidebar

        Layout.preferredWidth: Math.round(root.sidebarExpanded ? 244 * Style.uiScaleRatio : sidebarToggle.width + Style.margin2M)
        Layout.fillHeight: true
        Layout.alignment: Qt.AlignTop

        NDropShadow {
          anchors.fill: sidebarSurface
          source: sidebarSurface
          autoPaddingEnabled: true
          shadowColor: HydraColor.mShadow
          shadowOpacity: Style.shadowOpacity * Style.opacityLight
          shadowHorizontalOffset: 0
          shadowVerticalOffset: Style.marginXXS
        }

        NBox {
          id: sidebarSurface
          anchors.fill: parent
          radius: Style.radiusL
          color: Style.materialFill(HydraColor.mSurfaceContainerHigh)
          forceOpaque: true
          border.width: 0
        }

        Behavior on Layout.preferredWidth {
          NumberAnimation {
            duration: Style.animationFast
            easing.type: Easing.InOutQuad
          }
        }

        // Sidebar content
        ColumnLayout {
          anchors.fill: parent
          spacing: Style.marginS
          anchors.margins: Style.marginM

          // Sidebar toggle button
          Item {
            id: toggleContainer
            Layout.fillWidth: true
            Layout.preferredHeight: Math.round(toggleRow.implicitHeight + Style.margin2S)

            NStateLayer {
              id: sidebarToggle
              width: Math.round(toggleRow.implicitWidth + Style.margin2S)
              height: parent.height
              anchors.left: parent.left
              radius: height / 2
              hovering: toggleMouseArea.containsMouse
              pressed: toggleMouseArea.pressed
              focusPolicy: Qt.StrongFocus
              Accessible.role: Accessible.Button
              Accessible.name: root.sidebarExpanded ? I18n.tr("tooltips.collapse") : I18n.tr("tooltips.expand")

              RowLayout {
                id: toggleRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Style.marginS
                spacing: 0

                NIcon {
                  icon: root.sidebarExpanded ? "layout-sidebar-right-expand" : "layout-sidebar-left-expand"
                  color: HydraColor.mOnSurface
                  pointSize: Style.fontSizeXL
                }
              }

              MouseArea {
                id: toggleMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                  TooltipService.show(sidebarToggle, root.sidebarExpanded ? I18n.tr("tooltips.collapse") : I18n.tr("tooltips.expand"));
                }
                onExited: {
                  TooltipService.hide();
                }
                onClicked: {
                  TooltipService.hide();
                  sidebarToggle.forceActiveFocus();
                  root.sidebarExpanded = !root.sidebarExpanded;
                }
              }

              Keys.onReturnPressed: root.sidebarExpanded = !root.sidebarExpanded
              Keys.onSpacePressed: root.sidebarExpanded = !root.sidebarExpanded
            }

            NText {
              anchors.left: sidebarToggle.right
              anchors.leftMargin: Style.marginM
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              visible: root.sidebarExpanded
              text: "Hydra"
              pointSize: Style.fontSizeL
              font.weight: Style.fontWeightSemiBold
              elide: Text.ElideRight
            }
          }

          // Search container wrapper to prevent layout jumps
          Item {
            id: searchContainerWrapper
            Layout.fillWidth: true
            Layout.preferredHeight: searchInput.implicitHeight > 0 ? searchInput.implicitHeight : (Style.fontSizeXL + Style.margin2M)

            // Search input
            NTextInput {
              id: searchInput
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              placeholderText: I18n.tr("common.search")
              inputIconName: "search"
              visible: opacity > 0
              opacity: root.sidebarExpanded ? 1.0 : 0.0

              Behavior on opacity {
                NumberAnimation {
                  duration: Style.animationFast
                  easing.type: Easing.InOutQuad
                }
              }

              onTextChanged: root.searchText = text
              onAccepted: {
                if (root.searchText.trim() !== "")
                  root.searchActivate();
              }
            }

            // Search button for collapsed sidebar
            Item {
              id: searchCollapsedContainer
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              height: Math.round(searchCollapsedRow.implicitHeight + Style.margin2S)
              visible: opacity > 0
              opacity: !root.sidebarExpanded ? 1.0 : 0.0

              Behavior on opacity {
                NumberAnimation {
                  duration: Style.animationFast
                  easing.type: Easing.InOutQuad
                }
              }

              NStateLayer {
                id: searchCollapsedButton
                width: Math.round(searchCollapsedRow.implicitWidth + Style.margin2S)
                height: parent.height
                anchors.left: parent.left
                radius: height / 2
                hovering: searchCollapsedMouseArea.containsMouse
                pressed: searchCollapsedMouseArea.pressed
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("common.search")

                RowLayout {
                  id: searchCollapsedRow
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.left: parent.left
                  anchors.leftMargin: Style.marginS
                  spacing: 0

                  NIcon {
                    icon: "search"
                    color: HydraColor.mOnSurface
                    pointSize: Style.fontSizeXL
                  }
                }

                MouseArea {
                  id: searchCollapsedMouseArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    searchCollapsedButton.forceActiveFocus();
                    root.sidebarExpanded = true;
                    root.wasCollapsedBeforeSearch = false; // Expanding manually resets this
                    root.requestSearchFocus(false);
                  }
                  onEntered: {
                    TooltipService.show(searchCollapsedButton, I18n.tr("common.search"));
                  }
                  onExited: {
                    TooltipService.hide();
                  }
                }

                Keys.onReturnPressed: {
                  root.sidebarExpanded = true;
                  root.requestSearchFocus(false);
                }
                Keys.onSpacePressed: {
                  root.sidebarExpanded = true;
                  root.requestSearchFocus(false);
                }
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Style.marginS
            Layout.bottomMargin: Style.marginS
            spacing: Style.marginM
            visible: root.sidebarExpanded

            NImageRounded {
              Layout.preferredWidth: Style.baseWidgetSize * Style.uiScaleRatio
              Layout.preferredHeight: Layout.preferredWidth
              radius: width / 2
              imagePath: Settings.preprocessPath(Settings.data.general.avatarImage)
              fallbackIcon: "person"
              fallbackIconSize: Style.fontSizeL
              Accessible.ignored: true
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                text: HostService.displayName
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                elide: Text.ElideRight
              }

              NText {
                Layout.fillWidth: true
                text: I18n.tr("common.settings")
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
                elide: Text.ElideRight
              }
            }
          }

          Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Search results list
            NListView {
              id: searchResultsList
              anchors.fill: parent
              model: root.searchResults
              spacing: Style.marginXS
              visible: root.searchText.trim() !== ""
              verticalPolicy: ScrollBar.AlwaysOff
              gradientColor: "transparent"
              reserveScrollbarSpace: false

              HoverHandler {
                onPointChanged: {
                  if (!root._mouseInitialized) {
                    root._lastMouseX = point.position.x;
                    root._lastMouseY = point.position.y;
                    root._mouseInitialized = true;
                    return;
                  }

                  const deltaX = Math.abs(point.position.x - root._lastMouseX);
                  const deltaY = Math.abs(point.position.y - root._lastMouseY);
                  if (deltaX + deltaY >= 5) {
                    root.ignoreMouseHover = false;
                    root._lastMouseX = point.position.x;
                    root._lastMouseY = point.position.y;
                  }
                }
              }

              delegate: NStateLayer {
                id: resultItem
                width: searchResultsList.width - (searchResultsList.verticalScrollBarActive ? Style.marginM : 0)
                height: resultColumn.implicitHeight + Style.margin2M
                radius: Style.iRadiusL
                readonly property bool selected: index === root.searchSelectedIndex
                readonly property bool effectiveHover: !root.ignoreMouseHover && resultMouseArea.containsMouse
                baseColor: selected ? HydraColor.mSecondaryContainer : "transparent"
                stateColor: selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
                hovering: effectiveHover
                pressed: resultMouseArea.pressed

                ColumnLayout {
                  id: resultColumn
                  anchors.fill: parent
                  anchors.leftMargin: Style.marginL
                  anchors.rightMargin: Style.marginL
                  anchors.topMargin: Style.marginM
                  anchors.bottomMargin: Style.marginM
                  spacing: 0

                  NText {
                    text: I18n.tr(modelData.labelKey)
                    pointSize: Style.fontSizeM
                    font.weight: Style.fontWeightSemiBold
                    color: resultItem.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  NText {
                    visible: text !== ""
                    text: root.resultPath(modelData)
                    pointSize: Style.fontSizeXS
                    color: resultItem.selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }
                }

                MouseArea {
                  id: resultMouseArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: {
                    if (!root.ignoreMouseHover)
                      root.searchSelectedIndex = index;
                  }
                  onClicked: {
                    root.searchSelectedIndex = index;
                    root.navigateToResult(modelData);
                  }
                }
              }
            }

            // Tab list
            NListView {
              id: sidebarList
              visible: root.searchText.trim() === ""
              anchors.fill: parent
              model: root.tabsModel
              cacheBuffer: contentHeight
              spacing: 0
              currentIndex: root.currentTabIndex
              horizontalPolicy: ScrollBar.AlwaysOff
              verticalPolicy: ScrollBar.AlwaysOff
              gradientColor: "transparent"
              reserveScrollbarSpace: false

              section.property: "section"
              section.criteria: ViewSection.FullString
              section.delegate: NStateLayer {
                id: category
                required property string section
                readonly property bool expanded: root.expandedSections[section] === true
                readonly property color ink: root.currentSection === section ? HydraColor.mPrimary : HydraColor.mOnSurface
                // ListView manages section visibility when recycling headers.
                readonly property bool shown: root.sidebarExpanded && section !== ""
                enabled: shown
                opacity: shown ? 1 : 0
                Accessible.ignored: !shown
                width: sidebarList.width
                height: shown ? Math.max(40 * Style.uiScaleRatio, categoryRow.implicitHeight + Style.marginM) : 0
                radius: Style.radiusM
                hovering: categoryMouse.containsMouse
                pressed: categoryMouse.pressed
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.Button
                Accessible.name: section ? I18n.tr(section) : ""
                Accessible.expandable: true
                Accessible.expanded: expanded
                Accessible.onPressAction: toggle()
                Keys.onReturnPressed: toggle()
                Keys.onEnterPressed: toggle()
                Keys.onSpacePressed: toggle()
                Keys.onRightPressed: root.setSectionExpanded(section, true)
                Keys.onLeftPressed: root.setSectionExpanded(section, false)

                function toggle() {
                  root.setSectionExpanded(section, !expanded);
                }

                RowLayout {
                  id: categoryRow
                  anchors.fill: parent
                  anchors.leftMargin: Style.marginS
                  anchors.rightMargin: Style.marginS
                  spacing: Style.marginM
                  NSettingsIcon {
                    icon: root.sectionIcons[category.section] ?? "settings"
                    size: Math.round(24 * Style.uiScaleRatio)
                    pointSize: Style.fontSizeM
                    color: category.ink
                  }
                  NText {
                    text: category.Accessible.name
                    Layout.fillWidth: true
                    color: category.ink
                    pointSize: Style.fontSizeM
                    font.weight: Style.fontWeightSemiBold
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }
                  NIcon {
                    icon: category.expanded ? "chevron-down" : "chevron-right"
                    color: category.ink
                    pointSize: Style.fontSizeS
                  }
                }
                MouseArea {
                  id: categoryMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    category.forceActiveFocus(Qt.MouseFocusReason);
                    category.toggle();
                  }
                }
              }

              delegate: NStateLayer {
                id: tabItem
                readonly property bool nested: root.sidebarExpanded && !!modelData.section
                readonly property bool shown: !nested || root.expandedSections[modelData.section] === true
                readonly property real iconSize: Math.round(Style.baseWidgetSize * Style.uiScaleRatio - Style.marginM)
                visible: shown
                width: sidebarList.width
                height: shown ? Math.max(Math.round(36 * Style.uiScaleRatio), tabEntryRow.implicitHeight + Style.margin2XS) : 0
                radius: height / 2
                baseColor: selected ? HydraColor.mSecondaryContainer : "transparent"
                stateColor: tabTextColor
                pressed: tabMouseArea.pressed
                focusPolicy: Qt.StrongFocus
                Accessible.role: Accessible.PageTab
                Accessible.name: I18n.tr(modelData.label)
                Accessible.selected: selected
                Accessible.onPressAction: root.currentTabIndex = index
                readonly property bool selected: index === root.currentTabIndex
                property color tabTextColor: selected ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface

                Behavior on tabTextColor {
                  enabled: !HydraColor.isTransitioning
                  ColorAnimation {
                    duration: tabItem.hovering ? Style.hoverEnterDuration : Style.hoverLeaveDuration
                    easing.type: Easing.OutCubic
                  }
                }

                RowLayout {
                  id: tabEntryRow
                  anchors.fill: parent
                  anchors.leftMargin: root.sidebarExpanded ? (tabItem.nested ? Style.marginXL : Style.marginS) : Math.max(0, Math.round((tabItem.width - tabItem.iconSize) / 2))
                  anchors.rightMargin: root.sidebarExpanded ? Style.marginS : 0
                  spacing: root.sidebarExpanded ? Style.marginM : 0

                  NSettingsIcon {
                    icon: modelData.icon
                    size: tabItem.iconSize
                    pointSize: Style.fontSizeL
                    color: tabTextColor
                    Layout.alignment: root.sidebarExpanded ? Qt.AlignLeft | Qt.AlignVCenter : Qt.AlignHCenter | Qt.AlignVCenter
                  }

                  NText {
                    text: I18n.tr(modelData.label)
                    color: tabTextColor
                    pointSize: Style.fontSizeM
                    font.weight: tabItem.selected ? Style.fontWeightSemiBold : Style.fontWeightMedium
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    elide: Text.ElideRight
                    visible: root.sidebarExpanded
                  }
                }

                MouseArea {
                  id: tabMouseArea
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton
                  cursorShape: Qt.PointingHandCursor
                  onEntered: {
                    tabItem.hovering = true;
                    // Show tooltip when sidebar is collapsed
                    if (!root.sidebarExpanded) {
                      TooltipService.show(tabItem, I18n.tr(modelData.label));
                    }
                  }
                  onExited: {
                    tabItem.hovering = false;
                    // Hide tooltip when sidebar is collapsed
                    if (!root.sidebarExpanded) {
                      TooltipService.hide();
                    }
                  }
                  onCanceled: {
                    tabItem.hovering = false;
                    if (!root.sidebarExpanded) {
                      TooltipService.hide();
                    }
                  }
                  onClicked: {
                    tabItem.forceActiveFocus(Qt.MouseFocusReason);
                    root.currentTabIndex = index;
                    // Hide tooltip on click
                    if (!root.sidebarExpanded) {
                      TooltipService.hide();
                    }
                  }
                }

                Keys.onReturnPressed: root.currentTabIndex = index
                Keys.onEnterPressed: root.currentTabIndex = index
                Keys.onSpacePressed: root.currentTabIndex = index
              }
            }
          }
        }
      }

      // Content pane
      NBox {
        id: contentPane
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.alignment: Qt.AlignTop
        radius: Style.radiusL
        color: HydraColor.mSurfaceContainer
        border.color: "transparent"

        ColumnLayout {
          id: contentLayout
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.topMargin: Style.marginL
          anchors.bottomMargin: Style.marginL
          // Capped so lines of text don't stretch unreadably wide in the
          // spacious window mode; still clamped to parent.width so the
          // smaller attached/centered SmartPanel modes are unaffected.
          width: Math.min(parent.width - Style.marginL * 2, 1040 * Style.uiScaleRatio)
          spacing: Style.marginS

          // Header row (fixed; includes the current category path)
          RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: Style.marginS

            NSettingsIcon {
              icon: root.tabsModel[root.currentTabIndex]?.icon ?? ""
              size: Style.baseWidgetSize * Style.uiScaleRatio
              pointSize: Style.fontSizeXL
              color: HydraColor.mPrimary
              Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                visible: root.currentCategoryLabel !== ""
                text: root.currentCategoryLabel
                pointSize: Style.fontSizeXS
                font.weight: Style.fontWeightMedium
                color: HydraColor.mOnSurfaceVariant
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                text: root.tabsModel[root.currentTabIndex]?.label ? I18n.tr(root.tabsModel[root.currentTabIndex].label) : ""
                pointSize: Style.fontSizeXXL
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NIconButton {
              icon: "close"
              tooltipText: I18n.tr("common.close")
              Layout.alignment: Qt.AlignTop
              colorBg: HydraColor.mSurfaceContainerHigh
              colorBgHover: HydraColor.mSecondaryContainer
              colorFg: HydraColor.mOnSurfaceVariant
              colorFgHover: HydraColor.mOnSecondaryContainer
              colorBorder: "transparent"
              colorBorderHover: "transparent"
              onClicked: root.closeRequested()
            }
          }

          // Tab content area
          Rectangle {
            id: tabContentArea
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "transparent"

            Repeater {
              id: contentRepeater
              model: root.tabsModel
              delegate: Item {
                id: pageSlot
                anchors.fill: parent
                readonly property bool isCurrent: index === root.currentTabIndex
                readonly property var tabData: root.tabsModel[index]
                readonly property bool ownsScroll: !!tabData?.ownsScroll
                visible: isCurrent
                opacity: 0

                NumberAnimation on opacity {
                  id: fadeInAnim
                  from: 0
                  to: 1
                  duration: Style.animationFast
                  easing.type: Easing.OutCubic
                  running: false
                }

                Component.onCompleted: {
                  if (pageSlot.isCurrent)
                    fadeInAnim.start();
                }

                onIsCurrentChanged: {
                  if (isCurrent)
                    fadeInAnim.restart();
                }

                // Standalone pages without internal tabs retain one owner scroll here.
                NScrollView {
                  id: legacyScrollView
                  anchors.fill: parent
                  visible: !pageSlot.ownsScroll
                  horizontalPolicy: ScrollBar.AlwaysOff
                  verticalPolicy: ScrollBar.AsNeeded
                  leftPadding: 0
                  topPadding: Style.marginM
                  bottomPadding: Style.marginL
                  userRightPadding: 0
                  reserveScrollbarSpace: true
                  gradientColor: HydraColor.mSurfaceContainer

                  Loader {
                    id: legacyLoader
                    active: pageSlot.isCurrent && !pageSlot.ownsScroll
                    sourceComponent: pageSlot.tabData?.source
                    width: legacyScrollView.availableWidth
                    onLoaded: root.attachPage(item, legacyScrollView, pageSlot.index)
                    onItemChanged: {
                      if (!item)
                        root.detachPage(pageSlot.index);
                    }
                  }
                }

                // Grouped pages own a fixed header/tab bar and per-tab scroll.
                Loader {
                  id: ownedLoader
                  anchors.fill: parent
                  visible: pageSlot.ownsScroll
                  active: pageSlot.isCurrent && pageSlot.ownsScroll
                  sourceComponent: pageSlot.tabData?.source
                  onLoaded: {
                    if (item && item.anchors)
                      item.anchors.fill = ownedLoader;
                    root.attachPage(item, null, pageSlot.index);
                  }
                  onItemChanged: {
                    if (!item)
                      root.detachPage(pageSlot.index);
                  }
                }
              }
            }

            // Highlight overlay for search results
            Rectangle {
              id: highlightOverlay
              visible: opacity > 0
              opacity: 0
              color: Qt.alpha(HydraColor.mSecondary, Style.stateHoverOpacity)
              border.color: HydraColor.mSecondary
              border.width: Style.borderM
              radius: Style.radiusS
              z: 100

              SequentialAnimation {
                id: highlightAnimation

                NumberAnimation {
                  target: highlightOverlay
                  property: "opacity"
                  to: 1.0
                  duration: Style.animationSlow
                  easing.type: Easing.OutQuad
                }

                PauseAnimation {
                  duration: 2000
                }

                NumberAnimation {
                  target: highlightOverlay
                  property: "opacity"
                  to: 0
                  duration: Style.animationSlowest
                  easing.type: Easing.InQuad
                }
              }
            }
          }
        }
      }
    }
  }
}
