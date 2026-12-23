pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns
import "UmbrielAppearance.js" as Appearance

UmbrielStudioPage {
  id: root

  ownershipPaths: ["window_rule"]

  readonly property bool ready: store.loaded && !store.busy
  readonly property bool owned: store.isOwned("window_rule") || store.ownersFor(["window_rule"]).length > 0
  readonly property var pads: Patterns.scratchpadNames(store.draft)
  readonly property var draft: store.draft || ({})
  readonly property var rows: Patterns.visibleRules(root.draft.window_rule || [], root.pads)
  readonly property var visibleRules: root.rows.map(row => row.rule)
  // Read-only preview context, never written back to the sparse Studio draft.
  readonly property var previewDraft: ({
    scratchpad: root.draft.scratchpad,
    appearance: root.draft.appearance,
    colors: { border: Appearance.resolveBorderColors(root.draft, templateColors.border, {
      focused: Appearance.colorToCss(HydraColor.mPrimary),
      unfocused: Appearance.colorToCss(HydraColor.mSurfaceVariant),
      outer: Appearance.colorToCss(HydraColor.mSurfaceContainerLowest)
    }) },
    effects: Object.assign({}, root.draft.effects || {}, {
      border: Appearance.effectiveBorderName(root.draft, templateColors.discoveredBorder)
    })
  })

  UmbrielTemplateColors {
    id: templateColors
    themePath: root.store.configDir ? root.store.configDir + "/hydra/theme.toml" : ""
  }
  readonly property int hiddenCount: Math.max(0, (store.draft && Array.isArray(store.draft.window_rule) ? store.draft.window_rule.length : 0) - root.rows.length)
  readonly property int reviewCount: {
    let count = 0;
    for (const row of root.rows)
      count += Patterns.ruleIssueCount(row.rule, row.position, root.visibleRules, root.draft);
    return count;
  }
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

  function revealRule(index) {
    const position = root.rows.findIndex(row => row.index === index);
    if (position < 0 || !root.scrollView || !root.scrollView.contentItem)
      return;
    const item = ruleRepeater.itemAt(position);
    if (!item)
      return;
    const content = root.scrollView.contentItem;
    const top = item.mapToItem(content, 0, 0).y;
    const margin = Style.marginM;
    const current = content.contentY;
    const viewport = root.scrollView.height;
    if (top < current + margin || top + item.height > current + viewport - margin)
      content.contentY = root.scrollView.clampScrollY(top - margin);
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

    NText {
      Layout.fillWidth: true
      visible: root.rows.length > 0 && root.reviewCount > 0
      text: I18n.tr("panels.umbriel.studioReview.rule.page-issues", {
                      "count": String(root.reviewCount)
                    })
      pointSize: Style.fontSizeS
      color: HydraColor.mTertiary
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      id: ruleRepeater
      model: root.rows.length
      delegate: UmbrielRuleEditor {
        required property int index
        Layout.fillWidth: true
        allRules: root.visibleRules
        draft: root.previewDraft
        rule: root.rows[index] ? root.rows[index].rule : ({})
        entryIndex: index
        first: index === 0
        last: index === root.rows.length - 1
        expanded: root.rows[index] !== undefined && root.editingIndex === root.rows[index].index
        onToggleRequested: {
          if (!root.rows[index])
            return;
          root.editingIndex = root.editingIndex === root.rows[index].index ? -1 : root.rows[index].index;
        }
        onFocusRuleRequested: position => {
          const target = root.rows[position];
          if (!target)
            return;
          root.editingIndex = target.index;
          Qt.callLater(() => root.revealRule(target.index));
        }
        onOpenScratchpadsRequested: {
          if (root.store && typeof root.store.openPage === "function")
            root.store.openPage("scratchpads");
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
