import QtQuick
import qs.Commons
import qs.Widgets

// Optional boolean field: undefined inherits/defaults, true enables, false disables.
NComboBox {
  id: root

  property var optionValue: undefined
  signal optionEdited(var value)

  label: ""
  description: ""
  model: [
    {
      key: "default",
      name: I18n.tr("studioRules.option-default")
    },
    {
      key: "on",
      name: I18n.tr("studioRules.option-on")
    },
    {
      key: "off",
      name: I18n.tr("studioRules.option-off")
    }
  ]
  currentKey: optionValue === true ? "on" : optionValue === false ? "off" : "default"
  onSelected: key => root.optionEdited(key === "default" ? undefined : key === "on")
}
