pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns

// Guided per-rule border and shader effects. Every value is optional and shows
// whether it inherits the global appearance or overrides it for this rule.
ColumnLayout {
  id: root

  property var rule: ({})
  property var draft: ({})
  property bool editable: true

  signal changed(var updatedRule)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  spacing: Style.marginL

  readonly property bool globalUnfocusedEffect: !!(root.draft && root.draft.effects && root.draft.effects.border_unfocused === true)
  readonly property bool unfocusedEffectCustom: typeof (root.rule ? root.rule.border_effect_unfocused : undefined) === "boolean"
  readonly property bool unfocusedEffect: root.unfocusedEffectCustom ? root.rule.border_effect_unfocused === true : root.globalUnfocusedEffect
  readonly property string unfocusedStateText: {
    const label = root.unfocusedEffect ? I18n.tr("studioRules.option-on") : I18n.tr("studioRules.option-off");
    if (root.unfocusedEffectCustom)
      return I18n.tr("panels.umbriel.studioReview.rule.state-custom") + " (" + label + ")";
    return I18n.tr("panels.umbriel.studioReview.rule.state-inherited", { "value": label });
  }

  readonly property var colorFields: [
    {
      "key": "border_color_focused",
      "labelKey": "panels.umbriel.studioReview.rule.border-color-focused",
      "descriptionKey": "panels.umbriel.studioReview.rule.border-color-focused-description"
    },
    {
      "key": "border_color_unfocused",
      "labelKey": "panels.umbriel.studioReview.rule.border-color-unfocused",
      "descriptionKey": "panels.umbriel.studioReview.rule.border-color-unfocused-description"
    },
    {
      "key": "border_color_outer",
      "labelKey": "panels.umbriel.studioReview.rule.border-color-outer",
      "descriptionKey": "panels.umbriel.studioReview.rule.border-color-outer-description"
    }
  ]
  readonly property var numberFields: [
    {
      "key": "border_width",
      "labelKey": "panels.umbriel.studioReview.rule.border-width",
      "descriptionKey": "panels.umbriel.studioReview.rule.border-width-description"
    },
    {
      "key": "outer_border_width",
      "labelKey": "panels.umbriel.studioReview.rule.outer-border-width",
      "descriptionKey": "panels.umbriel.studioReview.rule.outer-border-width-description"
    },
    {
      "key": "corner_radius",
      "labelKey": "panels.umbriel.studioReview.rule.corner-radius",
      "descriptionKey": "panels.umbriel.studioReview.rule.corner-radius-description"
    }
  ]
  readonly property var effectFields: [
    {
      "key": "border_effect",
      "labelKey": "panels.umbriel.studioReview.rule.border-effect",
      "descriptionKey": "panels.umbriel.studioReview.rule.border-effect-description"
    },
    {
      "key": "window_effect",
      "labelKey": "panels.umbriel.studioReview.rule.window-effect",
      "descriptionKey": "panels.umbriel.studioReview.rule.window-effect-description"
    },
    {
      "key": "backdrop_effect",
      "labelKey": "panels.umbriel.studioReview.rule.backdrop-effect",
      "descriptionKey": "panels.umbriel.studioReview.rule.backdrop-effect-description"
    }
  ]

  function apply(key, value) {
    if (!root.editable || !key)
      return;
    const next = Studio.updated(root.rule, key, value);
    root.changed(Patterns.pruneTables(next));
  }

  function effectField(key) {
    const state = Patterns.borderEffectState(root.rule, key);
    return {
      "descriptor": { "path": "window_rule[]." + key },
      "effectiveValue": state.value,
      "hasValue": state.custom,
      "fallback": undefined,
      "edited": function (value) {
        root.apply(key, value);
      }
    };
  }

  function effectStateText(key) {
    const state = Patterns.borderEffectState(root.rule, key);
    if (!state.custom)
      return I18n.tr("panels.umbriel.studioReview.rule.effect-inherited");
    if (state.off)
      return I18n.tr("panels.umbriel.studioReview.rule.effect-off");
    return I18n.tr("panels.umbriel.studioReview.rule.effect-custom", { "value": state.value });
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.studioReview.rule.appearance-title")
    pointSize: Style.fontSizeM
    font.weight: Style.fontWeightMedium
    color: HydraColor.mOnSurface
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("panels.umbriel.studioReview.rule.appearance-description")
    pointSize: Style.fontSizeS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    model: root.colorFields

    delegate: UmbrielRuleColorField {
      required property var modelData

      Layout.fillWidth: true
      rule: root.rule
      draft: root.draft
      editable: root.editable
      fieldKey: modelData.key
      label: I18n.tr(modelData.labelKey)
      description: I18n.tr(modelData.descriptionKey)
      onChanged: (key, value) => root.apply(key, value)
    }
  }

  Repeater {
    model: root.numberFields

    delegate: UmbrielRuleNumberField {
      required property var modelData

      Layout.fillWidth: true
      rule: root.rule
      draft: root.draft
      editable: root.editable
      fieldKey: modelData.key
      label: I18n.tr(modelData.labelKey)
      description: I18n.tr(modelData.descriptionKey)
      from: 0
      to: 100
      onChanged: (key, value) => root.apply(key, value)
    }
  }

  Repeater {
    model: root.effectFields

    delegate: ColumnLayout {
      id: effectRow
      required property var modelData

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS

      NText {
        Layout.fillWidth: true
        text: I18n.tr(effectRow.modelData.labelKey)
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightMedium
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr(effectRow.modelData.descriptionKey)
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NText {
          Layout.fillWidth: true
          text: root.effectStateText(effectRow.modelData.key)
          pointSize: Style.fontSizeS
          color: Patterns.borderEffectState(root.rule, effectRow.modelData.key).custom
            ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NButton {
          visible: root.editable && Patterns.borderEffectState(root.rule, effectRow.modelData.key).custom
          fontSize: Style.fontSizeS
          fontWeight: Style.fontWeightMedium
          icon: "restore"
          outlined: true
          text: I18n.tr("panels.umbriel.studioReview.rule.reset-global")
          onClicked: root.apply(effectRow.modelData.key, undefined)
        }
      }

      UmbrielFieldEffect {
        Layout.fillWidth: true
        enabled: root.editable
        field: root.effectField(effectRow.modelData.key)
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginXS

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.studioReview.rule.border-effect-unfocused")
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      color: HydraColor.mOnSurface
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("panels.umbriel.studioReview.rule.border-effect-unfocused-description")
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: root.unfocusedStateText
        pointSize: Style.fontSizeS
        color: root.unfocusedEffectCustom ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NButton {
        visible: root.editable && root.unfocusedEffectCustom
        fontSize: Style.fontSizeS
        fontWeight: Style.fontWeightMedium
        icon: "restore"
        outlined: true
        text: I18n.tr("panels.umbriel.studioReview.rule.reset-global")
        onClicked: root.apply("border_effect_unfocused", undefined)
      }
    }

    UmbrielRuleTriState {
      Layout.fillWidth: true
      enabled: root.editable
      optionValue: root.rule ? root.rule.border_effect_unfocused : undefined
      onOptionEdited: value => root.apply("border_effect_unfocused", value)
    }
  }
}
