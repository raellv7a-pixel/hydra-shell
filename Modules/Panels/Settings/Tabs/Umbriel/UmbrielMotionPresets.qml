pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielMotion.js" as Motion

ColumnLayout {
  id: root

  property int durationMs: 250
  property string curve: "easeout"
  property bool editable: true

  signal applied(int durationMs, string curve)

  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var presets: Motion.PRESETS

  NLabel {
    Layout.fillWidth: true
    label: I18n.tr("panels.umbriel.motion.presets.title")
    description: I18n.tr("panels.umbriel.motion.presets.description")
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginS

    Repeater {
      model: root.presets
      delegate: NButton {
        required property var modelData

        readonly property bool current: root.durationMs === modelData.duration &&
          String(root.curve || "").trim().toLowerCase() === modelData.curve.toLowerCase()

        text: {
          const label = I18n.tr("panels.umbriel.motion.presets." + modelData.key);
          const detail = String(modelData.curve || "").indexOf("spring:") === 0
            ? I18n.tr("panels.umbriel.motion.presets.detailSpring")
            : I18n.tr("panels.umbriel.motion.presets.detail", {
                "duration": String(modelData.duration)
              });
          return label + " · " + detail;
        }
        icon: current ? "check" : ""
        outlined: !current
        enabled: root.editable
        onClicked: root.applied(modelData.duration, modelData.curve)
      }
    }
  }

  NText {
    Layout.fillWidth: true
    visible: root.editable
    text: I18n.tr("panels.umbriel.motion.presets.inheritedNote")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeXS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: !root.editable
    text: I18n.tr("panels.umbriel.motion.presets.locked")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
