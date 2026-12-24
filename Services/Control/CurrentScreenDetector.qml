import QtQuick
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI

Item {
  function findScreenWithBar() {
    const screens = Quickshell.screens || [];
    const candidates = screens.filter(screen => PanelService.visibleOnMonitors("bar", screen.name));
    return candidates.find(screen => screen.x === 0 && screen.y === 0) || candidates[0] || screens[0] || null;
  }

  // Umbriel workspace focus is authoritative even on an empty workspace.
  function withCurrentScreen(callback, skipBarCheck) {
    let screen = CompositorService.getFocusedScreen() || findScreenWithBar();
    if (!skipBarCheck && !Settings.data.general.allowPanelsOnScreenWithoutBar) {
      if (screen && !PanelService.visibleOnMonitors("bar", screen.name) && !PanelService.isRoutingTargetScreen(screen.name))
        screen = findScreenWithBar();
    }
    callback(screen);
  }
}
