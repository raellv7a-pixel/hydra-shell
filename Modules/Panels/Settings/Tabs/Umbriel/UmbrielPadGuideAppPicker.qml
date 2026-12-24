pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Widgets

// Visible application chooser for associating future windows with a pad.
// Keeps the list in place so several applications can be added in a row.
ColumnLayout {
  id: root

  property var linkedIds: []
  property var openWindows: []
  property var labelFor: null
  property string query: ""
  property int limit: 6
  property int windowLimit: 4
  property bool windowsOpen: false

  signal picked(string appId, string desktopId, string label)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  readonly property var linked: Array.isArray(root.linkedIds) ? root.linkedIds : []
  readonly property var applications: {
    const source = (typeof DesktopEntries !== "undefined" && DesktopEntries.applications && DesktopEntries.applications.values)
                   ? DesktopEntries.applications.values : [];
    const rows = [];
    const seen = {};
    for (let i = 0; i < source.length; i++) {
      const app = source[i];
      if (!app || !app.id || app.hidden || app.noDisplay)
        continue;
      const desktopId = String(app.id || "");
      const wmClass = String(app.startupWMClass || app.startupWmClass || "");
      const appId = wmClass || desktopId.replace(/\.desktop$/i, "");
      if (!appId || seen[appId])
        continue;
      if (root.linked.indexOf(appId) !== -1)
        continue;
      seen[appId] = true;
      const name = String(app.name || desktopId);
      const generic = String(app.genericName || "");
      rows.push({
        "appId": appId,
        "desktopId": desktopId,
        "label": name,
        "search": (name + " " + desktopId + " " + wmClass + " " + generic).toLowerCase()
      });
    }
    rows.sort((a, b) => a.label.localeCompare(b.label));
    return rows;
  }
  readonly property var filteredApps: {
    const text = root.query.trim().toLowerCase();
    if (!text)
      return root.applications;
    return root.applications.filter(app => app.search.includes(text));
  }
  readonly property var visibleApps: root.filteredApps.slice(0, root.limit)

  readonly property var windowCandidates: {
    const source = Array.isArray(root.openWindows) ? root.openWindows : [];
    const rows = [];
    for (let i = 0; i < source.length; i++) {
      const win = source[i];
      if (!win || !win.id)
        continue;
      const appId = String(win.appId || "");
      if (!appId || root.linked.indexOf(appId) !== -1)
        continue;
      const appName = root.appNameFor(appId);
      const title = String(win.title || "");
      const display = title !== "" && title !== appName ? title + " · " + appName : appName;
      rows.push({
        "windowId": String(win.id),
        "appId": appId,
        "appName": appName,
        "title": display,
        "isActive": win.isActive === true,
        "search": (display + " " + appId).toLowerCase()
      });
    }
    return rows;
  }
  readonly property var filteredWindows: {
    const text = root.query.trim().toLowerCase();
    if (!text)
      return root.windowCandidates;
    return root.windowCandidates.filter(win => win.search.includes(text));
  }
  readonly property var visibleWindows: root.filteredWindows.slice(0, root.windowLimit)

  function appNameFor(appId) {
    const id = String(appId || "");
    if (!id)
      return I18n.tr("studioPadGuide.picker-unknown-app");
    if (typeof root.labelFor === "function") {
      const label = root.labelFor(id);
      if (label)
        return String(label);
    }
    return id;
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

  function chooseApp(app) {
    if (!app || !app.appId)
      return;
    root.picked(String(app.appId), String(app.desktopId || ""), String(app.label || app.appId));
  }

  function chooseWindow(win) {
    if (!win || !win.appId)
      return;
    root.picked(String(win.appId), root.resolveDesktopId(win.appId), String(win.appName || win.appId));
  }

  function windowText(win) {
    return win.title + (win.isActive ? " · " + I18n.tr("studioPadGuide.picker-current") : "");
  }

  UmbrielSearchField {
    id: search
    Layout.fillWidth: true
    label: ""
    placeholderText: I18n.tr("studioPadGuide.apps-picker-search")
    onTextChanged: {
      root.query = text;
      root.limit = 6;
      root.windowLimit = 4;
    }
  }

  NText {
    visible: root.visibleApps.length === 0
    Layout.fillWidth: true
    text: root.query.trim() !== ""
          ? I18n.tr("studioPadGuide.apps-picker-empty")
          : (root.linked.length > 0 ? I18n.tr("studioPadGuide.apps-picker-all-linked") : I18n.tr("studioPadGuide.apps-picker-no-apps"))
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    model: root.visibleApps

    delegate: NButton {
      required property var modelData
      Layout.fillWidth: true
      horizontalAlignment: Qt.AlignLeft
      backgroundColor: HydraColor.mSurfaceContainerHighest
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      text: String(modelData.label || modelData.desktopId)
      tooltipText: String(modelData.desktopId || "")
      onClicked: root.chooseApp(modelData)
    }
  }

  NButton {
    Layout.alignment: Qt.AlignLeft
    visible: root.filteredApps.length > root.visibleApps.length
    text: I18n.tr("studioPadGuide.apps-picker-more", {
                    "count": String(root.filteredApps.length - root.visibleApps.length)
                  })
    backgroundColor: HydraColor.mSurfaceContainerHigh
    textColor: HydraColor.mOnSurfaceVariant
    hoverColor: HydraColor.mSurfaceContainerHighest
    textHoverColor: HydraColor.mOnSurface
    onClicked: root.limit += 6
  }

  NButton {
    Layout.alignment: Qt.AlignLeft
    visible: root.windowCandidates.length > 0
    text: root.windowsOpen ? I18n.tr("studioPadGuide.apps-picker-window-hide") : I18n.tr("studioPadGuide.apps-picker-window-toggle")
    icon: "app-window"
    backgroundColor: HydraColor.mSurfaceContainerHigh
    textColor: HydraColor.mOnSurfaceVariant
    hoverColor: HydraColor.mSurfaceContainerHighest
    textHoverColor: HydraColor.mOnSurface
    onClicked: {
      root.windowsOpen = !root.windowsOpen;
      root.windowLimit = 4;
    }
  }

  NText {
    visible: root.windowsOpen && root.windowCandidates.length > 0 && root.visibleWindows.length === 0
    Layout.fillWidth: true
    text: I18n.tr("studioPadGuide.apps-picker-window-empty")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    model: root.windowsOpen ? root.visibleWindows : []

    delegate: NButton {
      required property var modelData
      Layout.fillWidth: true
      horizontalAlignment: Qt.AlignLeft
      backgroundColor: HydraColor.mSurfaceContainerHighest
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      text: root.windowText(modelData)
      tooltipText: String(modelData.appId || "")
      onClicked: root.chooseWindow(modelData)
    }
  }

  NButton {
    Layout.alignment: Qt.AlignLeft
    visible: root.windowsOpen && root.filteredWindows.length > root.visibleWindows.length
    text: I18n.tr("studioPadGuide.apps-picker-more", {
                    "count": String(root.filteredWindows.length - root.visibleWindows.length)
                  })
    backgroundColor: HydraColor.mSurfaceContainerHigh
    textColor: HydraColor.mOnSurfaceVariant
    hoverColor: HydraColor.mSurfaceContainerHighest
    textHoverColor: HydraColor.mOnSurface
    onClicked: root.windowLimit += 4
  }
}
