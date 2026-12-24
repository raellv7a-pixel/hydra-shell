pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Services.Location
import qs.Services.UI
import qs.Services.Compositor
import qs.Services.Hardware
import qs.Widgets
import "../Umbriel"

NSettingsGroupPage {
  id: root
  pageKey: "display"

  // Time dropdown options (00:00 .. 23:30)
  ListModel {
    id: timeOptions
  }

  function populateTimeOptions() {
    for (var h = 0; h < 24; h++) {
      for (var m = 0; m < 60; m += 30) {
        var hh = ("0" + h).slice(-2);
        var mm = ("0" + m).slice(-2);
        var key = hh + ":" + mm;
        timeOptions.append({
                             "key": key,
                             "name": key
                           });
      }
    }
  }

  DisplayProfileStore {
    id: profileStore
  }

  function restoreSharedSelection() {
    if (!profileStore.loaded)
      return;
    const outputs = MonitorService.draftOutputs || [];
    if (outputs.length === 0)
      return;
    const names = [];
    for (let i = 0; i < outputs.length; ++i)
      names.push(String(outputs[i].outputId || outputs[i].name || ""));
    const saved = profileStore.lastSelectedOutput || "";
    const current = MonitorService.selectedOutputId || "";
    if (saved !== "" && names.indexOf(saved) !== -1) {
      if (current !== saved)
        MonitorService.selectOutput(saved);
      return;
    }
    if (current !== "" && names.indexOf(current) !== -1)
      return;
    const primary = MonitorService.primaryOutputId || "";
    const target = names.indexOf(primary) !== -1 ? primary : names[0];
    if (target && current !== target)
      MonitorService.selectOutput(target);
  }

  Connections {
    target: MonitorService
    function onSelectedOutputIdChanged() {
      const id = MonitorService.selectedOutputId || "";
      if (id !== "")
        profileStore.setLastSelectedOutput(id);
    }
    function onDraftOutputsChanged() {
      Qt.callLater(root.restoreSharedSelection);
    }
  }

  Connections {
    target: profileStore
    function onLoadedChanged() {
      Qt.callLater(root.restoreSharedSelection);
    }
  }

  Component.onCompleted: {
    Qt.callLater(populateTimeOptions);
    Qt.callLater(root.restoreSharedSelection);
  }

  // Check for wlsunset availability when enabling Night Light
  Process {
    id: wlsunsetCheck
    command: ["sh", "-c", "command -v wlsunset"]
    running: false

    onExited: function (exitCode) {
      if (exitCode === 0) {
        Settings.data.nightLight.enabled = true;
        NightLightService.apply();
        ToastService.showNotice(I18n.tr("common.night-light"), I18n.tr("common.enabled"), "nightlight-on");
      } else {
        Settings.data.nightLight.enabled = false;
        ToastService.showWarning(I18n.tr("common.night-light"), I18n.tr("toast.night-light.not-installed"));
      }
    }

    stdout: StdioCollector {}
    stderr: StdioCollector {}
  }

  groups: [
    { key: "overview", labelKey: "panels.display.overview-title", icon: "device-desktop", content: overviewContent, available: CompositorService.isUmbriel },
    { key: "layout", labelKey: "panels.display.monitor-layout-group", icon: "layout-grid", content: monitorLayoutContent, available: CompositorService.isUmbriel },
    { key: "profiles", labelKey: "panels.display.profiles-title", icon: "bookmark", content: profilesContent, available: CompositorService.isUmbriel },
    { key: "studio", labelKey: "panels.umbriel.output-studio.tab-label", icon: "adjustments-horizontal", content: umbrielOutputContent, available: CompositorService.isUmbriel },
    { key: "routing", labelKey: "panels.display.routing-title", icon: "route", content: routingContent },
    { key: "brightness", labelKey: "common.brightness", icon: "sun", content: brightnessContent },
    { key: "night-light", labelKey: "common.night-light", icon: "moon-stars", content: nightLightContent }
  ]

  Component {
    id: overviewContent
    DisplayOverview {
      store: profileStore
      onOpenLayoutRequested: root.selectGroup("layout")
      onOpenStudioRequested: root.selectGroup("studio")
    }
  }
  Component {
    id: profilesContent
    DisplayProfiles {
      store: profileStore
      onOpenLayoutRequested: root.selectGroup("layout")
    }
  }
  Component { id: brightnessContent; BrightnessSubTab {} }
  Component {
    id: nightLightContent
    NightLightSubTab {
      timeOptions: timeOptions
      onCheckWlsunset: wlsunsetCheck.running = true
    }
  }
  Component {
    id: monitorLayoutContent
    MonitorLayoutSubTab {
      id: arrangement
      Binding {
        target: root
        property: "footer"
        value: arrangement.stickyVisible ? arrangement.actions : null
      }
    }
  }
  Component { id: umbrielOutputContent; UmbrielOutputPage {} }
  Component { id: routingContent; ShellRoutingSubTab {} }
}
