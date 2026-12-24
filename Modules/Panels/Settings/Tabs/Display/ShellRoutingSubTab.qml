pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets

// Screen routing editor. Multi-screen components reuse the existing monitor
// lists (bar, dock, notifications, OSD) plus the desktop-widget allow-list;
// single-screen panels resolve a persistent policy so one panel never duplicates.
ColumnLayout {
  id: root

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginL

  property bool panelsListExpanded: false

  readonly property var screens: Quickshell.screens || []
  readonly property string primaryName: PanelService.primaryScreenName()
  readonly property int tileColumns: root.width >= Math.round(520 * Style.uiScaleRatio) ? 2 : 1

  readonly property var multiComponents: [
    {
      "key": "bar",
      "labelKey": "panels.display.routing-bar-label",
      "descriptionKey": "panels.display.routing-bar-description",
      "icon": "layout-navbar"
    },
    {
      "key": "dock",
      "labelKey": "panels.display.routing-dock-label",
      "descriptionKey": "panels.display.routing-dock-description",
      "icon": "layout-board"
    },
    {
      "key": "widgets",
      "labelKey": "panels.display.routing-widgets-label",
      "descriptionKey": "panels.display.routing-widgets-description",
      "icon": "layout-grid",
      "noteKey": "panels.display.routing-widgets-note"
    },
    {
      "key": "notifications",
      "labelKey": "panels.display.routing-notifications-label",
      "descriptionKey": "panels.display.routing-notifications-description",
      "icon": "bell"
    },
    {
      "key": "osd",
      "labelKey": "panels.display.routing-osd-label",
      "descriptionKey": "panels.display.routing-osd-description",
      "icon": "device-tv"
    }
  ]

  readonly property var singleComponents: [
    {
      "key": "launcher",
      "labelKey": "panels.display.routing-launcher-label",
      "descriptionKey": "panels.display.routing-launcher-description",
      "icon": "rocket"
    },
    {
      "key": "controlCenter",
      "labelKey": "panels.display.routing-control-center-label",
      "descriptionKey": "panels.display.routing-control-center-description",
      "icon": "layout-dashboard"
    },
    {
      "key": "settings",
      "labelKey": "panels.display.routing-settings-label",
      "descriptionKey": "panels.display.routing-settings-description",
      "icon": "settings"
    },
    {
      "key": "panels",
      "labelKey": "panels.display.routing-panels-label",
      "descriptionKey": "panels.display.routing-panels-description",
      "icon": "window"
    }
  ]

  function screenByName(name) {
    for (var i = 0; i < root.screens.length; i++) {
      if (root.screens[i] && root.screens[i].name === name)
        return root.screens[i];
    }
    return null;
  }

  function isScreenConnected(name) {
    return name !== "" && root.screenByName(name) !== null;
  }

  function screenSpecs(name) {
    var screen = root.screenByName(name);
    if (!screen)
      return "";
    var info = CompositorService.displayScales ? CompositorService.displayScales[name] : null;
    var scale = info && info.scale ? Number(info.scale) : (screen.devicePixelRatio ? Number(screen.devicePixelRatio) : 1);
    if (!scale || scale <= 0)
      scale = 1;
    var width = Math.round((screen.width || 0) * scale);
    var height = Math.round((screen.height || 0) * scale);
    var text = I18n.tr("system.monitor-description", {
                         "model": screen.model && screen.model !== "Unknown" ? screen.model : name,
                         "width": width,
                         "height": height,
                         "scale": scale
                       });
    var refresh = info && info.refresh ? Number(info.refresh) : 0;
    if (refresh > 0)
      text += " · " + Math.round(refresh) + " Hz";
    return text;
  }

  function componentLabel(componentKey) {
    for (var i = 0; i < root.multiComponents.length; i++) {
      if (root.multiComponents[i].key === componentKey)
        return I18n.tr(root.multiComponents[i].labelKey);
    }
    for (var j = 0; j < root.singleComponents.length; j++) {
      if (root.singleComponents[j].key === componentKey)
        return I18n.tr(root.singleComponents[j].labelKey);
    }
    return componentKey;
  }

  function componentsForScreen(screenName) {
    var labels = [];
    for (var i = 0; i < root.multiComponents.length; i++) {
      var key = root.multiComponents[i].key;
      if (PanelService.routingComponentEnabled(key) && PanelService.visibleOnMonitors(key, screenName))
        labels.push(root.componentLabel(key));
    }
    for (var j = 0; j < root.singleComponents.length; j++) {
      var singleKey = root.singleComponents[j].key;
      var detailed = PanelService.resolveDestinationDetailed(singleKey, null);
      if (detailed.screen === screenName)
        labels.push(root.componentLabel(singleKey));
    }
    return labels;
  }

  function multiEffectiveText(componentKey) {
    var selection = PanelService.monitorSelection(componentKey);
    if (selection.effective.length === 0)
      return I18n.tr("panels.display.routing-no-screens");
    if (selection.all)
      return I18n.tr("panels.display.routing-effective-all", {
                       "count": selection.effective.length
                     });
    if (selection.fallbackAll)
      return I18n.tr("panels.display.routing-effective-fallback-all", {
                       "count": selection.effective.length
                     });
    return I18n.tr("panels.display.routing-effective-screens", {
                     "screens": selection.effective.join(", ")
                   });
  }

  function singleEffectiveText(componentKey) {
    var detailed = PanelService.resolveDestinationDetailed(componentKey, null);
    if (!detailed.screen)
      return I18n.tr("panels.display.routing-no-screens");
    if (detailed.policy === "primary")
      return I18n.tr("panels.display.routing-effective-primary", {
                       "screen": detailed.screen
                     });
    if (detailed.policy === "output")
      return I18n.tr("panels.display.routing-effective-output", {
                       "screen": detailed.screen
                     });
    return I18n.tr("panels.display.routing-effective-pointer", {
                     "screen": detailed.screen
                   });
  }

  function disconnectedNotes() {
    var notes = [];
    for (var i = 0; i < root.multiComponents.length; i++) {
      var component = root.multiComponents[i];
      var selection = PanelService.monitorSelection(component.key);
      if (selection.disconnected.length === 0)
        continue;
      var label = root.componentLabel(component.key);
      var names = selection.disconnected.join(", ");
      if (selection.fallbackAll) {
        notes.push(I18n.tr("panels.display.routing-multi-all-offline", {
                             "component": label,
                             "screens": names
                           }));
      } else {
        notes.push(I18n.tr("panels.display.routing-multi-partial-offline", {
                             "component": label,
                             "screens": names
                           }));
      }
    }
    for (var j = 0; j < root.singleComponents.length; j++) {
      var single = root.singleComponents[j];
      var detailed = PanelService.resolveDestinationDetailed(single.key, null);
      if (!detailed.fallback)
        continue;
      var singleLabel = root.componentLabel(single.key);
      if (detailed.missing !== "") {
        notes.push(I18n.tr("panels.display.routing-single-offline", {
                             "component": singleLabel,
                             "output": detailed.missing,
                             "fallback": detailed.screen
                           }));
      } else {
        notes.push(I18n.tr("panels.display.routing-single-primary-offline", {
                             "component": singleLabel,
                             "fallback": detailed.screen
                           }));
      }
    }
    return notes;
  }

  function toggleMultiScreen(componentKey, screenName) {
    var selection = PanelService.monitorSelection(componentKey);
    var raw = PanelService.routingMonitors(componentKey);
    var next = raw.slice();
    if (selection.all) {
      PanelService.setRoutingMonitors(componentKey, [screenName]);
      return;
    }
    if (selection.fallbackAll) {
      // Only disconnected names are stored; add this connected screen while preserving them.
      if (next.indexOf(screenName) < 0)
        next.push(screenName);
      PanelService.setRoutingMonitors(componentKey, next);
      return;
    }
    var index = next.indexOf(screenName);
    if (index >= 0)
      next.splice(index, 1);
    else
      next.push(screenName);
    PanelService.setRoutingMonitors(componentKey, next);
  }

  function selectAllScreens(componentKey) {
    PanelService.setRoutingMonitors(componentKey, []);
  }

  function setSinglePolicy(componentKey, policy) {
    var entry = PanelService.routingEntry(componentKey);
    var output = entry.output;
    if (policy === "output" && output === "") {
      var connected = PanelService.connectedScreenNames();
      output = root.primaryName !== "" ? root.primaryName : (connected.length > 0 ? connected[0] : "");
    }
    PanelService.setSingleRouting(componentKey, policy, output);
  }

  function setSingleOutput(componentKey, screenName) {
    PanelService.setSingleRouting(componentKey, "output", screenName);
  }

  function routingIsDefault() {
    for (var i = 0; i < root.multiComponents.length; i++) {
      if (PanelService.routingMonitors(root.multiComponents[i].key).length > 0)
        return false;
    }
    for (var j = 0; j < root.singleComponents.length; j++) {
      var entry = PanelService.routingEntry(root.singleComponents[j].key);
      if (entry.policy !== "pointer" || entry.output !== "")
        return false;
    }
    return true;
  }

  function resetRouting() {
    for (var i = 0; i < root.multiComponents.length; i++)
      PanelService.setRoutingMonitors(root.multiComponents[i].key, []);
    for (var j = 0; j < root.singleComponents.length; j++)
      PanelService.setSingleRouting(root.singleComponents[j].key, "pointer", "");
  }

  // -----------------------------------------------------
  // Live destination summary (read-only preview of effective routing)
  // -----------------------------------------------------
  NSettingsSection {
    title: I18n.tr("panels.display.routing-summary-title")
    icon: "layout-distribute-horizontal"
    description: I18n.tr("panels.display.routing-summary-description")

    NMaterialSurface {
      Layout.fillWidth: true
      implicitHeight: summaryColumn.implicitHeight + Style.margin2L
      color: HydraColor.mSurfaceContainerLow
      radius: Style.iRadiusM

      ColumnLayout {
        id: summaryColumn
        x: Style.marginL
        y: Style.marginL
        width: parent.width - Style.marginL * 2
        spacing: Style.marginM

        NText {
          Layout.fillWidth: true
          visible: root.screens.length === 0
          text: I18n.tr("panels.display.routing-no-screens")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }

        GridLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.screens.length > 0
          columns: root.tileColumns
          columnSpacing: Style.marginM
          rowSpacing: Style.marginM

          Repeater {
            model: root.screens

            delegate: NMaterialSurface {
              id: screenTile
              required property var modelData
              readonly property string screenName: modelData && modelData.name ? String(modelData.name) : ""
              readonly property bool isPrimary: screenTile.screenName !== "" && screenTile.screenName === root.primaryName
              readonly property var labels: root.componentsForScreen(screenTile.screenName)

              Layout.fillWidth: true
              Layout.minimumWidth: 0
              implicitHeight: tileColumn.implicitHeight + Style.marginM * 2
              color: screenTile.isPrimary ? HydraColor.mSurfaceContainerHigh : HydraColor.mSurfaceContainer
              radius: Style.iRadiusS

              ColumnLayout {
                id: tileColumn
                x: Style.marginM
                y: Style.marginM
                width: parent.width - Style.marginM * 2
                spacing: Style.marginXS

                RowLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: Style.marginXS

                  NIcon {
                    icon: "device-desktop"
                    pointSize: Style.fontSizeM
                    color: screenTile.isPrimary ? Luminous.accent : HydraColor.mOnSurfaceVariant
                  }

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: screenTile.screenName || I18n.tr("common.unknown")
                    pointSize: Style.fontSizeM
                    font.weight: Style.fontWeightSemiBold
                    color: HydraColor.mOnSurface
                    elide: Text.ElideRight
                  }

                  Rectangle {
                    visible: screenTile.isPrimary
                    radius: Style.iRadiusS
                    implicitWidth: primaryLabel.implicitWidth + Style.marginS * 2
                    implicitHeight: primaryLabel.implicitHeight + Style.marginXXS * 2
                    color: HydraColor.mPrimaryContainer

                    NText {
                      id: primaryLabel
                      anchors.centerIn: parent
                      text: I18n.tr("panels.display.routing-primary-badge")
                      pointSize: Style.fontSizeXS
                      font.weight: Style.fontWeightSemiBold
                      color: HydraColor.mOnPrimaryContainer
                    }
                  }
                }

                NText {
                  Layout.fillWidth: true
                  text: root.screenSpecs(screenTile.screenName)
                  pointSize: Style.fontSizeXS
                  color: HydraColor.mOnSurfaceVariant
                  wrapMode: Text.WordWrap
                }

                Flow {
                  Layout.fillWidth: true
                  visible: screenTile.labels.length > 0
                  spacing: Style.marginXS

                  Repeater {
                    model: screenTile.labels

                    delegate: Rectangle {
                      required property string modelData
                      radius: Style.iRadiusS
                      implicitWidth: tagText.implicitWidth + Style.marginS * 2
                      implicitHeight: tagText.implicitHeight + Style.marginXXS * 2
                      color: HydraColor.mSurfaceContainerHighest

                      NText {
                        id: tagText
                        anchors.centerIn: parent
                        text: modelData
                        pointSize: Style.fontSizeXS
                        color: HydraColor.mOnSurfaceVariant
                      }
                    }
                  }
                }
              }
            }
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: root.disconnectedNotes().length > 0
          spacing: Style.marginXS

          Repeater {
            model: root.disconnectedNotes()

            delegate: RowLayout {
              required property string modelData
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXS

              NIcon {
                icon: "alert-triangle"
                pointSize: Style.fontSizeS
                color: HydraColor.mError
                Layout.alignment: Qt.AlignTop
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: modelData
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
                wrapMode: Text.WordWrap
              }
            }
          }
        }
      }
    }
  }

  // -----------------------------------------------------
  // Multi-screen components (reuse existing monitor preferences)
  // -----------------------------------------------------
  NSettingsSection {
    title: I18n.tr("panels.display.routing-multi-title")
    icon: "layout-grid"
    description: I18n.tr("panels.display.routing-multi-description")

    Repeater {
      model: root.multiComponents

      delegate: ColumnLayout {
        id: multiRow
        required property var modelData
        readonly property string componentKey: modelData.key
        readonly property var selection: PanelService.monitorSelection(multiRow.componentKey)
        readonly property bool allSelected: multiRow.selection.all || multiRow.selection.fallbackAll

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NIcon {
            icon: multiRow.modelData.icon
            pointSize: Style.fontSizeL
            color: HydraColor.mOnSurfaceVariant
            Layout.alignment: Qt.AlignTop
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: I18n.tr(multiRow.modelData.labelKey)
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              wrapMode: Text.WordWrap
            }

            NText {
              Layout.fillWidth: true
              text: I18n.tr(multiRow.modelData.descriptionKey)
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
            }
          }
        }

        Flow {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXS

          NButton {
            text: I18n.tr("panels.display.routing-all-screens")
            icon: multiRow.allSelected ? "check" : "world"
            backgroundColor: multiRow.allSelected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: multiRow.allSelected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            onClicked: root.selectAllScreens(multiRow.componentKey)
          }

          Repeater {
            model: root.screens

            delegate: NButton {
              id: multiScreenChip
              required property var modelData
              readonly property string screenName: modelData && modelData.name ? String(modelData.name) : ""
              readonly property bool selected: !multiRow.allSelected && multiRow.selection.connected.indexOf(screenName) >= 0

              text: screenName
              icon: selected ? "check" : "device-desktop"
              backgroundColor: selected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
              textColor: selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeS
              buttonRadius: Style.iRadiusM
              onClicked: root.toggleMultiScreen(multiRow.componentKey, screenName)
            }
          }
        }

        NText {
          Layout.fillWidth: true
          text: root.multiEffectiveText(multiRow.componentKey)
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }

        NText {
          Layout.fillWidth: true
          visible: !PanelService.routingComponentEnabled(multiRow.componentKey)
          text: I18n.tr("panels.display.routing-disabled-note")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }

        NText {
          Layout.fillWidth: true
          visible: multiRow.modelData.noteKey !== undefined
          text: multiRow.modelData.noteKey !== undefined ? I18n.tr(multiRow.modelData.noteKey) : ""
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }
      }
    }
  }

  // -----------------------------------------------------
  // Single-screen panels (never duplicated)
  // -----------------------------------------------------
  NSettingsSection {
    title: I18n.tr("panels.display.routing-single-title")
    icon: "window"
    description: I18n.tr("panels.display.routing-single-description")

    Repeater {
      model: root.singleComponents

      delegate: ColumnLayout {
        id: singleRow
        required property var modelData
        readonly property string componentKey: modelData.key
        readonly property var entry: PanelService.routingEntry(singleRow.componentKey)
        readonly property string policy: singleRow.entry.policy
        readonly property string output: singleRow.entry.output

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NIcon {
            icon: singleRow.modelData.icon
            pointSize: Style.fontSizeL
            color: HydraColor.mOnSurfaceVariant
            Layout.alignment: Qt.AlignTop
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            NText {
              Layout.fillWidth: true
              text: I18n.tr(singleRow.modelData.labelKey)
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              wrapMode: Text.WordWrap
            }

            NText {
              Layout.fillWidth: true
              text: I18n.tr(singleRow.modelData.descriptionKey)
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
            }
          }
        }

        Flow {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXS

          NButton {
            text: I18n.tr("panels.display.routing-policy-pointer")
            icon: singleRow.policy === "pointer" ? "check" : "pointer"
            backgroundColor: singleRow.policy === "pointer" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: singleRow.policy === "pointer" ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            onClicked: root.setSinglePolicy(singleRow.componentKey, "pointer")
          }

          NButton {
            text: I18n.tr("panels.display.routing-policy-primary")
            icon: singleRow.policy === "primary" ? "check" : "star"
            backgroundColor: singleRow.policy === "primary" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: singleRow.policy === "primary" ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            onClicked: root.setSinglePolicy(singleRow.componentKey, "primary")
          }

          NButton {
            text: I18n.tr("panels.display.routing-policy-output")
            icon: singleRow.policy === "output" ? "check" : "device-desktop"
            backgroundColor: singleRow.policy === "output" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
            textColor: singleRow.policy === "output" ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
            onClicked: root.setSinglePolicy(singleRow.componentKey, "output")
          }
        }

        Flow {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: singleRow.policy === "output"
          spacing: Style.marginXS

          Repeater {
            model: root.screens

            delegate: NButton {
              required property var modelData
              readonly property string screenName: modelData && modelData.name ? String(modelData.name) : ""
              readonly property bool selected: singleRow.policy === "output" && singleRow.output === screenName

              text: screenName
              icon: selected ? "check" : "device-desktop"
              backgroundColor: selected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
              textColor: selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
              fontSize: Style.fontSizeS
              iconSize: Style.fontSizeS
              buttonRadius: Style.iRadiusM
              onClicked: root.setSingleOutput(singleRow.componentKey, screenName)
            }
          }

          NButton {
            visible: singleRow.policy === "output" && singleRow.output !== "" && !root.isScreenConnected(singleRow.output)
            enabled: false
            text: singleRow.output + " · " + I18n.tr("panels.display.routing-offline")
            icon: "alert-triangle"
            backgroundColor: HydraColor.mSurfaceContainerHigh
            textColor: HydraColor.mOnSurfaceVariant
            fontSize: Style.fontSizeS
            iconSize: Style.fontSizeS
            buttonRadius: Style.iRadiusM
          }
        }

        NText {
          Layout.fillWidth: true
          text: root.singleEffectiveText(singleRow.componentKey)
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }

        NText {
          Layout.fillWidth: true
          visible: singleRow.componentKey === "settings" && Settings.data.ui.settingsPanelMode === "window"
          text: I18n.tr("panels.display.routing-settings-window-note")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }

        NButton {
          visible: singleRow.componentKey === "panels"
          text: root.panelsListExpanded ? I18n.tr("panels.display.routing-panels-hide-list") : I18n.tr("panels.display.routing-panels-show-list")
          icon: root.panelsListExpanded ? "chevron-up" : "chevron-down"
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          fontSize: Style.fontSizeS
          iconSize: Style.fontSizeS
          buttonRadius: Style.iRadiusM
          onClicked: root.panelsListExpanded = !root.panelsListExpanded
        }

        NText {
          Layout.fillWidth: true
          visible: singleRow.componentKey === "panels" && root.panelsListExpanded
          text: I18n.tr("panels.display.routing-panels-list")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
        }
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.topMargin: Style.marginS
    spacing: Style.marginS

    NButton {
      text: I18n.tr("panels.display.routing-reset")
      icon: "refresh"
      outlined: true
      enabled: !root.routingIsDefault()
      fontSize: Style.fontSizeS
      iconSize: Style.fontSizeS
      onClicked: root.resetRouting()
    }
  }
}
