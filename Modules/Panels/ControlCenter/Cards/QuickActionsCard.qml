import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.Commons
import qs.Widgets
import qs.Services.Media
import qs.Services.Networking
import qs.Services.Power
import qs.Services.System
import qs.Services.UI
DashboardCard {
  id: quickActionsCard
  styleKey: "quickActions"
  styleRoot: true
  clip: true

  readonly property string currentPage: panelRoot.quickActionsPage
  property int toolsTabIndex: 0
  readonly property var screenToolkitMain: ScreenToolkitService.mainInstance

  readonly property var toolItems: [
    {
      labelText: panelRoot.tr("toolColorPicker"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "color-picker",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("colorPicker");
      }
    },
    {
      labelText: panelRoot.tr("toolPalette"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "palette",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("palette");
      }
    },
    {
      labelText: panelRoot.tr("toolOcr"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "scan",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("ocr");
      }
    },
    {
      labelText: panelRoot.tr("toolQr"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "qrcode",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("qr");
      }
    },
    {
      labelText: panelRoot.tr("toolLens"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "world-search",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("lens");
      }
    },
    {
      labelText: panelRoot.tr("toolAnnotate"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "brush",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("annotateFullscreen");
      }
    },
    {
      labelText: panelRoot.tr("toolMeasure"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "ruler",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("measure");
      }
    },
    {
      labelText: panelRoot.tr("toolPin"),
      detailText: panelRoot.tr("openPanel"),
      iconName: "pin",
      active: false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("pin");
      }
    },
    {
      labelText: panelRoot.tr("toolMirror"),
      detailText: (quickActionsCard.screenToolkitMain?.mirrorVisible ?? false) ? panelRoot.tr("enabled") : panelRoot.tr("openPanel"),
      iconName: "camera",
      active: quickActionsCard.screenToolkitMain?.mirrorVisible ?? false,
      onTriggered: function () {
        ScreenToolkitService.launchFromDashboard("mirror");
      }
    }
  ]

  readonly property int toolsPerPage: 8
  readonly property int toolsPageCount: Math.max(1, Math.ceil(toolItems.length / toolsPerPage))
  readonly property var quickTabs: [
    {
      "key": "controls",
      "label": panelRoot.tr("controls"),
      "icon": "adjustments-horizontal"
    },
    {
      "key": "screenTools",
      "label": panelRoot.tr("screenToolsTab"),
      "icon": "wand"
    }
  ]
  readonly property var toolsPageLabels: {
    const labels = [];
    for (let i = 0; i < toolsPageCount; i++) {
      labels.push(I18n.tr("panels.dashboard.toolsPageLabel", {
                            "index": String(i + 1)
                          }));
    }
    return labels;
  }
  property int toolsCurrentPage: 0
  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginS

    HeaderRow {
      panelRoot: quickActionsCard.panelRoot
      title: panelRoot.tr("controls")
      visible: quickActionsCard.currentPage === "main"
      subtitle: panelRoot.tr("quick")
    }

    DashboardTabs {
      Layout.preferredHeight: Math.round(28 * panelRoot.panelUnit)
      visible: quickActionsCard.currentPage === "main"
      entries: quickActionsCard.quickTabs
      currentIndex: quickActionsCard.toolsTabIndex
      motionActive: quickActionsCard.motionActive
      onActivated: index => quickActionsCard.toolsTabIndex = index
    }

    GridLayout {
      Layout.fillWidth: true
      visible: quickActionsCard.currentPage === "main" && quickActionsCard.toolsTabIndex === 0
      columns: 2
      columnSpacing: Style.marginS
      rowSpacing: Style.marginS

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        checkable: true
        labelText: panelRoot.tr("network")
        detailText: NetworkService.wifiConnected ? (NetworkService.activeWifiDetails.connectionName || NetworkService.activeWifiIf || panelRoot.tr("openPanel")) : panelRoot.tr("openPanel")
        secondaryIcon: "settings"
        secondaryTooltip: panelRoot.tr("networkDetails")
        iconName: NetworkService.wifiEnabled ? "wifi" : "wifi-off"
        active: NetworkService.wifiEnabled
        onTriggered: NetworkService.setWifiEnabled(!NetworkService.wifiEnabled)
        onSecondaryTriggered: panelRoot.quickActionsPage = "network"
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        checkable: true
        labelText: panelRoot.tr("bluetooth")
        detailText: panelRoot.bluetoothDetailText()
        secondaryIcon: "settings"
        secondaryTooltip: panelRoot.tr("bluetoothDetails")
        hoverTooltip: panelRoot.bluetoothTooltipRows()
        iconName: !BluetoothService.enabled ? "bluetooth-off" : ((BluetoothService.connectedDevices && BluetoothService.connectedDevices.length > 0) ? "bluetooth-connected" : "bluetooth")
        active: BluetoothService.enabled
        onTriggered: BluetoothService.setBluetoothEnabled(!BluetoothService.enabled)
        onSecondaryTriggered: panelRoot.quickActionsPage = "bluetooth"
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        checkable: true
        labelText: I18n.tr("common.night-light")
        detailText: !ProgramCheckerService.wlsunsetAvailable ? panelRoot.tr("disabled") : (Settings.data.nightLight.enabled ? panelRoot.tr("enabled") : panelRoot.tr("disabled"))
        iconName: Settings.data.nightLight.enabled ? "nightlight-on" : "nightlight-off"
        active: ProgramCheckerService.wlsunsetAvailable && Settings.data.nightLight.enabled
        enabled: ProgramCheckerService.wlsunsetAvailable
        onTriggered: {
          Settings.data.nightLight.enabled = !Settings.data.nightLight.enabled;
          Settings.data.nightLight.forced = Settings.data.nightLight.enabled;
        }
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        checkable: true
        labelText: panelRoot.tr("microphone")
        detailText: Math.round(AudioService.inputVolume * 100) + "%"
        secondaryIcon: "adjustments-horizontal"
        secondaryTooltip: panelRoot.tr("audioDetails")
        iconName: AudioService.inputMuted ? "microphone-off" : "microphone"
        active: !AudioService.inputMuted
        onTriggered: AudioService.setInputMuted(!AudioService.inputMuted)
        onSecondaryTriggered: panelRoot.activeDetailView = "audio"
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        checkable: true
        labelText: panelRoot.tr("game")
        detailText: PowerProfileService.available ? PowerProfileService.getName() : panelRoot.tr("disabled")
        secondaryIcon: PowerProfileService.available ? PowerProfileService.getIcon() : "battery-off"
        secondaryTooltip: panelRoot.tr("cyclePowerProfile")
        iconName: "device-gamepad-2"
        active: PowerProfileService.hydraPerformanceMode
        onTriggered: PowerProfileService.toggleHydraPerformance()
        onSecondaryTriggered: PowerProfileService.cycleProfile()
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        checkable: true
        labelText: panelRoot.tr("awake")
        detailText: IdleInhibitorService.isInhibited ? panelRoot.tr("enabled") : panelRoot.tr("disabled")
        secondaryIcon: "power"
        secondaryTooltip: panelRoot.tr("sessionMenu")
        iconName: "moon"
        active: IdleInhibitorService.isInhibited
        onTriggered: IdleInhibitorService.manualToggle()
        onSecondaryTriggered: panelRoot.toggleNativePanel("sessionMenuPanel")
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        labelText: panelRoot.tr("settings")
        detailText: panelRoot.tr("openPanel")
        iconName: "settings"
        secondaryIcon: "adjustments-horizontal"
        secondaryTooltip: panelRoot.tr("dashboardSettings")
        onTriggered: panelRoot.openShellSettings()
        onSecondaryTriggered: panelRoot.openDashboardSettings()
      }

      ActionTile {
        panelRoot: quickActionsCard.panelRoot
        labelText: panelRoot.tr("wallpapers")
        detailText: panelRoot.tr("openPanel")
        iconName: "wallpaper-selector"
        secondaryIcon: Settings.data.colorSchemes.darkMode ? "sun" : "moon"
        secondaryTooltip: Settings.data.colorSchemes.darkMode ? panelRoot.tr("switchToLightMode") : panelRoot.tr("switchToDarkMode")
        onTriggered: panelRoot.openWallpaperSelector()
        onSecondaryTriggered: Settings.data.colorSchemes.darkMode = !Settings.data.colorSchemes.darkMode
      }
    }

    BluetoothQuickDetails {
      visible: quickActionsCard.currentPage === "bluetooth"
      Layout.fillWidth: true
      Layout.fillHeight: true
      panelRoot: quickActionsCard.panelRoot
      onBack: panelRoot.quickActionsPage = "main"
    }

    NetworkQuickDetails {
      visible: quickActionsCard.currentPage === "network"
      Layout.fillWidth: true
      Layout.fillHeight: true
      panelRoot: quickActionsCard.panelRoot
      onBack: panelRoot.quickActionsPage = "main"
    }

    Item {
      id: toolsContainer
      Layout.fillWidth: true
      Layout.fillHeight: true
      visible: quickActionsCard.currentPage === "main" && quickActionsCard.toolsTabIndex === 1
      clip: true

      SwipeView {
        id: toolsSwipe
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: toolsDots.visible ? toolsDots.top : parent.bottom
        anchors.bottomMargin: toolsDots.visible ? Math.round(4 * quickActionsCard.panelRoot.panelUnit) : 0
        clip: true
        currentIndex: quickActionsCard.toolsCurrentPage
        onCurrentIndexChanged: quickActionsCard.toolsCurrentPage = currentIndex

        Repeater {
          model: quickActionsCard.toolsPageCount

          Item {
            id: pageWrapper
            required property int index

            GridLayout {
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              columns: 2
              columnSpacing: Style.marginS
              rowSpacing: Math.round(4 * quickActionsCard.panelRoot.panelUnit)

              Repeater {
                model: {
                  const start = pageWrapper.index * quickActionsCard.toolsPerPage;
                  return quickActionsCard.toolItems.slice(start, start + quickActionsCard.toolsPerPage);
                }

                ActionTile {
                  required property var modelData
                  panelRoot: quickActionsCard.panelRoot
                  Layout.fillWidth: true
                  Layout.preferredHeight: Math.round(62 * panelRoot.panelUnit)
                  labelText: modelData.labelText
                  detailText: modelData.detailText
                  iconName: modelData.iconName
                  active: modelData.active
                  onTriggered: modelData.onTriggered()
                }
              }

              // Placeholder keeps 50% width per column if page has an odd number of items
              Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.round(62 * quickActionsCard.panelRoot.panelUnit)
                visible: {
                  const start = pageWrapper.index * quickActionsCard.toolsPerPage;
                  const countOnPage = Math.min(quickActionsCard.toolsPerPage, quickActionsCard.toolItems.length - start);
                  return countOnPage % 2 !== 0;
                }
              }
            }
          }
        }
      }

      WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        enabled: quickActionsCard.toolsPageCount > 1
        onWheel: event => {
                   if (event.angleDelta.y < 0 || event.angleDelta.x < 0) {
                     toolsSwipe.currentIndex = Math.min(quickActionsCard.toolsPageCount - 1, toolsSwipe.currentIndex + 1);
                   } else if (event.angleDelta.y > 0 || event.angleDelta.x > 0) {
                     toolsSwipe.currentIndex = Math.max(0, toolsSwipe.currentIndex - 1);
                   }
                   event.accepted = true;
                 }
      }

      PageDots {
        id: toolsDots
        panelRoot: quickActionsCard.panelRoot
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        count: quickActionsCard.toolsPageCount
        currentIndex: quickActionsCard.toolsCurrentPage
        labels: quickActionsCard.toolsPageLabels
        onSelected: index => quickActionsCard.toolsCurrentPage = index
      }
    }
  }
}
