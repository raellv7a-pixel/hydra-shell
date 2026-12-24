pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

// Chooser for an open window or an installed application. Open windows give
// the compositor's real app_id; installed apps fall back to StartupWMClass or
// their desktop id until a matching window has been observed.
ColumnLayout {
  id: root

  property string label: I18n.tr("studioRules.target-label")
  property string description: I18n.tr("studioRules.target-description")
  property string selectedLabel: ""
  property string placeholder: I18n.tr("studioRules.target-placeholder")
  property bool open: false
  property string query: ""
  property int windowLimit: 6
  property int appLimit: 8
  property var openWindows: []
  property bool allowManualId: true
  property string manualId: ""

  signal picked(string appId, string desktopId, string label, string windowId)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var applications: root.open ? ((typeof DesktopEntries !== "undefined" ? DesktopEntries.applications.values : []) || []) : []

  readonly property var filteredWindows: {
    const q = root.query.trim().toLowerCase();
    const rows = [];
    for (const win of root.openWindows) {
      if (!win)
        continue;
      const title = String(win.title || "");
      const appName = root.windowAppLabel(win.appId);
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
      if (q && !(name + " " + app.id + " " + wmClass + " " + generic).toLowerCase().includes(q))
        continue;
      rows.push(app);
    }
    return rows;
  }

  readonly property var visibleApps: root.filteredApps.slice(0, root.appLimit)

  onOpenChanged: {
    root.manualId = "";
    if (!root.open) {
      root.query = "";
      return;
    }
    root.query = "";
    root.windowLimit = 6;
    root.appLimit = 8;
    root.reloadWindows();
  }

  Component.onCompleted: {
    if (root.open)
      root.reloadWindows();
  }

  Connections {
    target: CompositorService
    function onWindowListChanged() {
      if (root.open)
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
        id: String(win.id || ""),
        title: String(win.title || ""),
        appId: String(win.appId || ""),
        isActive: win.isActive === true,
        floating: win.floating === true
      });
    }
    root.openWindows = rows;
  }

  function toggle() {
    root.open = !root.open;
  }

  function windowAppLabel(appId) {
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
    return CompositorService.getCleanAppName(id, "");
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

  function windowText(win) {
    const appName = root.windowAppLabel(win.appId);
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
    const desktopId = root.resolveDesktopId(appId);
    const appName = root.windowAppLabel(appId);
    const label = appName !== I18n.tr("studioRules.target-unknown-app") ? appName : (String(win.title || "") || appId);
    root.finishPick(appId, desktopId, label, String(win.id || ""));
  }

  function chooseApp(app) {
    const desktopId = String(app.id || "");
    if (!desktopId)
      return;
    const appId = root.appIdentifier(app);
    if (!appId)
      return;
    root.finishPick(appId, desktopId, String(app.name || desktopId), "");
  }

  function chooseManual() {
    const id = root.manualId.trim();
    if (!id)
      return;
    root.finishPick(id, "", id, "");
  }

  function finishPick(appId, desktopId, label, windowId) {
    root.open = false;
    root.query = "";
    root.picked(appId || "", desktopId || "", label || "", windowId || "");
  }

  NText {
    Layout.fillWidth: true
    visible: root.label !== ""
    text: root.label
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.description !== ""
    text: root.description
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Rectangle {
    id: trigger
    Layout.fillWidth: true
    implicitHeight: Style.baseWidgetSize * 1.25 * Style.uiScaleRatio
    radius: Style.iRadiusL
    color: root.open || triggerHover.hovered ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHighest
    border.color: activeFocus ? HydraColor.mPrimary : "transparent"
    border.width: activeFocus ? Style.borderM : 0
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.label + ": " + (root.selectedLabel || root.placeholder)
    Accessible.description: root.description
    Accessible.onPressAction: root.toggle()
    Keys.onReturnPressed: root.toggle()
    Keys.onEnterPressed: root.toggle()
    Keys.onSpacePressed: root.toggle()
    Behavior on color {
      enabled: !HydraColor.isTransitioning
      ColorAnimation { duration: triggerHover.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
    }
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.marginL
      anchors.rightMargin: Style.marginL
      spacing: Style.marginM
      NIcon {
        icon: "window"
        color: root.open || triggerHover.hovered ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeM
      }
      NText {
        Layout.fillWidth: true
        text: root.selectedLabel !== "" ? root.selectedLabel : root.placeholder
        color: root.open || triggerHover.hovered ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
        elide: Text.ElideRight
      }
      NIcon {
        icon: "chevron-down"
        color: root.open || triggerHover.hovered ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        rotation: root.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: Style.animationFast } }
      }
    }
    HoverHandler { id: triggerHover }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggle()
    }
  }

  Loader {
    id: bodyLoader
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    active: root.open
    visible: active
    asynchronous: true
    sourceComponent: ColumnLayout {
      width: bodyLoader.width
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.target-picker-note")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielSearchField {
        Layout.fillWidth: true
        label: I18n.tr("studioRules.target-search-label")
        placeholderText: I18n.tr("studioRules.target-search-placeholder")
        text: root.query
        onTextChanged: {
          root.query = text;
          root.windowLimit = 6;
          root.appLimit = 8;
        }
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.target-windows-heading")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurfaceVariant
      }

      NText {
        Layout.fillWidth: true
        visible: root.visibleWindows.length === 0
        text: root.query.trim() !== "" ? I18n.tr("studioRules.target-windows-empty-search") : I18n.tr("studioRules.target-windows-empty")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.Wrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.visibleWindows
        delegate: UmbrielRuleTargetOption {
          id: windowOption
          required property var modelData
          label: root.windowText(windowOption.modelData)
          description: String(windowOption.modelData.appId || "")
          appId: String(windowOption.modelData.appId || "")
          badge: windowOption.modelData.isActive ? I18n.tr("studioRules.target-current-window") : ""
          tooltip: root.windowAppLabel(windowOption.modelData.appId)
          onActivated: root.chooseWindow(windowOption.modelData)
        }
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        visible: root.filteredWindows.length > root.visibleWindows.length
        text: I18n.tr("studioRules.picker-show-more-windows", {
                        "count": root.filteredWindows.length - root.visibleWindows.length
                      })
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.windowLimit += 6
      }

      NText {
        Layout.fillWidth: true
        Layout.topMargin: Style.marginXS
        text: I18n.tr("studioRules.target-apps-heading")
        pointSize: Style.fontSizeS
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurfaceVariant
      }

      NText {
        Layout.fillWidth: true
        visible: root.visibleApps.length === 0
        text: I18n.tr("studioRules.target-apps-empty")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.Wrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.visibleApps
        delegate: UmbrielRuleTargetOption {
          id: appOption
          required property var modelData
          label: String(appOption.modelData.name || appOption.modelData.id)
          description: String(appOption.modelData.genericName || appOption.modelData.id || "")
          appId: root.appIdentifier(appOption.modelData)
          iconName: String(appOption.modelData.icon || "")
          tooltip: String(appOption.modelData.comment || appOption.modelData.id || "")
          onActivated: root.chooseApp(appOption.modelData)
        }
      }

      NButton {
        Layout.alignment: Qt.AlignRight
        visible: root.filteredApps.length > root.visibleApps.length
        text: I18n.tr("studioRules.picker-show-more-apps", {
                        "count": root.filteredApps.length - root.visibleApps.length
                      })
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurfaceVariant
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.appLimit += 8
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.topMargin: Style.marginXS
        visible: root.allowManualId
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.target-manual-heading")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.target-manual-description")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NTextInput {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.target-manual-label")
          placeholderText: I18n.tr("studioRules.target-manual-placeholder")
          text: root.manualId
          onTextChanged: root.manualId = text
          onAccepted: root.chooseManual()
        }

        NButton {
          Layout.alignment: Qt.AlignRight
          icon: "check"
          fontSize: Style.fontSizeS
          fontWeight: Style.fontWeightMedium
          text: I18n.tr("studioRules.target-manual-use")
          enabled: root.manualId.trim() !== ""
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.chooseManual()
        }
      }
    }
  }
}
