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

  property var names: []
  property string expandedName: ""
  property string confirmName: ""
  property string addKind: "border"
  property string error: ""

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property bool editableNow: store.loaded && !store.busy &&
    !(typeof store.isOwned === "function" && (store.isOwned("effects.pool") || store.isOwned("effects")))
  readonly property string namesSignature: Effects.poolNames(root.draft).join("\u0001")
  readonly property var addKindModel: Effects.POOL_KINDS.map(key => ({ key: key, name: root.choiceName(key) }))

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: root.syncNames()
  onNamesSignatureChanged: root.syncNames()

  function syncNames() {
    const next = Effects.poolNames(root.draft);
    if (JSON.stringify(next) !== JSON.stringify(root.names))
      root.names = next;
    if (root.expandedName !== "" && next.indexOf(root.expandedName) === -1)
      root.expandedName = "";
    if (root.confirmName !== "" && next.indexOf(root.confirmName) === -1)
      root.confirmName = "";
  }

  function choiceName(value) {
    for (const token of Schema.choiceTokens("effects.pool.kind", value)) {
      const key = "studioFields.choices." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return Schema.humanize(value);
  }

  function nameError(reason) {
    const key = "studioFields.ui.effects.error_" + reason;
    return I18n.hasTranslation(key) ? I18n.tr(key) : I18n.tr("studioFields.ui.effects.error_generic");
  }

  function addPool() {
    if (!root.editableNow) return false;
    const name = String(addInput.text || "").trim();
    const reason = Effects.validEffectName(name, root.draft, "");
    if (reason !== "") {
      root.error = root.nameError(reason);
      return false;
    }
    root.error = "";
    root.store.set("effects.pool." + name, {
      kind: root.addKind,
      choose: [],
      selection: "unused_first"
    });
    root.expandedName = name;
    addInput.text = "";
    return true;
  }

  function removePool(name) {
    if (!root.editableNow) return;
    Effects.applyClearReferences(root.store, name);
    root.store.set("effects.pool." + name, undefined);
    if (Effects.poolNames(root.store.draft || ({})).length === 0)
      root.store.set("effects.pool", undefined);
    root.confirmName = "";
    root.error = "";
  }

  function poolKind(name) {
    const map = root.draft.effects && root.draft.effects.pool;
    const pool = map ? map[name] : undefined;
    return pool && typeof pool === "object" ? String(pool.kind || "") : "";
  }

  function poolSummary(name) {
    const map = root.draft.effects && root.draft.effects.pool;
    const pool = map ? map[name] : undefined;
    if (!pool || typeof pool !== "object") return "";
    const count = Array.isArray(pool.choose) ? pool.choose.length : 0;
    return I18n.tr("studioFields.ui.effects.poolSummary", {
      "count": String(count),
      "policy": root.choiceName(String(pool.selection || "unused_first"))
    });
  }

  function references(name) {
    return Effects.countReferences(root.draft, name);
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginM
    enabled: root.editableNow

    NTextInput {
      id: addInput
      Layout.fillWidth: true
      label: I18n.tr("studioFields.ui.effects.newNameLabel")
      description: I18n.tr("studioFields.ui.effects.newNameDescription")
      placeholderText: I18n.tr("studioFields.ui.effects.namePlaceholder")
      showClearButton: true
      onAccepted: {
        if (text.trim() !== "") root.addPool();
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NComboBox {
        Layout.fillWidth: true
        minimumWidth: Math.round(180 * Style.uiScaleRatio)
        label: I18n.tr("studioFields.ui.effects.newKindLabel")
        description: ""
        model: root.addKindModel
        currentKey: root.addKind
        onSelected: key => root.addKind = key
      }

      NButton {
        Layout.alignment: Qt.AlignBottom
        text: I18n.tr("studioFields.ui.effects.addPool")
        icon: "plus"
        enabled: addInput.text.trim() !== ""
        onClicked: root.addPool()
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.error !== ""
      text: root.error
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.names.length === 0
      text: I18n.tr("studioFields.ui.effects.noPools")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  Repeater {
    model: root.names
    delegate: ColumnLayout {
      id: poolCard
      required property var modelData
      readonly property bool expanded: root.expandedName === modelData
      readonly property int refCount: root.references(modelData)
      Layout.fillWidth: true
      spacing: Style.marginM

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: poolHeader.implicitHeight + Style.margin2L
        radius: Luminous.radius
        color: Luminous.surface
        border.width: Style.borderS
        border.color: Luminous.outline

        ColumnLayout {
          id: poolHeader
          anchors.fill: parent
          anchors.margins: Style.marginL
          spacing: Style.marginS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginM

            ColumnLayout {
              Layout.fillWidth: true
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                text: poolCard.modelData
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                text: root.choiceName(root.poolKind(poolCard.modelData)) + " · " +
                  root.poolSummary(poolCard.modelData) +
                  (poolCard.refCount > 0 ? " · " + I18n.tr("studioFields.ui.curve.usedBy", { "count": String(poolCard.refCount) }) : "")
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NButton {
              text: poolCard.expanded
                ? I18n.tr("studioFields.ui.curve.collapse")
                : I18n.tr("studioFields.ui.curve.expand")
              icon: poolCard.expanded ? "chevron-up" : "chevron-down"
              outlined: true
              enabled: root.editableNow
              onClicked: root.expandedName = poolCard.expanded ? "" : poolCard.modelData
            }

            NIconButton {
              icon: "trash"
              tooltipText: I18n.tr("studioFields.ui.effects.removePool")
              enabled: root.editableNow
              onClicked: {
                if (poolCard.refCount > 0 && root.confirmName !== poolCard.modelData)
                  root.confirmName = poolCard.modelData;
                else
                  root.removePool(poolCard.modelData);
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            visible: root.confirmName === poolCard.modelData
            spacing: Style.marginM

            NText {
              Layout.fillWidth: true
              text: I18n.tr("studioFields.ui.effects.confirmRemove", { "count": String(poolCard.refCount) })
              color: HydraColor.mError
              pointSize: Style.fontSizeS
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            NButton {
              text: I18n.tr("studioFields.ui.cancel")
              outlined: true
              onClicked: root.confirmName = ""
            }
            NButton {
              text: I18n.tr("studioFields.ui.effects.removePool")
              icon: "trash"
              backgroundColor: HydraColor.mError
              textColor: HydraColor.mOnError
              onClicked: root.removePool(poolCard.modelData)
            }
          }
        }
      }

      Loader {
        Layout.fillWidth: true
        active: poolCard.expanded
        enabled: root.editableNow
        sourceComponent: poolEditorComponent
        onLoaded: {
          if (item)
            item.poolName = poolCard.modelData;
        }
      }
    }
  }

  Component {
    id: poolEditorComponent
    UmbrielFieldPoolEditor {
      width: parent ? parent.width : implicitWidth
    }
  }
}
