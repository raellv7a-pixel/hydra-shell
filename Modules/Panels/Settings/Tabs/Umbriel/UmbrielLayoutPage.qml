pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

UmbrielStudioPage {
  id: root

  ownershipPaths: ["layout", "workspace"]

  readonly property bool ready: store.loaded && !store.busy
  readonly property bool layoutOwned: store.isOwned("layout") || store.isOwned("layout.mode")
  readonly property bool workspaceOwned: store.isOwned("workspace") || store.ownersFor(["workspace"]).length > 0
  readonly property var globalLayout: store.draft && store.draft.layout && typeof store.draft.layout === "object" && !Array.isArray(store.draft.layout) ? store.draft.layout : ({})
  readonly property var workspaces: store.draft && Array.isArray(store.draft.workspace) ? store.draft.workspace : []
  readonly property string defaultMode: typeof root.globalLayout.mode === "string" && root.globalLayout.mode !== "" ? root.globalLayout.mode : "scrolling"
  property int editingIndex: -1

  function replaceWorkspace(index, updated) {
    if (index < 0 || index >= root.workspaces.length)
      return;
    const list = root.workspaces.slice();
    list[index] = Patterns.pruneTables(updated);
    root.store.set("workspace", list);
  }

  function removeWorkspace(index) {
    if (index < 0 || index >= root.workspaces.length)
      return;
    const list = root.workspaces.slice();
    list.splice(index, 1);
    root.store.set("workspace", list);
    if (root.editingIndex === index)
      root.editingIndex = -1;
    else if (root.editingIndex > index)
      root.editingIndex -= 1;
  }

  function moveWorkspace(index, delta) {
    const target = index + delta;
    if (index < 0 || index >= root.workspaces.length || target < 0 || target >= root.workspaces.length)
      return;
    const list = root.workspaces.slice();
    const item = list.splice(index, 1)[0];
    list.splice(target, 0, item);
    root.store.set("workspace", list);
    if (root.editingIndex === index)
      root.editingIndex = target;
    else if (root.editingIndex === target)
      root.editingIndex = index;
  }

  function suggestNamed() {
    const names = {};
    for (const workspace of root.workspaces) {
      if (workspace && typeof workspace.name === "string")
        names[workspace.name] = true;
    }
    let base = "trabalho";
    let candidate = base;
    let suffix = 2;
    while (names[candidate]) {
      candidate = base + "-" + suffix;
      suffix += 1;
    }
    return candidate;
  }

  function suggestIndex() {
    const used = {};
    for (const workspace of root.workspaces) {
      if (workspace && typeof workspace.index === "number")
        used[workspace.index] = true;
    }
    for (let index = 1; index <= 64; index++) {
      if (!used[index])
        return index;
    }
    return 1;
  }

  function addNamedWorkspace() {
    const list = root.workspaces.slice();
    list.push({
      name: root.suggestNamed()
    });
    root.store.set("workspace", list);
    root.editingIndex = list.length - 1;
  }

  function addIndexWorkspace() {
    const list = root.workspaces.slice();
    list.push({
      index: root.suggestIndex()
    });
    root.store.set("workspace", list);
    root.editingIndex = list.length - 1;
  }

  NSettingsSection {
    title: I18n.tr("studioRules.layout-global-title")
    description: I18n.tr("studioRules.layout-global-description")
    icon: "layout"
    enabled: root.ready

    NText {
      Layout.fillWidth: true
      visible: root.layoutOwned
      text: I18n.tr("studioRules.owned-external")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielLayoutModePicker {
      enabled: !root.layoutOwned
      inheritedMode: root.defaultMode
      label: I18n.tr("studioRules.layout-mode-label")
      description: I18n.tr("studioRules.layout-mode-description")
      value: typeof root.globalLayout.mode === "string" ? root.globalLayout.mode : "scrolling"
      onPicked: mode => root.store.set("layout.mode", mode)
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.layout-advanced-hint")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielStudioFields {
      path: "layout"
      values: root.globalLayout
      exclude: ["mode"]
      onEdited: (key, value) => root.store.set("layout." + key, value)
    }
  }

  NSettingsSection {
    title: I18n.tr("studioRules.layout-workspaces-title")
    description: I18n.tr("studioRules.layout-workspaces-description")
    icon: "layout-grid"
    enabled: root.ready && !root.workspaceOwned

    NText {
      Layout.fillWidth: true
      visible: root.workspaceOwned
      text: I18n.tr("studioRules.owned-external")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    UmbrielWorkspacePlan {
      Layout.fillWidth: true
      draft: root.store.draft
    }

    Repeater {
      model: root.workspaces.length
      delegate: UmbrielLayoutWorkspaceEditor {
        required property int index
        Layout.fillWidth: true
        workspace: root.workspaces[index] || ({})
        inheritedMode: root.defaultMode
        entryIndex: index
        first: index === 0
        last: index === root.workspaces.length - 1
        expanded: root.editingIndex === index
        onToggleRequested: root.editingIndex = root.editingIndex === index ? -1 : index
        onChanged: updated => root.replaceWorkspace(index, updated)
        onRemoved: root.removeWorkspace(index)
        onMoveRequested: delta => root.moveWorkspace(index, delta)
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM
      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXS
        NButton {
          Layout.fillWidth: true
          icon: "plus"
          text: I18n.tr("studioRules.layout-workspaces-add-named")
          onClicked: root.addNamedWorkspace()
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.layout-add-creation-hint")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXS
        NButton {
          Layout.fillWidth: true
          icon: "plus"
          text: I18n.tr("studioRules.layout-workspaces-add-index")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.addIndexWorkspace()
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.layout-add-assignment-hint")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  NSettingsSection {
    title: I18n.tr("studioRules.layout-rules-link-title")
    description: I18n.tr("studioRules.layout-rules-link-description")
    icon: "window"

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioRules.layout-rules-link-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      Layout.fillWidth: true
      icon: "arrow-right"
      text: I18n.tr("studioRules.layout-rules-link-action")
      onClicked: root.store.openPage("rules")
    }
  }
}
