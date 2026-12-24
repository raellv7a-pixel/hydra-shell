import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Services.UI
import qs.Widgets

Variants {
  model: {
    // Empty selection shows on all screens; an all-unplugged selection falls back too.
    const screens = Quickshell.screens.filter(screen => PanelService.visibleOnMonitors("notifications", screen.name));
    return screens.length === 0 ? Quickshell.screens : screens;
  }

  delegate: ToastScreen {
    required property ShellScreen modelData
    screen: modelData
  }
}
