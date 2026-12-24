pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Chooser limited to windows that are open right now, for moving a live
// window into a pad without mixing it with future application links.
ColumnLayout {
  id: root

  property var windows: []
  property string excludeScratchpad: ""
  property var labelFor: null
  property string query: ""
  property int limit: 6

  signal picked(string windowId)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginS

  readonly property var candidates: {
    const source = Array.isArray(root.windows) ? root.windows : [];
    const rows = [];
    for (let i = 0; i < source.length; i++) {
      const win = source[i];
      if (!win || !win.id)
        continue;
      if (root.excludeScratchpad !== "" && String(win.scratchpad || "") === root.excludeScratchpad)
        continue;
      const appId = String(win.appId || "");
      const appName = root.appNameFor(appId);
      const title = String(win.title || "");
      const display = title !== "" && title !== appName ? title + " · " + appName : appName;
      rows.push({
        "windowId": String(win.id),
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
      return root.candidates;
    return root.candidates.filter(win => win.search.includes(text));
  }
  readonly property var visibleWindows: root.filteredWindows.slice(0, root.limit)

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

  function windowText(win) {
    return win.title + (win.isActive ? " · " + I18n.tr("studioPadGuide.picker-current") : "");
  }

  UmbrielSearchField {
    id: search
    Layout.fillWidth: true
    label: ""
    placeholderText: I18n.tr("studioPadGuide.move-picker-search")
    onTextChanged: {
      root.query = text;
      root.limit = 6;
    }
  }

  NText {
    visible: root.visibleWindows.length === 0
    Layout.fillWidth: true
    text: root.query.trim() !== ""
          ? I18n.tr("studioPadGuide.move-picker-empty-search")
          : I18n.tr("studioPadGuide.move-picker-empty")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    model: root.visibleWindows

    delegate: NButton {
      required property var modelData
      Layout.fillWidth: true
      horizontalAlignment: Qt.AlignLeft
      backgroundColor: HydraColor.mSurfaceContainerHighest
      textColor: HydraColor.mOnSurface
      hoverColor: HydraColor.mSecondaryContainer
      textHoverColor: HydraColor.mOnSecondaryContainer
      text: root.windowText(modelData)
      onClicked: root.picked(String(modelData.windowId))
    }
  }

  NButton {
    Layout.alignment: Qt.AlignLeft
    visible: root.filteredWindows.length > root.visibleWindows.length
    text: I18n.tr("studioPadGuide.move-picker-more", {
                    "count": String(root.filteredWindows.length - root.visibleWindows.length)
                  })
    backgroundColor: HydraColor.mSurfaceContainerHigh
    textColor: HydraColor.mOnSurfaceVariant
    hoverColor: HydraColor.mSurfaceContainerHighest
    textHoverColor: HydraColor.mOnSurface
    onClicked: root.limit += 6
  }
}
