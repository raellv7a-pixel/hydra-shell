pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielFieldAnimation.js" as Animation

ColumnLayout {
  id: root

  property var names: []
  property string expandedName: ""
  property string confirmName: ""
  property string error: ""

  readonly property var store: UmbrielStudioStore
  readonly property var draft: store.draft || ({})
  readonly property bool editableNow: store.loaded && !store.busy &&
    !(typeof store.isOwned === "function" && (store.isOwned("animation.springs") || store.isOwned("animation")))
  readonly property var committedAnimation: {
    const committed = root.store.committed;
    const animation = committed && committed.animation;
    return animation && typeof animation === "object" && !Array.isArray(animation) ? animation : ({});
  }
  readonly property string namesSignature: {
    const map = root.draft.animation && root.draft.animation.springs;
    return map && typeof map === "object" ? Object.keys(map).join("\u0001") : "";
  }

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: root.syncNames()
  onNamesSignatureChanged: root.syncNames()

  function syncNames() {
    const map = root.draft.animation && root.draft.animation.springs;
    const next = map && typeof map === "object" ? Object.keys(map) : [];
    if (JSON.stringify(next) !== JSON.stringify(root.names))
      root.names = next;
    if (root.expandedName !== "" && next.indexOf(root.expandedName) === -1)
      root.expandedName = "";
    if (root.confirmName !== "" && next.indexOf(root.confirmName) === -1)
      root.confirmName = "";
  }

  function springData(name) {
    const map = root.draft.animation && root.draft.animation.springs;
    const value = map ? map[name] : undefined;
    return value && typeof value === "object" ? value : ({ damping: 1.0, stiffness: 1000.0 });
  }

  function savedSpringData(name) {
    const map = root.committedAnimation.springs;
    const value = map && typeof map === "object" ? map[name] : undefined;
    if (!value || typeof value !== "object")
      return null;
    const damping = Number(value.damping);
    const stiffness = Number(value.stiffness);
    if (!Number.isFinite(damping) || !Number.isFinite(stiffness))
      return null;
    return { damping: damping, stiffness: stiffness };
  }

  function dampingOf(name) {
    const value = root.springData(name).damping;
    return Number.isFinite(Number(value)) ? Number(value) : 1.0;
  }

  function stiffnessOf(name) {
    const value = root.springData(name).stiffness;
    return Number.isFinite(Number(value)) ? Number(value) : 1000.0;
  }

  function references(name) {
    return Animation.countCurveReferences(root.draft, name);
  }

  function nameError(reason) {
    const key = "studioFields.ui.curve.error_" + reason;
    return I18n.hasTranslation(key) ? I18n.tr(key) : I18n.tr("studioFields.ui.curve.error_generic");
  }

  function addSpring() {
    if (!root.editableNow) return;
    const name = String(addInput.text || "").trim();
    const reason = Animation.validCurveName(name, root.draft, "");
    if (reason !== "") {
      root.error = root.nameError(reason);
      return;
    }
    root.error = "";
    root.store.set("animation.springs." + name, { damping: 1.0, stiffness: 1000.0 });
    root.expandedName = name;
    addInput.text = "";
  }

  function updateSpring(name, damping, stiffness) {
    if (!root.editableNow) return;
    const d = Math.max(0.01, Math.min(5, Number.isFinite(Number(damping)) ? Number(damping) : 1.0));
    const k = Math.max(1, Math.min(10000, Number.isFinite(Number(stiffness)) ? Number(stiffness) : 1000.0));
    root.store.set("animation.springs." + name, {
      damping: Number(d.toFixed(2)),
      stiffness: Math.round(k)
    });
  }

  function removeSpring(name) {
    if (!root.editableNow) return;
    const paths = Animation.curveReferencePathsFor(root.draft, name);
    for (const path of paths)
      root.store.set(path, undefined);
    root.store.set("animation.springs." + name, undefined);
    const map = root.draft.animation && root.draft.animation.springs;
    if (map && typeof map === "object" && Object.keys(map).length === 0)
      root.store.set("animation.springs", undefined);
    root.confirmName = "";
    root.error = "";
  }

  function renameSpring(oldName, rawName, editorRef) {
    if (!root.editableNow) return false;
    const name = String(rawName || "").trim();
    if (name === oldName) {
      if (editorRef) editorRef.renameError = "";
      return true;
    }
    const reason = Animation.validCurveName(name, root.draft, oldName);
    if (reason !== "") {
      if (editorRef) editorRef.renameError = root.nameError(reason);
      return false;
    }
    if (editorRef) editorRef.renameError = "";
    const data = root.springData(oldName);
    const paths = Animation.curveReferencePathsFor(root.draft, oldName);
    root.store.set("animation.springs." + name, { damping: Number(data.damping ?? 1.0), stiffness: Number(data.stiffness ?? 1000.0) });
    for (const path of paths)
      root.store.set(path, name);
    root.store.set("animation.springs." + oldName, undefined);
    root.expandedName = name;
    return true;
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS
      enabled: root.editableNow

      NTextInput {
        id: addInput
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.curve.newNameLabel")
        description: I18n.tr("studioFields.ui.curve.newNameDescription")
        placeholderText: I18n.tr("studioFields.ui.curve.namePlaceholder")
        showClearButton: true
        onAccepted: {
          if (text.trim() !== "") root.addSpring();
        }
      }

      NButton {
        Layout.alignment: Qt.AlignBottom
        text: I18n.tr("studioFields.ui.curve.addSpring")
        icon: "plus"
        enabled: addInput.text.trim() !== ""
        onClicked: root.addSpring()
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
      text: I18n.tr("studioFields.ui.curve.noSprings")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  Repeater {
    model: root.names
    delegate: ColumnLayout {
      id: springCard
      required property var modelData
      readonly property bool expanded: root.expandedName === modelData
      readonly property int refCount: root.references(modelData)
      Layout.fillWidth: true
      spacing: Style.marginM

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: springHeader.implicitHeight + Style.margin2L
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow

        ColumnLayout {
          id: springHeader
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
                text: springCard.modelData
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                text: springCard.refCount > 0
                  ? I18n.tr("studioFields.ui.curve.usedBy", { "count": String(springCard.refCount) })
                  : I18n.tr("studioFields.ui.curve.springSummary")
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NButton {
              text: springCard.expanded
                ? I18n.tr("studioFields.ui.curve.collapse")
                : I18n.tr("studioFields.ui.curve.expand")
              icon: springCard.expanded ? "chevron-up" : "chevron-down"
              outlined: true
              enabled: root.editableNow
              onClicked: root.expandedName = springCard.expanded ? "" : springCard.modelData
            }

            NIconButton {
              icon: "trash"
              tooltipText: I18n.tr("studioFields.ui.curve.removeCurve")
              enabled: root.editableNow
              onClicked: {
                if (springCard.refCount > 0 && root.confirmName !== springCard.modelData)
                  root.confirmName = springCard.modelData;
                else
                  root.removeSpring(springCard.modelData);
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            visible: root.confirmName === springCard.modelData
            spacing: Style.marginM

            NText {
              Layout.fillWidth: true
              text: I18n.tr("studioFields.ui.curve.confirmRemove", { "count": String(springCard.refCount) })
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
              text: I18n.tr("studioFields.ui.curve.removeCurve")
              icon: "trash"
              backgroundColor: HydraColor.mError
              textColor: HydraColor.mOnError
              onClicked: root.removeSpring(springCard.modelData)
            }
          }
        }
      }

      Loader {
        Layout.fillWidth: true
        active: springCard.expanded
        enabled: root.editableNow
        sourceComponent: springEditorComponent
        onLoaded: {
          if (item)
            item.springName = springCard.modelData;
        }
      }
    }
  }

  Component {
    id: springEditorComponent
    ColumnLayout {
      id: editor
      property string springName: ""
      property string renameError: ""
      readonly property var savedData: root.savedSpringData(editor.springName)
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.curve.previewCaption")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      UmbrielFieldCurvePreview {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(124 * Style.uiScaleRatio)
        kind: "spring"
        damping: root.dampingOf(editor.springName)
        stiffness: root.stiffnessOf(editor.springName)
        savedDamping: editor.savedData ? editor.savedData.damping : undefined
        savedStiffness: editor.savedData ? editor.savedData.stiffness : undefined
      }

      UmbrielFieldSpringControls {
        damping: root.dampingOf(editor.springName)
        stiffness: root.stiffnessOf(editor.springName)
        savedDamping: editor.savedData ? editor.savedData.damping : undefined
        savedStiffness: editor.savedData ? editor.savedData.stiffness : undefined
        editable: root.editableNow
        onChanged: (damping, stiffness) => root.updateSpring(editor.springName, damping, stiffness)
      }

      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.curve.renameLabel")
        description: I18n.tr("studioFields.ui.curve.renameDescription")
        value: editor.springName
        emptyRemoves: true
        onCommitted: value => {
          if (!root.renameSpring(editor.springName, value === undefined ? "" : String(value), editor))
            text = editor.springName;
        }
      }

      NText {
        Layout.fillWidth: true
        visible: editor.renameError !== ""
        text: editor.renameError
        color: HydraColor.mError
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
}
