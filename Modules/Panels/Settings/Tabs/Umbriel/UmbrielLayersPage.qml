pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

UmbrielStudioPage {
  id: root

  ownershipPaths: ["layer_rule"]

  readonly property bool ready: store.loaded && !store.busy
  readonly property bool owned: store.isOwned("layer_rule") || store.ownersFor(["layer_rule"]).length > 0
  readonly property var rules: store.draft && Array.isArray(store.draft.layer_rule) ? store.draft.layer_rule : []
  readonly property var rows: {
    const list = [];
    for (let index = 0; index < root.rules.length; index++) {
      const rule = root.rules[index];
      if (!rule || typeof rule !== "object" || Array.isArray(rule))
        continue;
      list.push({
        rule: rule,
        index: index,
        position: list.length
      });
    }
    return list;
  }
  property int editingIndex: -1

  function fullList() {
    return store.draft && Array.isArray(store.draft.layer_rule) ? store.draft.layer_rule.slice() : [];
  }

  function replaceRule(index, updated) {
    const list = root.fullList();
    if (index < 0 || index >= list.length)
      return;
    list[index] = Patterns.pruneTables(updated);
    root.store.set("layer_rule", list);
  }

  function removeRule(index) {
    const list = root.fullList();
    if (index < 0 || index >= list.length)
      return;
    list.splice(index, 1);
    root.store.set("layer_rule", list);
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
    root.store.set("layer_rule", list);
    if (root.editingIndex === index)
      root.editingIndex = targetIndex;
    else if (root.editingIndex === targetIndex)
      root.editingIndex = index;
  }

  function addRule() {
    const list = root.fullList();
    list.push({});
    root.store.set("layer_rule", list);
    root.editingIndex = list.length - 1;
  }

  NSettingsSection {
    title: I18n.tr("studioRules.layers-title")
    description: I18n.tr("studioRules.layers-description")
    icon: "layers-subtract"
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
      text: I18n.tr("studioRules.layers-empty")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.rows.length
      delegate: UmbrielRuleLayerEditor {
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
      text: I18n.tr("studioRules.layers-add")
      onClicked: root.addRule()
    }
  }
}
