pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

// Explicit target choice before creating a window rule. Choosing an open
// window, installed app, typed app ID or the explicit general option emits
// `chosen`; cancelling closes without touching the Studio draft.
Rectangle {
  id: root

  property var recentTargets: []
  property string mode: "windows"
  property string query: ""
  property string manualId: ""
  property var openWindows: []
  property int windowLimit: 5
  property int appLimit: 6

  signal chosen(var target)
  signal cancelled()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: chooserContent.implicitHeight + Style.marginM * 2
  radius: Luminous.radius
  color: HydraColor.mSurfaceContainerLow

  readonly property var applications: (typeof DesktopEntries !== "undefined" ? DesktopEntries.applications.values : []) || []
  readonly property var modes: [{
    "key": "windows",
    "labelKey": "studioRules.rules-choose-mode-windows",
    "icon": "window"
  }, {
    "key": "apps",
    "labelKey": "studioRules.rules-choose-mode-apps",
    "icon": "apps"
  }, {
    "key": "manual",
    "labelKey": "studioRules.rules-choose-mode-manual",
    "icon": "id"
  }, {
    "key": "any",
    "labelKey": "studioRules.rules-choose-mode-any",
    "icon": "layout"
  }]

  readonly property var filteredWindows: {
    const q = root.query.trim().toLowerCase();
    const rows = [];
    for (const win of root.openWindows) {
      if (!win)
        continue;
      const title = String(win.title || "");
      const appName = root.appLabelFor(win.appId);
      if (q && !(title + " " + appName + " " + String(win.appId || "")).toLowerCase().includes(q))
        continue;
      rows.push(win);
    }
    return rows;
  }
  readonly property var visibleWindows: root.filteredWindows.slice(0, root.windowLimit)
  readonly property var filteredApps: {
    const q = root.query.trim().toLowerCase();
    const rows = [];
    for (const app of root.applications) {
      if (!app || !app.id || app.hidden || app.noDisplay)
        continue;
      const name = String(app.name || "");
      const wmClass = String(app.startupWMClass || app.startupWmClass || "");
      const generic = String(app.genericName || "");
      const comment = String(app.comment || "");
      if (q && !(name + " " + app.id + " " + wmClass + " " + generic + " " + comment).toLowerCase().includes(q))
        continue;
      rows.push(app);
    }
    return rows;
  }
  readonly property var visibleApps: root.filteredApps.slice(0, root.appLimit)
  readonly property var visibleRecent: {
    const q = root.query.trim().toLowerCase();
    const rows = [];
    for (const item of (root.recentTargets || [])) {
      if (!item || item.kind !== "app" || !item.appId)
        continue;
      if (q && !(String(item.label || "") + " " + String(item.appId)).toLowerCase().includes(q))
        continue;
      rows.push(item);
    }
    return rows.slice(0, 3);
  }

  onModeChanged: {
    if (root.mode !== "manual")
      root.manualId = "";
    root.windowLimit = 5;
    root.appLimit = 6;
  }

  Component.onCompleted: {
    root.reloadWindows();
    if (root.openWindows.length === 0 && root.mode === "windows")
      root.mode = "apps";
  }

  Connections {
    target: CompositorService
    function onWindowListChanged() {
      root.reloadWindows();
    }
  }

  function reloadWindows() {
    const source = CompositorService.getWindowList() || [];
    const rows = [];
    for (const win of source) {
      if (!win)
        continue;
      rows.push({
        "id": String(win.id || ""),
        "title": String(win.title || ""),
        "appId": String(win.appId || ""),
        "isActive": win.isActive === true,
        "floating": win.floating === true
      });
    }
    root.openWindows = rows;
  }

  function appLabelFor(appId) {
    const id = String(appId || "");
    if (!id)
      return I18n.tr("studioRules.target-unknown-app");
    try {
      if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup) {
        const entry = DesktopEntries.heuristicLookup(id);
        if (entry && entry.name)
          return String(entry.name);
      }
    } catch (error) {}
    return CompositorService.getCleanAppName(id, "") || id;
  }

  function resolveDesktopId(appId) {
    const id = String(appId || "");
    if (!id)
      return "";
    try {
      if (typeof DesktopEntries !== "undefined") {
        if (DesktopEntries.heuristicLookup) {
          const entry = DesktopEntries.heuristicLookup(id);
          if (entry && entry.id)
            return String(entry.id);
        }
        if (DesktopEntries.byId) {
          const direct = DesktopEntries.byId(id);
          if (direct && direct.id)
            return String(direct.id);
          const suffixed = DesktopEntries.byId(id + ".desktop");
          if (suffixed && suffixed.id)
            return String(suffixed.id);
        }
      }
    } catch (error) {}
    return "";
  }

  function windowTitle(win) {
    const appName = root.appLabelFor(win.appId);
    const title = String(win.title || "");
    return title && title !== appName ? title + " · " + appName : appName;
  }

  function appIdentifier(app) {
    if (!app)
      return "";
    let wmClass = "";
    try {
      wmClass = String(app.startupWMClass || app.startupWmClass || "");
    } catch (error) {}
    const desktopId = String(app.id || "");
    return wmClass || desktopId.replace(/\.desktop$/i, "");
  }

  function chooseWindow(win) {
    const appId = String(win.appId || "");
    if (!appId)
      return;
    const label = root.appLabelFor(appId);
    root.chosen({
      "kind": "app",
      "appId": appId,
      "desktopId": root.resolveDesktopId(appId),
      "label": label !== I18n.tr("studioRules.target-unknown-app") ? label : (String(win.title || "") || appId),
      "iconName": "",
      "source": "window"
    });
  }

  function chooseApp(app) {
    const appId = root.appIdentifier(app);
    if (!appId)
      return;
    root.chosen({
      "kind": "app",
      "appId": appId,
      "desktopId": String(app.id || ""),
      "label": String(app.name || appId),
      "iconName": String(app.icon || ""),
      "source": "app"
    });
  }

  function chooseRecent(item) {
    root.chosen({
      "kind": "app",
      "appId": String(item.appId || ""),
      "desktopId": String(item.desktopId || ""),
      "label": String(item.label || item.appId || ""),
      "iconName": String(item.iconName || ""),
      "source": "recent"
    });
  }

  function chooseManual() {
    const id = root.manualId.trim();
    if (!id)
      return;
    root.chosen({
      "kind": "app",
      "appId": id,
      "desktopId": root.resolveDesktopId(id),
      "label": id,
      "iconName": "",
      "source": "manual"
    });
  }

  ColumnLayout {
    id: chooserContent
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      Rectangle {
        Layout.preferredWidth: Math.round(32 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        Layout.alignment: Qt.AlignTop
        radius: Luminous.radius
        color: HydraColor.mSurfaceContainerHigh
        Accessible.ignored: true

        NIcon {
          anchors.centerIn: parent
          icon: "target"
          pointSize: Style.fontSizeM
          color: Luminous.accent
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.rules-choose-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.rules-choose-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NIconButton {
        Layout.alignment: Qt.AlignTop
        icon: "x"
        tooltipText: I18n.tr("studioRules.rules-choose-cancel")
        onClicked: root.cancelled()
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

      Repeater {
        model: root.modes

        delegate: NButton {
          id: modeButton
          required property var modelData

          fontSize: Style.fontSizeS
          fontWeight: Style.fontWeightMedium
          icon: modeButton.modelData.icon
          text: I18n.tr(modeButton.modelData.labelKey)
          backgroundColor: root.mode === modeButton.modelData.key ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
          textColor: root.mode === modeButton.modelData.key ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
          hoverColor: root.mode === modeButton.modelData.key ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest
          textHoverColor: root.mode === modeButton.modelData.key ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
          Accessible.checkable: true
          Accessible.checked: root.mode === modeButton.modelData.key
          onClicked: root.mode = modeButton.modelData.key
        }
      }
    }

    UmbrielSearchField {
      Layout.fillWidth: true
      visible: root.mode !== "manual" && root.mode !== "any"
      label: I18n.tr("studioRules.target-search-label")
      placeholderText: I18n.tr("studioRules.rules-choose-search-placeholder")
      text: root.query
      onTextChanged: {
        root.query = text;
        root.windowLimit = 5;
        root.appLimit = 6;
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.mode !== "manual" && root.mode !== "any" && root.visibleRecent.length > 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.rules-choose-recent")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurfaceVariant
      }

      Repeater {
        model: root.visibleRecent

        delegate: UmbrielRuleTargetOption {
          id: recentRow
          required property var modelData

          label: String(recentRow.modelData.label || recentRow.modelData.appId)
          description: String(recentRow.modelData.appId)
          appId: String(recentRow.modelData.appId)
          iconName: String(recentRow.modelData.iconName || "")
          onActivated: root.chooseRecent(recentRow.modelData)
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.mode === "windows"
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        visible: root.visibleWindows.length === 0
        text: root.query.trim() !== "" ? I18n.tr("studioRules.target-windows-empty-search") : I18n.tr("studioRules.rules-choose-windows-none")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.visibleWindows

        delegate: UmbrielRuleTargetOption {
          id: windowRow
          required property var modelData

          label: root.windowTitle(windowRow.modelData)
          description: String(windowRow.modelData.appId || "")
          appId: String(windowRow.modelData.appId || "")
          badge: windowRow.modelData.isActive ? I18n.tr("studioRules.target-current-window") : ""
          tooltip: root.windowTitle(windowRow.modelData)
          onActivated: root.chooseWindow(windowRow.modelData)
        }
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        visible: root.filteredWindows.length > root.visibleWindows.length
        fontSize: Style.fontSizeS
        text: I18n.tr("studioRules.picker-show-more-windows", {
                        "count": root.filteredWindows.length - root.visibleWindows.length
                      })
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.windowLimit += 5
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.mode === "apps"
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        visible: root.visibleApps.length === 0
        text: root.query.trim() !== "" ? I18n.tr("studioRules.rules-choose-apps-none") : I18n.tr("studioRules.target-apps-empty")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.visibleApps

        delegate: UmbrielRuleTargetOption {
          id: appRow
          required property var modelData

          label: String(appRow.modelData.name || appRow.modelData.id)
          description: String(appRow.modelData.genericName || appRow.modelData.id || "")
          appId: root.appIdentifier(appRow.modelData)
          iconName: String(appRow.modelData.icon || "")
          tooltip: String(appRow.modelData.comment || appRow.modelData.id || "")
          onActivated: root.chooseApp(appRow.modelData)
        }
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        visible: root.filteredApps.length > root.visibleApps.length
        fontSize: Style.fontSizeS
        text: I18n.tr("studioRules.picker-show-more-apps", {
                        "count": root.filteredApps.length - root.visibleApps.length
                      })
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.appLimit += 6
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.mode === "manual"
      spacing: Style.marginS

      NTextInput {
        Layout.fillWidth: true
        label: I18n.tr("studioRules.rules-choose-manual-label")
        description: I18n.tr("studioRules.rules-choose-manual-description")
        placeholderText: I18n.tr("studioRules.rules-choose-manual-placeholder")
        text: root.manualId
        onTextChanged: root.manualId = text
        onAccepted: root.chooseManual()
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        icon: "check"
        fontSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        text: I18n.tr("studioRules.rules-choose-manual-use")
        enabled: root.manualId.trim() !== ""
        onClicked: root.chooseManual()
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.mode === "any"
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.rules-choose-any-description")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        icon: "check"
        fontSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        text: I18n.tr("studioRules.rules-choose-any-use")
        onClicked: root.chosen({
                               "kind": "any",
                               "appId": "",
                               "desktopId": "",
                               "label": "",
                               "iconName": ""
                             })
      }
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      Item {
        Layout.fillWidth: true
      }

      NButton {
        icon: "x"
        fontSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        outlined: true
        text: I18n.tr("studioRules.rules-choose-cancel")
        onClicked: root.cancelled()
      }
    }
  }
}
