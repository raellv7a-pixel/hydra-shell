pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property var value
  property bool editable: true
  property bool owned: false

  signal edited(var value)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var defaults: ["minimize", "maximize", "close"]
  readonly property var choices: ["minimize", "maximize", "close"]
  readonly property var current: Array.isArray(root.value) ? root.value.map(String) : root.defaults.slice()
  readonly property var remaining: root.choices.filter(choice => root.current.indexOf(choice) === -1)
  readonly property bool editableNow: root.editable && !root.owned

  function choiceName(value) {
    for (const token of Schema.choiceTokens("appearance.title_bar.buttons", value)) {
      const key = "studioFields.choices." + token;
      if (I18n.hasTranslation(key)) return I18n.tr(key);
    }
    return Schema.humanize(value);
  }

  function emitList(list) {
    if (JSON.stringify(list) === JSON.stringify(root.defaults))
      root.edited(undefined);
    else
      root.edited(list);
  }

  function move(index, delta) {
    const list = root.current.slice();
    const target = index + delta;
    if (target < 0 || target >= list.length) return;
    const item = list[index];
    list[index] = list[target];
    list[target] = item;
    root.emitList(list);
  }

  function remove(index) {
    const list = root.current.slice();
    list.splice(index, 1);
    root.emitList(list);
  }

  function add(name) {
    if (!name || root.current.indexOf(name) !== -1) return;
    const list = root.current.slice();
    list.push(name);
    root.emitList(list);
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    NLabel {
      Layout.fillWidth: true
      label: I18n.tr("studioFields.labels.buttons")
      description: I18n.tr("studioFields.ui.appearance.buttonsOrderDescription")
    }

    NIconButton {
      visible: root.value !== undefined
      Layout.alignment: Qt.AlignTop
      baseSize: Style.baseWidgetSize * 0.8
      icon: "restore"
      tooltipText: I18n.tr("studioFields.ui.restoreDefault")
      enabled: root.editableNow
      onClicked: root.edited(undefined)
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

  NText {
    Layout.fillWidth: true
    visible: root.current.length === 0
    text: I18n.tr("studioFields.ui.appearance.noButtons")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS
    enabled: root.editableNow

    Repeater {
      model: root.current
      delegate: RowLayout {
        id: buttonRow
        required property var modelData
        required property int index
        Layout.fillWidth: true
        spacing: Style.marginS

        NText {
          Layout.preferredWidth: Math.round(24 * Style.uiScaleRatio)
          text: String(buttonRow.index + 1)
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          horizontalAlignment: Text.AlignRight
        }

        NText {
          Layout.fillWidth: true
          text: root.choiceName(buttonRow.modelData)
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NIconButton {
          icon: "arrow-up"
          tooltipText: I18n.tr("studioFields.ui.appearance.moveButtonUp")
          enabled: buttonRow.index > 0
          onClicked: root.move(buttonRow.index, -1)
        }
        NIconButton {
          icon: "arrow-down"
          tooltipText: I18n.tr("studioFields.ui.appearance.moveButtonDown")
          enabled: buttonRow.index < root.current.length - 1
          onClicked: root.move(buttonRow.index, 1)
        }
        NIconButton {
          icon: "trash"
          tooltipText: I18n.tr("studioFields.ui.appearance.removeButton")
          onClicked: root.remove(buttonRow.index)
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.remaining.length > 0

      Repeater {
        model: root.remaining
        delegate: NButton {
          required property var modelData
          text: root.choiceName(modelData)
          icon: "plus"
          outlined: true
          onClicked: root.add(modelData)
        }
      }
    }
  }
}
