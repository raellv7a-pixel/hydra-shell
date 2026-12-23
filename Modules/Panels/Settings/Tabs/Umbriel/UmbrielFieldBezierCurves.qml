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
    !(typeof store.isOwned === "function" && (store.isOwned("animation.beziers") || store.isOwned("animation")))
  readonly property var committedAnimation: {
    const committed = root.store.committed;
    const animation = committed && committed.animation;
    return animation && typeof animation === "object" && !Array.isArray(animation) ? animation : ({});
  }
  readonly property string namesSignature: {
    const map = root.draft.animation && root.draft.animation.beziers;
    return map && typeof map === "object" ? Object.keys(map).join("\u0001") : "";
  }

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: root.syncNames()
  onNamesSignatureChanged: root.syncNames()

  function syncNames() {
    const map = root.draft.animation && root.draft.animation.beziers;
    const next = map && typeof map === "object" ? Object.keys(map) : [];
    if (JSON.stringify(next) !== JSON.stringify(root.names))
      root.names = next;
    if (root.expandedName !== "" && next.indexOf(root.expandedName) === -1)
      root.expandedName = "";
    if (root.confirmName !== "" && next.indexOf(root.confirmName) === -1)
      root.confirmName = "";
  }

  function curveValues(name) {
    const map = root.draft.animation && root.draft.animation.beziers;
    const value = map ? map[name] : undefined;
    return Array.isArray(value) && value.length === 4 ? value.map(Number) : [0.25, 0.1, 0.25, 1.0];
  }

  function savedCurveValues(name) {
    const map = root.committedAnimation.beziers;
    const value = map && typeof map === "object" ? map[name] : undefined;
    if (!Array.isArray(value) || value.length !== 4)
      return null;
    const parsed = value.map(Number);
    return parsed.every(Number.isFinite) ? parsed : null;
  }

  function references(name) {
    return Animation.countCurveReferences(root.draft, name);
  }

  function nameError(reason) {
    const key = "studioFields.ui.curve.error_" + reason;
    return I18n.hasTranslation(key) ? I18n.tr(key) : I18n.tr("studioFields.ui.curve.error_generic");
  }

  function addCurve() {
    if (!root.editableNow) return;
    const name = String(addInput.text || "").trim();
    const reason = Animation.validCurveName(name, root.draft, "");
    if (reason !== "") {
      root.error = root.nameError(reason);
      return;
    }
    root.error = "";
    root.store.set("animation.beziers." + name, [0.25, 0.1, 0.25, 1.0]);
    root.expandedName = name;
    addInput.text = "";
  }

  function updateCurve(name, values) {
    if (!root.editableNow) return;
    const next = (Array.isArray(values) ? values : [0.25, 0.1, 0.25, 1.0]).map((value, index) => {
      const fallback = [0.25, 0.1, 0.25, 1.0][index];
      return Number.isFinite(Number(value)) ? Number(Number(value).toFixed(3)) : fallback;
    });
    root.store.set("animation.beziers." + name, next);
  }

  function removeCurve(name) {
    if (!root.editableNow) return;
    const paths = Animation.curveReferencePathsFor(root.draft, name);
    for (const path of paths)
      root.store.set(path, undefined);
    root.store.set("animation.beziers." + name, undefined);
    const map = root.draft.animation && root.draft.animation.beziers;
    if (map && typeof map === "object" && Object.keys(map).length === 0)
      root.store.set("animation.beziers", undefined);
    root.confirmName = "";
    root.error = "";
  }

  function renameCurve(oldName, rawName, editorRef) {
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
    const map = root.draft.animation && root.draft.animation.beziers;
    const value = map ? map[oldName] : undefined;
    const paths = Animation.curveReferencePathsFor(root.draft, oldName);
    root.store.set("animation.beziers." + name, Array.isArray(value) ? value : [0.25, 0.1, 0.25, 1.0]);
    for (const path of paths)
      root.store.set(path, name);
    root.store.set("animation.beziers." + oldName, undefined);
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
          if (text.trim() !== "") root.addCurve();
        }
      }

      NButton {
        Layout.alignment: Qt.AlignBottom
        text: I18n.tr("studioFields.ui.curve.addBezier")
        icon: "plus"
        enabled: addInput.text.trim() !== ""
        onClicked: root.addCurve()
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
      text: I18n.tr("studioFields.ui.curve.noBeziers")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  Repeater {
    model: root.names
    delegate: ColumnLayout {
      id: curveCard
      required property var modelData
      readonly property bool expanded: root.expandedName === modelData
      readonly property int refCount: root.references(modelData)
      Layout.fillWidth: true
      spacing: Style.marginM

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: curveHeader.implicitHeight + Style.margin2L
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow

        ColumnLayout {
          id: curveHeader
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
                text: curveCard.modelData
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeM
                font.weight: Style.fontWeightSemiBold
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                text: curveCard.refCount > 0
                  ? I18n.tr("studioFields.ui.curve.usedBy", { "count": String(curveCard.refCount) })
                  : I18n.tr("studioFields.ui.curve.bezierSummary")
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NButton {
              text: curveCard.expanded
                ? I18n.tr("studioFields.ui.curve.collapse")
                : I18n.tr("studioFields.ui.curve.expand")
              icon: curveCard.expanded ? "chevron-up" : "chevron-down"
              outlined: true
              enabled: root.editableNow
              onClicked: root.expandedName = curveCard.expanded ? "" : curveCard.modelData
            }

            NIconButton {
              icon: "trash"
              tooltipText: I18n.tr("studioFields.ui.curve.removeCurve")
              enabled: root.editableNow
              onClicked: {
                if (curveCard.refCount > 0 && root.confirmName !== curveCard.modelData)
                  root.confirmName = curveCard.modelData;
                else
                  root.removeCurve(curveCard.modelData);
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            visible: root.confirmName === curveCard.modelData
            spacing: Style.marginM

            NText {
              Layout.fillWidth: true
              text: I18n.tr("studioFields.ui.curve.confirmRemove", { "count": String(curveCard.refCount) })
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
              onClicked: root.removeCurve(curveCard.modelData)
            }
          }
        }
      }

      Loader {
        Layout.fillWidth: true
        active: curveCard.expanded
        enabled: root.editableNow
        sourceComponent: curveEditorComponent
        onLoaded: {
          if (item)
            item.curveName = curveCard.modelData;
        }
      }
    }
  }

  Component {
    id: curveEditorComponent
    ColumnLayout {
      id: editor
      property string curveName: ""
      property string renameError: ""
      readonly property var savedValues: root.savedCurveValues(editor.curveName)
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
        kind: "bezier"
        values: root.curveValues(editor.curveName)
        savedValues: editor.savedValues
        editable: root.editableNow
        onEdited: values => root.updateCurve(editor.curveName, values)
      }

      UmbrielFieldBezierControls {
        values: root.curveValues(editor.curveName)
        savedValues: editor.savedValues
        editable: root.editableNow
        onChanged: values => root.updateCurve(editor.curveName, values)
      }

      UmbrielFieldTextValue {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.curve.renameLabel")
        description: I18n.tr("studioFields.ui.curve.renameDescription")
        value: editor.curveName
        emptyRemoves: true
        onCommitted: value => {
          if (!root.renameCurve(editor.curveName, value === undefined ? "" : String(value), editor))
            text = editor.curveName;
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
