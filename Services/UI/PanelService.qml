pragma Singleton

import QtQuick
import Quickshell
import qs.Commons
import qs.Services.Compositor
import "ScreenRouting.js" as ScreenRouting

Singleton {
  id: root

  readonly property QtObject lockScreen: CompositorService.lockScreen

  // Panels
  property var registeredPanels: ({})
  property var openedPanel: null
  property var closingPanel: null
  property bool closedImmediately: false

  // Modal panel (SmartPanel.modalOverlay), tracked separately from openedPanel.
  // A modal layers on top of whatever is already open instead of replacing it,
  // so an authentication prompt never tears down the panel that asked for it.
  property var modalPanel: null
  readonly property bool modalOpen: modalPanel !== null
  // Whoever should receive Escape and the arrow-key shortcuts right now.
  readonly property var activePanel: modalPanel || openedPanel

  // Overlay launcher state (separate from normal panels)
  property bool overlayLauncherOpen: false
  property var overlayLauncherScreen: null
  property var overlayLauncherCore: null  // Reference to LauncherCore when overlay is active
  property bool launcherOpenedFromOverview: false
  property var overviewLauncherScreen: null
  property var overviewLauncherPanel: null
  property var pendingLauncherSearch: null
  onOverlayLauncherCoreChanged: {
    if (overlayLauncherCore && pendingLauncherSearch !== null) {
      overlayLauncherCore.setSearchText(pendingLauncherSearch);
      pendingLauncherSearch = null;
    }
  }

  function clearLauncherOwnership() {
    launcherOpenedFromOverview = false;
    overviewLauncherScreen = null;
    overviewLauncherPanel = null;
    pendingLauncherSearch = null;
  }


  // Brief initialization window allows panel text inputs to acquire focus.
  property bool isInitializingKeyboard: false

  // Global state for keybind recording components to block global shortcuts
  property bool isKeybindRecording: false

  signal willOpen
  signal didClose

  // Background slot assignments for dynamic panel background rendering
  // Slot 0: currently opening/open panel, Slot 1: closing panel,
  // Slot 2: modal overlay (stacks over slot 0 rather than replacing it)
  property var backgroundSlotAssignments: [null, null, null]
  signal slotAssignmentChanged(int slotIndex, var panel)

  function assignToSlot(slotIndex, panel) {
    if (backgroundSlotAssignments[slotIndex] !== panel) {
      var newAssignments = backgroundSlotAssignments.slice();
      newAssignments[slotIndex] = panel;
      backgroundSlotAssignments = newAssignments;
      slotAssignmentChanged(slotIndex, panel);
    }
  }

  // Popup menu windows (one per screen) - used for both tray menus and context menus
  property var popupMenuWindows: ({})
  signal popupMenuWindowRegistered(var screen)

  // Register this panel (called after panel is loaded)
  function registerPanel(panel) {
    registeredPanels[panel.objectName] = panel;
    Logger.d("PanelService", "Registered panel:", panel.objectName);
  }

  // Register popup menu window for a screen
  function registerPopupMenuWindow(screen, window) {
    if (!screen || !window)
      return;
    var key = screen.name;
    popupMenuWindows[key] = window;
    Logger.d("PanelService", "Registered popup menu window for screen:", key);
    popupMenuWindowRegistered(screen);
  }

  // Unregister popup menu window for a screen (called on destruction)
  function unregisterPopupMenuWindow(screen) {
    if (!screen)
      return;
    var key = screen.name;
    delete popupMenuWindows[key];
    Logger.d("PanelService", "Unregistered popup menu window for screen:", key);
  }

  // Get popup menu window for a screen
  function getPopupMenuWindow(screen) {
    if (!screen)
      return null;
    return popupMenuWindows[screen.name] || null;
  }

  // Show a context menu with proper handling for all compositors
  // Optional targetItem: if provided, menu will be horizontally centered on this item instead of anchorItem
  function showContextMenu(contextMenu, anchorItem, screen, targetItem) {
    if (!contextMenu || !anchorItem)
      return;

    // Close any previously opened context menu first
    closeContextMenu(screen);

    var popupMenuWindow = getPopupMenuWindow(screen);
    if (popupMenuWindow) {
      popupMenuWindow.showContextMenu(contextMenu);
      contextMenu.openAtItem(anchorItem, screen, targetItem);
    }
  }

  // Close any open context menu or popup menu window
  function closeContextMenu(screen) {
    var popupMenuWindow = getPopupMenuWindow(screen);
    if (popupMenuWindow && popupMenuWindow.visible) {
      popupMenuWindow.close();
    }
  }


  // Native Dashboard entry point for bar widgets and IPC; never opens a legacy panel.
  function openDashboardView(screen, view, anchor, toggle = false) {
    screen = resolveDestination("controlCenter", screen);
    if (anchor && !anchorMatchesScreen(anchor, screen))
      anchor = null;
    const panel = getPanel("controlCenterPanel", screen, false);
    if (!panel)
      return false;
    if (toggle && panel.isPanelOpen && panel.contentItem && (view === "audio" ? panel.contentItem.activeDetailView === "audio" : panel.contentItem.quickActionsPage === view)) {
      panel.close();
    } else {
      panel.showView(view, anchor);
    }
    return true;
  }
  // Find a fallback screen, prioritizing 0x0 position (primary)
  function findFallbackScreen() {
    let primaryCandidate = null;
    let firstScreen = null;

    for (let i = 0; i < Quickshell.screens.length; i++) {
      const s = Quickshell.screens[i];
      if (s.x === 0 && s.y === 0) {
        primaryCandidate = s;
      }
      if (!firstScreen) {
        firstScreen = s;
      }
    }

    return primaryCandidate || firstScreen || null;
  }

  // -----------------------------------------------------
  // Screen routing
  // -----------------------------------------------------
  readonly property var singleRoutingComponents: ["launcher", "controlCenter", "settings", "panels"]

  function _screens() {
    return Quickshell.screens || [];
  }

  function connectedScreenNames() {
    return ScreenRouting.connectedNames(_screens());
  }

  function screenByName(name) {
    if (!name)
      return null;
    var screens = _screens();
    for (var i = 0; i < screens.length; i++) {
      if (screens[i] && screens[i].name === name)
        return screens[i];
    }
    return null;
  }

  function primaryScreen() {
    return ScreenRouting.primaryScreen(_screens()) || findFallbackScreen();
  }

  function primaryScreenName() {
    var primary = primaryScreen();
    return primary && primary.name ? String(primary.name) : "";
  }

  function focusedScreenName() {
    var focused = CompositorService.getFocusedScreen();
    return focused && focused.name ? String(focused.name) : "";
  }

  function routingEntry(componentKey) {
    var routing = Settings.data && Settings.data.routing ? Settings.data.routing : null;
    var entry = routing && componentKey ? routing[componentKey] : null;
    return ScreenRouting.normalizeSingle(entry);
  }

  function resolveDestinationDetailed(componentKey, requestedScreen) {
    var requestedName = requestedScreen && requestedScreen.name ? String(requestedScreen.name) : focusedScreenName();
    return ScreenRouting.resolveSingleDetailed(routingEntry(componentKey), requestedName, connectedScreenNames(), primaryScreenName());
  }

  function resolveDestination(componentKey, requestedScreen) {
    var detailed = resolveDestinationDetailed(componentKey, requestedScreen);
    var target = detailed.screen ? screenByName(detailed.screen) : null;
    if (target)
      return target;
    if (requestedScreen)
      return requestedScreen;
    return findFallbackScreen();
  }

  function resolvePanelScreen(panelName, screen) {
    if (!screen)
      return screen;
    var componentKey = ScreenRouting.componentKeyForPanel(panelName);
    if (!componentKey)
      return screen;
    return resolveDestination(componentKey, screen);
  }

  function routingMonitors(componentKey) {
    if (componentKey === "bar")
      return ScreenRouting.toNameList(Settings.data.bar.monitors || []);
    if (componentKey === "dock")
      return ScreenRouting.toNameList(Settings.data.dock.monitors || []);
    if (componentKey === "notifications")
      return ScreenRouting.toNameList(Settings.data.notifications.monitors || []);
    if (componentKey === "osd")
      return ScreenRouting.toNameList(Settings.data.osd.monitors || []);
    if (componentKey === "widgets") {
      var routing = Settings.data.routing;
      return ScreenRouting.toNameList(routing && routing.widgets && routing.widgets.monitors ? routing.widgets.monitors : []);
    }
    return [];
  }

  function setRoutingMonitors(componentKey, names) {
    var list = ScreenRouting.toNameList(names || []);
    if (componentKey === "bar") {
      Settings.data.bar.monitors = list;
    } else if (componentKey === "dock") {
      Settings.data.dock.monitors = list;
    } else if (componentKey === "notifications") {
      Settings.data.notifications.monitors = list;
    } else if (componentKey === "osd") {
      Settings.data.osd.monitors = list;
    } else if (componentKey === "widgets" && Settings.data.routing && Settings.data.routing.widgets) {
      Settings.data.routing.widgets.monitors = list;
    }
  }

  function setSingleRouting(componentKey, policy, output) {
    var routing = Settings.data && Settings.data.routing ? Settings.data.routing : null;
    if (!routing)
      return;
    var normalized = ScreenRouting.normalizeSingle({
                                                     "policy": policy,
                                                     "output": output
                                                   });
    if (componentKey === "launcher") {
      routing.launcher.policy = normalized.policy;
      routing.launcher.output = normalized.output;
    } else if (componentKey === "controlCenter") {
      routing.controlCenter.policy = normalized.policy;
      routing.controlCenter.output = normalized.output;
    } else if (componentKey === "settings") {
      routing.settings.policy = normalized.policy;
      routing.settings.output = normalized.output;
    } else if (componentKey === "panels") {
      routing.panels.policy = normalized.policy;
      routing.panels.output = normalized.output;
    }
  }

  function monitorSelection(componentKey) {
    return ScreenRouting.monitorSelection(routingMonitors(componentKey), connectedScreenNames());
  }

  function visibleOnMonitors(componentKey, screenName) {
    return ScreenRouting.visibleOnMonitors(routingMonitors(componentKey), screenName || "", connectedScreenNames());
  }

  function routingComponentEnabled(componentKey) {
    if (componentKey === "dock")
      return Settings.data.dock.enabled !== false;
    if (componentKey === "notifications")
      return Settings.data.notifications.enabled !== false;
    if (componentKey === "osd")
      return Settings.data.osd.enabled !== false;
    if (componentKey === "widgets")
      return Settings.data.desktopWidgets.enabled === true;
    return true;
  }

  function isRoutingTargetScreen(screenName) {
    if (!screenName)
      return false;
    for (var i = 0; i < singleRoutingComponents.length; i++) {
      var key = singleRoutingComponents[i];
      var entry = routingEntry(key);
      if (entry.policy === "pointer")
        continue;
      var detailed = resolveDestinationDetailed(key, null);
      if (detailed.screen === screenName)
        return true;
    }
    return false;
  }

  function anchorMatchesScreen(anchor, screen) {
    if (!anchor || !screen || !screen.name)
      return true;
    if (!anchor.screen || !anchor.screen.name)
      return true;
    return anchor.screen.name === screen.name;
  }

  // Returns a panel (loads it on-demand if not yet loaded)
  // By default, if panel not found on screen, tries other screens (favoring 0x0)
  // Pass fallback=false to disable this behavior
  function getPanel(name, screen, fallback = true) {
    if (!screen) {
      Logger.d("PanelService", "missing screen for getPanel:", name);
      // If no screen specified, return the first matching panel
      for (var key in registeredPanels) {
        if (key.startsWith(name + "-")) {
          return registeredPanels[key];
        }
      }
      return null;
    }

    screen = resolvePanelScreen(name, screen);
    var panelKey = `${name}-${screen.name}`;

    // Check if panel is already loaded
    if (registeredPanels[panelKey]) {
      return registeredPanels[panelKey];
    }

    // If fallback enabled, try to find panel on another screen
    if (fallback) {
      // First try the primary screen (0x0)
      var fallbackScreen = findFallbackScreen();
      if (fallbackScreen && fallbackScreen.name !== screen.name) {
        var fallbackKey = `${name}-${fallbackScreen.name}`;
        if (registeredPanels[fallbackKey]) {
          Logger.d("PanelService", "Panel fallback from", screen.name, "to", fallbackScreen.name);
          return registeredPanels[fallbackKey];
        }
      }

      // Try any other screen
      for (var key in registeredPanels) {
        if (key.startsWith(name + "-")) {
          Logger.d("PanelService", "Panel fallback to first available:", key);
          return registeredPanels[key];
        }
      }
    }

    Logger.w("PanelService", "Panel not found:", panelKey);
    return null;
  }

  // Check if a panel exists
  function hasPanel(name) {
    return name in registeredPanels;
  }

  // Check if panels can be shown on a given screen (has bar enabled or allowPanelsOnScreenWithoutBar)
  function canShowPanelsOnScreen(screen) {
    if (!screen)
      return false;
    const allowPanelsOnScreenWithoutBar = Settings.data.general.allowPanelsOnScreenWithoutBar;
    return allowPanelsOnScreenWithoutBar || visibleOnMonitors("bar", screen.name) || isRoutingTargetScreen(screen.name);
  }

  // Find a screen that can show panels
  function findScreenForPanels() {
    const screens = _screens();
    for (let i = 0; i < screens.length; i++) {
      if (canShowPanelsOnScreen(screens[i])) {
        return screens[i];
      }
    }
    return findFallbackScreen();
  }

  // Timer to switch from Exclusive to OnDemand keyboard focus on Hyprland
  Timer {
    id: keyboardInitTimer
    interval: 100
    repeat: false
    onTriggered: {
      root.isInitializingKeyboard = false;
    }
  }

  // Helper to keep only one panel open at any time
  function willOpenPanel(panel) {
    if (CompositorService.overviewActive && !(launcherOpenedFromOverview && panel === overviewLauncherPanel))
      CompositorService.closeOverview();
    // Close overlay launcher if open
    if (overlayLauncherOpen) {
      overlayLauncherOpen = false;
      overlayLauncherScreen = null;
    }

    if (openedPanel && openedPanel !== panel) {
      // Move current panel to closing slot before closing it
      closingPanel = openedPanel;
      assignToSlot(1, closingPanel);
      openedPanel.close();
    }

    // Assign new panel to open slot
    openedPanel = panel;
    assignToSlot(0, panel);

    // Start keyboard initialization period (for Hyprland workaround)
    if (panel && panel.exclusiveKeyboard) {
      isInitializingKeyboard = true;
      keyboardInitTimer.restart();
    }

    // emit signal
    willOpen();
  }

  // Modal counterpart of willOpenPanel: deliberately leaves openedPanel and the
  // overlay launcher untouched so the modal stacks over them.
  function willOpenModal(panel) {
    modalPanel = panel;
    assignToSlot(2, panel);

    // The modal owns keyboard focus while it is up (password fields et al).
    if (panel && panel.exclusiveKeyboard) {
      isInitializingKeyboard = true;
      keyboardInitTimer.restart();
    }

    willOpen();
  }

  function closedModal(panel) {
    if (modalPanel && modalPanel !== panel)
      return;

    modalPanel = null;
    assignToSlot(2, null);
    isInitializingKeyboard = false;
    keyboardInitTimer.stop();
    didClose();
  }

  // Open launcher panel (handles both normal and overlay mode)
  function openLauncher(screen, fromOverview = false) {
    screen = resolveDestination("launcher", screen);
    if (!fromOverview) clearLauncherOwnership();
    if (CompositorService.overviewActive && !fromOverview)
      CompositorService.closeOverview();
    if (Settings.data.appLauncher.overviewLayer) {
      // Close any regular panel first
      if (openedPanel) {
        closingPanel = openedPanel;
        assignToSlot(1, closingPanel);
        openedPanel.close();
        openedPanel = null;
      }
      // Open overlay launcher
      closedImmediately = false;
      overlayLauncherOpen = true;
      overlayLauncherScreen = screen;
      willOpen();
    } else {
      // Normal mode - use the SmartPanel
      var panel = getPanel("launcherPanel", screen);
      if (panel) {
        if (fromOverview) overviewLauncherPanel = panel;
        panel.open();
      }
    }
  }

  // Toggle launcher panel
  function toggleLauncher(screen) {
    screen = resolveDestination("launcher", screen);
    if (Settings.data.appLauncher.overviewLayer) {
      if (overlayLauncherOpen && overlayLauncherScreen === screen) {
        closeOverlayLauncher();
      } else {
        openLauncher(screen);
      }
    } else {
      var panel = getPanel("launcherPanel", screen);
      if (panel)
        panel.toggle();
    }
  }

  // App the launcher should re-anchor its inline panel on as soon as it has
  // results. Set after a package operation so the outcome shows up where the
  // action was started, whether the launcher stayed open or had to be reopened.
  // LauncherCore consumes this once its results are built.
  property string pendingLauncherAppPanelId: ""

  function openLauncherWithAppPanel(appId) {
    const id = String(appId || "");
    if (id === "")
      return;

    pendingLauncherAppPanelId = id;
    const screen = Settings.data.appLauncher.overviewLayer ? (overlayLauncherScreen || findScreenForPanels()) : findScreenForPanels();
    if (!isLauncherOpen(screen))
      openLauncher(screen);
  }

  // Close overlay launcher
  function closeOverlayLauncher() {
    clearLauncherOwnership();
    if (overlayLauncherOpen) {
      closedImmediately = false;
      overlayLauncherOpen = false;
      overlayLauncherScreen = null;
      didClose();
    }
  }

  // Close overlay launcher immediately (for app launches)
  function closeOverlayLauncherImmediately() {
    clearLauncherOwnership();
    if (overlayLauncherOpen) {
      closedImmediately = true;
      overlayLauncherOpen = false;
      overlayLauncherScreen = null;
      didClose();
    }
  }

  // ==================== Unified Launcher API ====================
  // These methods work for both normal (SmartPanel) and overlay modes

  function isLauncherOpen(screen) {
    screen = resolveDestination("launcher", screen);
    if (Settings.data.appLauncher.overviewLayer) {
      return overlayLauncherOpen && overlayLauncherScreen === screen;
    } else {
      var panel = getPanel("launcherPanel", screen);
      return panel ? panel.isPanelOpen : false;
    }
  }

  function getLauncherSearchText(screen) {
    screen = resolveDestination("launcher", screen);
    if (Settings.data.appLauncher.overviewLayer) {
      return overlayLauncherCore ? overlayLauncherCore.searchText : "";
    } else {
      var panel = getPanel("launcherPanel", screen);
      return panel ? panel.searchText : "";
    }
  }

  function setLauncherSearchText(screen, text) {
    screen = resolveDestination("launcher", screen);
    if (Settings.data.appLauncher.overviewLayer) {
      if (overlayLauncherCore)
        overlayLauncherCore.setSearchText(text);
    } else {
      var panel = getPanel("launcherPanel", screen);
      if (panel)
        panel.setSearchText(text);
    }
  }

  function openLauncherWithSearch(screen, searchText, fromOverview = false) {
    screen = resolveDestination("launcher", screen);
    if (Settings.data.appLauncher.overviewLayer) {
      // Install the query when the core is constructed, not in a late callback
      // that can overwrite characters already typed by the user.
      pendingLauncherSearch = searchText;
      openLauncher(screen, fromOverview);
      if (overlayLauncherCore) {
        overlayLauncherCore.setSearchText(searchText);
        pendingLauncherSearch = null;
      } else {
        pendingLauncherSearch = searchText;
      }
    } else {
      openLauncher(screen, fromOverview);
      var panel = getPanel("launcherPanel", screen);
      if (panel) panel.setSearchText(searchText);
    }
  }

  function openLauncherFromOverview(screen, searchText) {
    if (!CompositorService.overviewActive || !Settings.data.umbriel.typeToLaunch) return;
    launcherOpenedFromOverview = true;
    overviewLauncherScreen = resolveDestination("launcher", screen);
    openLauncherWithSearch(overviewLauncherScreen, searchText, true);
  }

  function closeLauncher(screen) {
    screen = resolveDestination("launcher", screen);
    if (Settings.data.appLauncher.overviewLayer) {
      closeOverlayLauncher();
    } else {
      var panel = getPanel("launcherPanel", screen);
      if (panel)
        panel.close();
    }
  }

  // Close any open panel (for general use)
  function closePanel() {
    if (overlayLauncherOpen) {
      closeOverlayLauncher();
    } else if (openedPanel && openedPanel.close) {
      openedPanel.close();
    }
  }

  function closedPanel(panel) {
    if (panel === overviewLauncherPanel) clearLauncherOwnership();
    if (openedPanel && openedPanel === panel) {
      openedPanel = null;
      assignToSlot(0, null);
    }

    if (closingPanel && closingPanel === panel) {
      closingPanel = null;
      assignToSlot(1, null);
    }

    // Reset keyboard init state — unless a modal is up, in which case the
    // keyboard grab belongs to it and a panel closing underneath must not
    // cut its focus window short.
    if (!modalOpen) {
      isInitializingKeyboard = false;
      keyboardInitTimer.stop();
    }

    // emit signal
    didClose();
  }

  Connections {
    target: CompositorService
    function onOverviewActiveChanged() {
      if (CompositorService.overviewActive) {
        // Entry transition only: panels opened by Overview remain permitted.
        root.closePanel();
        if (root.modalPanel) root.modalPanel.close();
        for (const screen of Quickshell.screens) root.closeContextMenu(screen);
        WindowSwitcherService.close();
      } else if (root.launcherOpenedFromOverview) {
        const screen = root.overviewLauncherScreen;
        root.closeLauncher(screen);
        root.clearLauncherOwnership();
      }
    }
  }
}
