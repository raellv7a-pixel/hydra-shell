pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property var gestures: ({})
  property bool editable: true
  property bool owned: false

  signal changed(string key, var value)

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property bool editableNow: root.editable && !root.owned
  readonly property var directions: [
    { key: "up", labelKey: "studioFields.ui.input.directionUp", icon: "arrow-up" },
    { key: "down", labelKey: "studioFields.ui.input.directionDown", icon: "arrow-down" },
    { key: "left", labelKey: "studioFields.ui.input.directionLeft", icon: "arrow-left" },
    { key: "right", labelKey: "studioFields.ui.input.directionRight", icon: "arrow-right" }
  ]
  readonly property var fingerGroups: [
    { key: "three_finger", titleKey: "studioFields.ui.input.gesturesThree", descriptionKey: "studioFields.ui.input.gesturesThreeDescription", defaults: { up: "workspaces", down: "workspaces", left: "workspaces", right: "workspaces" } },
    { key: "four_finger", titleKey: "studioFields.ui.input.gesturesFour", descriptionKey: "studioFields.ui.input.gesturesFourDescription", defaults: { up: "overview", down: "overview_spread", left: "none", right: "none" } }
  ]
  readonly property var choices: [
    { key: "none", labelKey: "studioFields.choices.none" },
    { key: "workspaces", labelKey: "studioFields.choices.workspaces" },
    { key: "overview", labelKey: "studioFields.choices.overview" },
    { key: "overview_spread", labelKey: "studioFields.choices.overview_spread" }
  ]
  readonly property bool hasOverrides: {
    const table = root.gestures && typeof root.gestures === "object" ? root.gestures : ({});
    for (const group of root.fingerGroups) {
      const values = table[group.key];
      if (!values || typeof values !== "object")
        continue;
      for (const direction of root.directions) {
        if (values[direction.key] !== undefined)
          return true;
      }
    }
    return false;
  }

  function trOr(key, fallback) {
    return I18n.hasTranslation(key) ? I18n.tr(key) : fallback;
  }

  function groupValue(groupKey, direction) {
    const group = root.gestures ? root.gestures[groupKey] : undefined;
    return group && typeof group === "object" && group[direction] !== undefined ? group[direction] : undefined;
  }

  function effectiveValue(group, direction) {
    const value = root.groupValue(group.key, direction);
    return value !== undefined ? value : group.defaults[direction];
  }

  function choiceModel() {
    return root.choices.map(item => ({ key: item.key, name: root.trOr(item.labelKey, item.key) }));
  }

  function setValue(groupKey, direction, value) {
    root.changed(groupKey + "." + direction, value === groupDefaultsValue(groupKey, direction) ? undefined : value);
  }

  function groupDefaultsValue(groupKey, direction) {
    const group = root.fingerGroups.find(item => item.key === groupKey);
    return group ? group.defaults[direction] : undefined;
  }

  function resetAll() {
    const table = root.gestures && typeof root.gestures === "object" ? root.gestures : ({});
    for (const group of root.fingerGroups) {
      const values = table[group.key];
      if (!values || typeof values !== "object")
        continue;
      for (const direction of root.directions) {
        if (values[direction.key] !== undefined)
          root.changed(group.key + "." + direction.key, undefined);
      }
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.owned
    text: I18n.tr("studioFields.ui.externallyManaged")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  UmbrielGeneralNote {
    Layout.fillWidth: true
    icon: "info-circle"
    text: I18n.tr("panels.umbriel.inputPeripherals.gestureScope")
  }

  UmbrielGeneralNote {
    Layout.fillWidth: true
    icon: "restore"
    text: I18n.tr("panels.umbriel.inputPeripherals.gestureDefaultsNote")
  }

  NButton {
    Layout.alignment: Qt.AlignLeft
    visible: root.hasOverrides
    text: I18n.tr("panels.umbriel.inputPeripherals.gestureResetAll")
    icon: "restore"
    outlined: true
    enabled: root.editableNow
    onClicked: root.resetAll()
  }

  Repeater {
    model: root.fingerGroups
    delegate: ColumnLayout {
      id: fingerGroup
      required property var modelData
      Layout.fillWidth: true
      spacing: Style.marginM

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: root.trOr(fingerGroup.modelData.titleKey, fingerGroup.modelData.key)
          color: HydraColor.mPrimary
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          text: root.trOr(fingerGroup.modelData.descriptionKey, "")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      GridLayout {
        Layout.fillWidth: true
        columns: width >= Math.round(760 * Style.uiScaleRatio) ? 4 : (width >= Math.round(380 * Style.uiScaleRatio) ? 2 : 1)
        columnSpacing: Style.marginM
        rowSpacing: Style.marginM

        Repeater {
          model: root.directions
          delegate: ColumnLayout {
            id: directionCell
            required property var modelData
            Layout.fillWidth: true
            spacing: Style.marginXS

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS
              NIcon {
                icon: directionCell.modelData.icon
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeM
                Accessible.ignored: true
              }
              NText {
                Layout.fillWidth: true
                text: root.trOr(directionCell.modelData.labelKey, directionCell.modelData.key)
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeS
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
              NIconButton {
                visible: root.groupValue(fingerGroup.modelData.key, directionCell.modelData.key) !== undefined
                baseSize: Style.baseWidgetSize * 0.7
                icon: "restore"
                tooltipText: I18n.tr("studioFields.ui.restoreDefault")
                enabled: root.editableNow && !root.owned
                onClicked: root.changed(fingerGroup.modelData.key + "." + directionCell.modelData.key, undefined)
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.marginS
              enabled: root.editableNow

              NComboBox {
                Layout.fillWidth: true
                minimumWidth: Math.round(140 * Style.uiScaleRatio)
                label: ""
                description: ""
                model: root.choiceModel()
                currentKey: root.effectiveValue(fingerGroup.modelData, directionCell.modelData.key)
                Accessible.name: I18n.tr("studioFields.ui.input.gestureCell", {
                  "fingers": root.trOr(fingerGroup.modelData.titleKey, fingerGroup.modelData.key),
                  "direction": root.trOr(directionCell.modelData.labelKey, directionCell.modelData.key)
                })
                onSelected: key => root.setValue(fingerGroup.modelData.key, directionCell.modelData.key, key)
              }
            }
          }
        }
      }
    }
  }
}
