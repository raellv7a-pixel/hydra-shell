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
    !(typeof store.isOwned === "function" && (store.isOwned("effects.preset") || store.isOwned("effects")))
  readonly property string namesSignature: Effects.presetNames(root.draft).join("\u0001")
  readonly property var addKindChoices: Effects.PRESET_KINDS.map(key => ({ key: key, name: root.choiceName(key) }))
  readonly property var addKindModel: {
    const items = root.addKindChoices.slice();
    if (!Effects.PRESET_KINDS.some(kind => kind === root.addKind))
      items.push({ key: root.addKind, name: root.addKind });
    return items;
  }

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: root.syncNames()
  onNamesSignatureChanged: root.syncNames()

  function syncNames() {
    const next = Effects.presetNames(root.draft);
    if (JSON.stringify(next) !== JSON.stringify(root.names))
      root.names = next;
    if (root.expandedName !== "" && next.indexOf(root.expandedName) === -1)
      root.expandedName = "";
    if (root.confirmName !== "" && next.indexOf(root.confirmName) === -1)
      root.confirmName = "";
  }

  function choiceName(value) {
    for (const token of Schema.choiceTokens("effects.preset.kind", value)) {
      const key = "studioFields.choices." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return Schema.humanize(value);
  }

  function nameError(reason) {
    const key = "studioFields.ui.effects.error_" + reason;
    return I18n.hasTranslation(key) ? I18n.tr(key) : I18n.tr("studioFields.ui.effects.error_generic");
  }

  function addPreset() {
    if (!root.editableNow) return false;
    const name = String(addInput.text || "").trim();
    const reason = Effects.validEffectName(name, root.draft, "");
    if (reason !== "") {
      root.error = root.nameError(reason);
      return false;
    }
    const path = "effects.preset." + name;
    if (Effects.pathIsLocked(root.store, path)) {
      root.error = I18n.tr("studio.store.owned-field", {
        "path": path, "owner": Effects.ownerForPath(root.store, path)
      });
      return false;
    }
    root.error = "";
    root.store.set(path, { kind: root.addKind });
    root.expandedName = name;
    addInput.text = "";
    return true;
  }

  function removePreset(name) {
    if (!root.editableNow || Effects.pathIsLocked(root.store, "effects.preset." + name)) return;
    Effects.applyClearReferences(root.store, name);
    root.store.set("effects.preset." + name, undefined);
    if (Effects.presetNames(root.store.draft || ({})).length === 0)
      root.store.set("effects.preset", undefined);
    root.confirmName = "";
    root.error = "";
  }

  function presetKind(name) {
    const map = root.draft.effects && root.draft.effects.preset;
    const preset = map ? map[name] : undefined;
    return preset && typeof preset === "object" ? String(preset.kind || "") : "";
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
        if (text.trim() !== "") root.addPreset();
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
        text: I18n.tr("studioFields.ui.effects.addPreset")
        icon: "plus"
        enabled: addInput.text.trim() !== ""
        onClicked: root.addPreset()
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
      text: I18n.tr("studioFields.ui.effects.noPresets")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  Repeater {
    model: root.names
    delegate: ColumnLayout {
      id: presetCard
      required property var modelData
      readonly property bool expanded: root.expandedName === modelData
      readonly property bool editable: root.editableNow &&
        !Effects.pathIsLocked(root.store, "effects.preset." + modelData)
      readonly property int refCount: root.references(modelData)
      Layout.fillWidth: true
      spacing: Style.marginM

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: presetHeader.implicitHeight + Style.margin2L
        radius: Luminous.radius
        color: Luminous.surface
        border.width: Style.borderS
        border.color: Luminous.outline

        ColumnLayout {
          id: presetHeader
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
                text: presetCard.modelData
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                text: root.choiceName(root.presetKind(presetCard.modelData)) +
                  (presetCard.refCount > 0 ? " · " + I18n.tr("studioFields.ui.curve.usedBy", { "count": String(presetCard.refCount) }) : "")
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NButton {
              text: presetCard.expanded
                ? I18n.tr("studioFields.ui.curve.collapse")
                : I18n.tr("studioFields.ui.curve.expand")
              icon: presetCard.expanded ? "chevron-up" : "chevron-down"
              outlined: true
              enabled: presetCard.editable || presetCard.expanded
              onClicked: root.expandedName = presetCard.expanded ? "" : presetCard.modelData
            }

            NIconButton {
              icon: "trash"
              tooltipText: I18n.tr("studioFields.ui.effects.removePreset")
              enabled: presetCard.editable
              onClicked: {
                if (presetCard.refCount > 0 && root.confirmName !== presetCard.modelData)
                  root.confirmName = presetCard.modelData;
                else
                  root.removePreset(presetCard.modelData);
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            visible: root.confirmName === presetCard.modelData
            spacing: Style.marginM

            NText {
              Layout.fillWidth: true
              text: I18n.tr("studioFields.ui.effects.confirmRemove", { "count": String(presetCard.refCount) })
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
              text: I18n.tr("studioFields.ui.effects.removePreset")
              icon: "trash"
              enabled: presetCard.editable
              backgroundColor: HydraColor.mError
              textColor: HydraColor.mOnError
              onClicked: root.removePreset(presetCard.modelData)
            }
          }
        }
      }

      Loader {
        Layout.fillWidth: true
        active: presetCard.expanded
        enabled: presetCard.editable
        sourceComponent: presetEditorComponent
        onLoaded: {
          if (item)
            item.presetName = presetCard.modelData;
        }
      }
    }
  }

  Component {
    id: presetEditorComponent
    UmbrielFieldPresetEditor {
      width: parent ? parent.width : implicitWidth
    }
  }
}
