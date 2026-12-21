pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

UmbrielStudioPage {
  id: root

  ownershipPaths: ["window_rule"]

  readonly property bool ready: store.loaded && !store.busy
  readonly property bool owned: store.isOwned("window_rule") || store.ownersFor(["window_rule"]).length > 0
  readonly property var pads: Patterns.scratchpadNames(store.draft)
  readonly property var rows: Patterns.visibleRules(store.draft ? store.draft.window_rule : [], root.pads)
  readonly property int hiddenCount: Math.max(0, (store.draft && Array.isArray(store.draft.window_rule) ? store.draft.window_rule.length : 0) - root.rows.length)
  property int editingIndex: -1

  function fullList() {
    return store.draft && Array.isArray(store.draft.window_rule) ? store.draft.window_rule.slice() : [];
  }

  function replaceRule(index, updated) {
    if (index < 0 || index >= root.fullList().length)
      return;
    const list = root.fullList();
    list[index] = Patterns.normalizeRule(updated);
    root.store.set("window_rule", list);
  }

  function removeRule(index) {
    if (index < 0 || index >= root.fullList().length)
      return;
    const list = root.fullList();
    list.splice(index, 1);
    root.store.set("window_rule", list);
    if (root.editingIndex === index)
      root.editingIndex = -1;
    else if (root.editingIndex > index)
      root.editingIndex -= 1;
  }

  function moveRule(index, delta) {
    const position = root.rows.findIndex(row => row.index === index);
    if (position === -1)
      return;
    const targetPosition = position + delta;
    if (targetPosition < 0 || targetPosition >= root.rows.length)
      return;
    const targetIndex = root.rows[targetPosition].index;
    const list = root.fullList();
    if (index < 0 || targetIndex < 0 || index >= list.length || targetIndex >= list.length)
      return;
    const previous = list[index];
    list[index] = list[targetIndex];
    list[targetIndex] = previous;
    root.store.set("window_rule", list);
    if (root.editingIndex === index)
      root.editingIndex = targetIndex;
    else if (root.editingIndex === targetIndex)
      root.editingIndex = index;
  }

  function addRule() {
    const list = root.fullList();
    list.push({});
    root.store.set("window_rule", list);
    root.editingIndex = list.length - 1;
  }

  NSettingsSection {
    title: I18n.tr("studioRules.rules-title")
    description: I18n.tr("studioRules.rules-description")
    icon: "window"
    enabled: root.ready && !root.owned

    NText {
      Layout.fillWidth: true
      visible: root.owned
      text: I18n.tr("studioRules.owned-external")
      pointSize: Style.fontSizeS
      color: HydraColor.mError
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.rows.length === 0
      text: I18n.tr("studioRules.rules-empty")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.rows.length
      delegate: UmbrielRuleEditor {
        required property int index
        Layout.fillWidth: true
        rule: root.rows[index] ? root.rows[index].rule : ({})
        entryIndex: root.rows[index] ? root.rows[index].index : -1
        first: index === 0
        last: index === root.rows.length - 1
        expanded: root.rows[index] !== undefined && root.editingIndex === root.rows[index].index
        onToggleRequested: {
          if (!root.rows[index])
            return;
          root.editingIndex = root.editingIndex === root.rows[index].index ? -1 : root.rows[index].index;
        }
        onChanged: updated => {
          if (root.rows[index])
            root.replaceRule(root.rows[index].index, updated);
        }
        onRemoved: {
          if (root.rows[index])
            root.removeRule(root.rows[index].index);
        }
        onMoveRequested: delta => {
          if (root.rows[index])
            root.moveRule(root.rows[index].index, delta);
        }
      }
    }

    NButton {
      Layout.fillWidth: true
      icon: "plus"
      text: I18n.tr("studioRules.rules-add")
      onClicked: root.addRule()
    }

    NText {
      Layout.fillWidth: true
      visible: root.hiddenCount > 0
      text: I18n.tr("studioRules.rules-hidden-note")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
