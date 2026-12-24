pragma Singleton

import QtQuick
import Quickshell
import qs.Commons
import qs.Services.UI

Singleton {
  id: root

  // Track if the settings window is open
  property bool isWindowOpen: false

  // Reference to the window (set by SettingsPanelWindow)
  property var settingsWindow: null

  // Last explicit tab requested when opening (-1 means unspecified)
  property int requestedTab: -1

  // Requested subtab when opening (-1 means no specific subtab)
  property int requestedSubTab: -1

  // Requested entry for search navigation
  property var requestedEntry: null

  // Grouped pages retain the active internal tab while page loaders come and go.
  property var settingsGroupActive: ({})

  // Per-tab scroll offsets survive page reloads and are restored on return.
  property var settingsGroupScroll: ({})

  signal windowOpened
  signal windowClosed

  function _resolveSettingsScreen(screen) {
    return PanelService.resolveDestination("settings", screen);
  }

  function _routeSettingsWindow(screen) {
    if (!settingsWindow)
      return;
    const policy = PanelService.routingEntry("settings").policy;
    // Pointer routing keeps an already-open window where the user placed it.
    if (policy === "pointer" && settingsWindow.visible)
      return;
    const target = _resolveSettingsScreen(screen);
    if (target)
      settingsWindow.screen = target;
  }

  function openToEntry(entry, screen) {
    if (Settings.data.ui.settingsPanelMode === "window") {
      requestedEntry = entry;
      if (settingsWindow) {
        _routeSettingsWindow(screen);
        settingsWindow.visible = true;
        isWindowOpen = true;
        windowOpened();
        settingsWindow.navigateToEntry(entry);
      }
    } else {
      if (!screen) {
        Logger.w("SettingsPanelService", "Screen parameter required for panel mode");
        return;
      }
      screen = _resolveSettingsScreen(screen);
      var settingsPanel = PanelService.getPanel("settingsPanel", screen);
      if (settingsPanel)
        settingsPanel.openToEntry(entry);
    }
  }

  // Unified function to open settings to a specific tab and subtab
  // Respects user's settingsPanelMode setting (window vs panel)
  // For panel mode, screen parameter is required
  function openToTab(tab, subTab, screen) {
    const subTabId = subTab !== undefined ? subTab : -1;
    requestedTab = tab !== undefined ? tab : -1;
    requestedSubTab = subTabId;

    if (Settings.data.ui.settingsPanelMode === "window") {
      if (settingsWindow) {
        _routeSettingsWindow(screen);
        settingsWindow.visible = true;
        isWindowOpen = true;
        windowOpened();
        settingsWindow.navigateTo(tab, subTabId);
      }
    } else {
      if (!screen) {
        Logger.w("SettingsPanelService", "Screen parameter required for panel mode");
        return;
      }
      screen = _resolveSettingsScreen(screen);
      var settingsPanel = PanelService.getPanel("settingsPanel", screen);
      if (settingsPanel) {
        settingsPanel.openToTab(tab, subTabId);
      }
    }
  }

  function openWindow(tab, screen) {
    requestedTab = tab !== undefined ? tab : -1;
    requestedSubTab = -1;
    if (settingsWindow) {
      _routeSettingsWindow(screen);
      settingsWindow.visible = true;
      isWindowOpen = true;
      windowOpened();
      settingsWindow.navigateTo(tab, -1);
    }
  }

  function closeWindow() {
    if (settingsWindow) {
      settingsWindow.visible = false;
      isWindowOpen = false;
      windowClosed();
    }
  }

  function toggleWindow(tab) {
    if (isWindowOpen) {
      closeWindow();
    } else {
      openWindow(tab);
    }
  }

  // Unified toggle: opens to tab/subtab if closed, closes if open
  // Respects settingsPanelMode setting
  function toggle(tab, subTab, screen) {
    const subTabId = subTab !== undefined ? subTab : -1;

    if (Settings.data.ui.settingsPanelMode === "window") {
      if (isWindowOpen) {
        closeWindow();
      } else {
        openToTab(tab, subTabId, screen);
      }
    } else {
      if (!screen) {
        Logger.w("SettingsPanelService", "Screen parameter required for panel mode");
        return;
      }
      screen = _resolveSettingsScreen(screen);
      var settingsPanel = PanelService.getPanel("settingsPanel", screen);
      if (settingsPanel?.isPanelOpen) {
        settingsPanel.close();
      } else {
        settingsPanel?.openToTab(tab, subTabId);
      }
    }
  }

  // Unified close for both modes
  function close(screen) {
    if (Settings.data.ui.settingsPanelMode === "window") {
      closeWindow();
    } else {
      if (!screen)
        return;
      screen = _resolveSettingsScreen(screen);
      var settingsPanel = PanelService.getPanel("settingsPanel", screen);
      settingsPanel?.close();
    }
  }
}
