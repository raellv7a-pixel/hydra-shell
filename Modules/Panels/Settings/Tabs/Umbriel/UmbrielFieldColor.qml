pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: root

  property var field
  property bool expanded: false

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property string cssValue: {
    if (!field) return "";
    const parsed = Schema.parseColorCss(field.effectiveValue);
    return parsed ? Schema.formatCssColor(parsed.r, parsed.g, parsed.b, parsed.a) : "#000000ff";
  }
  readonly property var parsed: Schema.parseColorCss(root.cssValue) || ({ r: 0, g: 0, b: 0, a: 255 })

  function emitColor(r, g, b, a) {
    if (!root.field) return;
    root.field.edited(Schema.formatCssColor(r, g, b, a));
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    Rectangle {
      Layout.preferredWidth: Math.round(38 * Style.uiScaleRatio)
      Layout.preferredHeight: Layout.preferredWidth
      radius: Style.iRadiusM
      color: Schema.qmlColor(root.cssValue)
      border.color: HydraColor.mOutline
      border.width: Style.borderS
      Accessible.ignored: true
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioFields.ui.colorCurrent", { "value": root.cssValue.toUpperCase() })
        family: Settings.data.ui.fontFixed
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        elide: Text.ElideRight
      }
    }

    NButton {
      text: root.expanded ? I18n.tr("studioFields.ui.closeColorEditor") : I18n.tr("studioFields.ui.editColor")
      outlined: !root.expanded
      onClicked: root.expanded = !root.expanded
    }
  }

  Loader {
    Layout.fillWidth: true
    active: root.expanded
    sourceComponent: colorEditorComponent
  }

  Component {
    id: colorEditorComponent
    ColumnLayout {
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginM

      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.colorRed")
        description: I18n.tr("studioFields.ui.colorChannelDescription")
        from: 0
        to: 255
        stepSize: 1
        value: root.parsed.r
        text: String(Math.round(value))
        onMoved: value => root.emitColor(Math.round(value), root.parsed.g, root.parsed.b, root.parsed.a)
      }
      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.colorGreen")
        description: ""
        from: 0
        to: 255
        stepSize: 1
        value: root.parsed.g
        text: String(Math.round(value))
        onMoved: value => root.emitColor(root.parsed.r, Math.round(value), root.parsed.b, root.parsed.a)
      }
      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.colorBlue")
        description: ""
        from: 0
        to: 255
        stepSize: 1
        value: root.parsed.b
        text: String(Math.round(value))
        onMoved: value => root.emitColor(root.parsed.r, root.parsed.g, Math.round(value), root.parsed.a)
      }
      NValueSlider {
        Layout.fillWidth: true
        label: I18n.tr("studioFields.ui.colorOpacity")
        description: ""
        from: 0
        to: 100
        stepSize: 1
        value: Math.round(root.parsed.a / 255 * 100)
        text: Math.round(value) + "%"
        onMoved: value => root.emitColor(root.parsed.r, root.parsed.g, root.parsed.b, Math.round(value * 255 / 100))
      }
    }
  }
}
