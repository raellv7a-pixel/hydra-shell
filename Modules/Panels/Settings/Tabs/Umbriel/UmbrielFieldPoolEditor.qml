pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldEffects.js" as Effects
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property string poolName: ""
  property string memberChoice: ""

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property var pool: {
    const map = root.draft.effects && root.draft.effects.pool;
    const value = map ? map[root.poolName] : undefined;
    return value && typeof value === "object" ? value : ({});
  }
  readonly property string kind: String(root.pool.kind || "")
  readonly property var chosen: Array.isArray(root.pool.choose) ? root.pool.choose.map(String) : []
  readonly property var kindModel: Effects.POOL_KINDS.map(key => ({ key: key, name: root.choiceName(key) }))
  readonly property var selectionModel: ["unused_first", "round_robin", "random"].map(key => ({
    key: key,
    name: root.choiceName(key)
  }))
  readonly property var availablePresets: root.kind === "" ? [] : Effects.presetsOfKind(root.draft, root.kind).filter(name => root.chosen.indexOf(name) === -1)
  readonly property var availableModel: root.availablePresets.map(name => ({ key: name, name: name }))
  readonly property string selectedAvailable: root.memberChoice !== "" && root.availablePresets.indexOf(root.memberChoice) !== -1
    ? root.memberChoice : (root.availablePresets.length > 0 ? root.availablePresets[0] : "")

  Layout.fillWidth: true
  spacing: Style.marginL

  function choiceName(value) {
    for (const token of Schema.choiceTokens("effects.pool.kind", value)) {
      const key = "studioFields.choices." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return Schema.humanize(value);
  }
  function trOr(key, fallback) {
    return I18n.hasTranslation(key) ? I18n.tr(key) : fallback;
  }
  function setField(key, value) {
    root.store.set("effects.pool." + root.poolName + "." + key, value);
  }
  function changeKind(nextKind) {
    if (nextKind === root.kind || nextKind === "") return;
    const current = root.pool;
    root.setField("kind", nextKind);
    if (Array.isArray(current.choose) && current.choose.length > 0)
      root.setField("choose", []);
  }
  function setChoose(list) {
    root.setField("choose", list);
  }
  function moveMember(index, delta) {
    const list = root.chosen.slice();
    const target = index + delta;
    if (target < 0 || target >= list.length) return;
    const value = list[index];
    list[index] = list[target];
    list[target] = value;
    root.setChoose(list);
  }
  function removeMember(index) {
    const list = root.chosen.slice();
    list.splice(index, 1);
    root.setChoose(list);
  }
  function addMember(name) {
    if (!name) return;
    const list = root.chosen.slice();
    if (list.indexOf(name) === -1) list.push(name);
    root.setChoose(list);
  }

  NComboBox {
    Layout.fillWidth: true
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    label: I18n.tr("studioFields.ui.effects.poolKindLabel")
    description: I18n.tr("studioFields.ui.effects.poolKindDescription")
    model: root.kindModel
    currentKey: root.kind
    onSelected: key => root.changeKind(key)
  }

  NComboBox {
    Layout.fillWidth: true
    minimumWidth: Math.round(220 * Style.uiScaleRatio)
    label: I18n.tr("studioFields.ui.effects.poolSelectionLabel")
    description: I18n.tr("studioFields.ui.effects.poolSelectionDescription")
    model: root.selectionModel
    currentKey: String(root.pool.selection || "unused_first")
    onSelected: key => root.setField("selection", key)
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioFields.ui.effects.poolMembersTitle")
      color: HydraColor.mPrimary
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightSemiBold
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioFields.ui.effects.poolMembersDescription")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.chosen.length === 0
      text: I18n.tr("studioFields.ui.effects.poolMembersEmpty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Repeater {
      model: root.chosen
      delegate: RowLayout {
        id: memberRow
        required property var modelData
        required property int index
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.preferredWidth: Math.round(24 * Style.uiScaleRatio)
          text: String(memberRow.index + 1)
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          horizontalAlignment: Text.AlignRight
        }

        NText {
          Layout.fillWidth: true
          text: memberRow.modelData
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NIconButton {
          icon: "arrow-up"
          tooltipText: I18n.tr("studioFields.ui.effects.moveMemberUp")
          enabled: memberRow.index > 0
          onClicked: root.moveMember(memberRow.index, -1)
        }
        NIconButton {
          icon: "arrow-down"
          tooltipText: I18n.tr("studioFields.ui.effects.moveMemberDown")
          enabled: memberRow.index < root.chosen.length - 1
          onClicked: root.moveMember(memberRow.index, 1)
        }
        NIconButton {
          icon: "trash"
          tooltipText: I18n.tr("studioFields.ui.effects.removeMember")
          onClicked: root.removeMember(memberRow.index)
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.availablePresets.length === 0
      text: root.kind === ""
        ? I18n.tr("studioFields.ui.effects.poolChooseKind")
        : I18n.tr("studioFields.ui.effects.poolNoAvailablePresets")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    RowLayout {
      Layout.fillWidth: true
      visible: root.availablePresets.length > 0
      spacing: Style.marginS

      NComboBox {
        Layout.fillWidth: true
        minimumWidth: Math.round(180 * Style.uiScaleRatio)
        label: ""
        description: ""
        model: root.availableModel
        currentKey: root.selectedAvailable
        onSelected: key => root.memberChoice = key
      }

      NButton {
        text: I18n.tr("studioFields.ui.effects.addMember")
        icon: "plus"
        outlined: true
        enabled: root.selectedAvailable !== ""
        onClicked: {
          root.addMember(root.selectedAvailable);
          root.memberChoice = "";
        }
      }
    }
  }
}
