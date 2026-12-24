pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielRulePatterns.js" as Patterns

// Guided numeric rule appearance value (border width, outer width, corner
// radius). Unset values inherit the global appearance setting.
ColumnLayout {
  id: root

  property var rule: ({})
  property var draft: ({})
  property string fieldKey: ""
  property string label: ""
  property string description: ""
  property real from: 0
  property real to: 100
  property bool editable: true

  signal changed(string key, var value)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginXXS

  readonly property var state: Patterns.borderNumberState(root.rule, root.draft, root.fieldKey)
  readonly property bool custom: root.state.custom
  readonly property bool valid: root.state.valid
  readonly property string stateText: {
    if (!root.valid)
      return I18n.tr("panels.umbriel.studioReview.rule.state-number-invalid", {
                       "value": String(root.state.inherited)
                     });
    if (root.custom)
      return I18n.tr("panels.umbriel.studioReview.rule.state-number-custom", {
                       "value": String(root.state.effective)
                     });
    return I18n.tr("panels.umbriel.studioReview.rule.state-number-inherited", {
                     "value": String(root.state.inherited)
                   });
  }

  NValueSlider {
    enabled: root.editable
    Layout.fillWidth: true
    label: root.label
    description: root.description
    from: root.from
    to: root.to
    stepSize: 1
    value: root.state.effective
    text: String(Math.round(value)) + " px"
    onMoved: value => {
      if (root.editable)
        root.changed(root.fieldKey, Math.round(value));
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      text: root.stateText
      pointSize: Style.fontSizeS
      color: !root.valid ? HydraColor.mError : root.custom ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      visible: root.custom && root.editable
      fontSize: Style.fontSizeS
      fontWeight: Style.fontWeightMedium
      icon: "restore"
      outlined: true
      text: I18n.tr("panels.umbriel.studioReview.rule.reset-global")
      onClicked: root.changed(root.fieldKey, undefined)
    }
  }
}
