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

  property string previewState: "focused"

  readonly property var focusedColor: Patterns.borderColorState(root.rule, root.draft, "border_color_focused")
  readonly property var unfocusedColor: Patterns.borderColorState(root.rule, root.draft, "border_color_unfocused")
  readonly property var outerColor: Patterns.borderColorState(root.rule, root.draft, "border_color_outer")
  readonly property var innerWidth: Patterns.borderNumberState(root.rule, root.draft, "border_width")
  readonly property var outerWidth: Patterns.borderNumberState(root.rule, root.draft, "outer_border_width")
  readonly property var radiusState: Patterns.borderNumberState(root.rule, root.draft, "corner_radius")
  readonly property var borderEffect: Patterns.borderEffectState(root.rule, "border_effect")
  readonly property bool globalUnfocusedEffect: !!(root.draft && root.draft.effects && root.draft.effects.border_unfocused === true)
  readonly property bool unfocusedEffectCustom: typeof (root.rule ? root.rule.border_effect_unfocused : undefined) === "boolean"
  readonly property bool unfocusedEffect: root.unfocusedEffectCustom ? root.rule.border_effect_unfocused === true : root.globalUnfocusedEffect
  readonly property color previewBorderColor: root.qmlHex(root.previewState === "unfocused" ? root.unfocusedColor.effective : root.focusedColor.effective)
  readonly property color previewOuterColor: root.qmlHex(root.outerColor.effective)
  readonly property real previewInnerWidth: Math.max(0, Math.min(10, Number(root.innerWidth.effective) || 0))
  readonly property real previewOuterWidth: Math.round(Math.max(0, Math.min(10, root.outerWidth.effective)) * Style.uiScaleRatio)
  readonly property real previewRadius: Math.max(0, Math.min(40, Number(root.radiusState.effective) || 0)) * Style.uiScaleRatio
  readonly property string previewEffectLabel: {
    if (root.previewState === "unfocused" && !root.unfocusedEffect)
      return "";
    if (root.borderEffect.custom)
      return root.borderEffect.effective;
    const inherited = root.draft.effects && root.draft.effects.border;
    return inherited && inherited !== "off" ? inherited : "";
  }
  readonly property string previewValueText: I18n.tr("panels.umbriel.studioReview.rule.preview-values", {
    "state": root.previewState === "unfocused"
      ? I18n.tr("panels.umbriel.studioReview.rule.preview-unfocused")
      : I18n.tr("panels.umbriel.studioReview.rule.preview-focused"),
    "color": (root.previewState === "unfocused" ? root.unfocusedColor.effective : root.focusedColor.effective).toUpperCase(),
    "width": String(root.innerWidth.effective),
    "radius": String(Math.round(root.radiusState.effective))
  })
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

  function parseHex(value) {
    let text = String(value || "").trim();
    if (text.charAt(0) === "#")
      text = text.slice(1);
    if (text.length === 6)
      text += "ff";
    if (!/^[0-9a-fA-F]{8}$/.test(text))
      return { "r": 0, "g": 0, "b": 0, "a": 255 };
    return {
      "r": parseInt(text.slice(0, 2), 16),
      "g": parseInt(text.slice(2, 4), 16),
      "b": parseInt(text.slice(4, 6), 16),
      "a": parseInt(text.slice(6, 8), 16)
    };
  }

  function qmlHex(value) {
    const parsed = root.parseHex(value);
    return Qt.rgba(parsed.r / 255, parsed.g / 255, parsed.b / 255, parsed.a / 255);
  }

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

  Rectangle {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: previewContent.implicitHeight + Style.margin2M
    radius: Luminous.radius
    color: HydraColor.mSurfaceContainerLow

    ColumnLayout {
      id: previewContent
      anchors.fill: parent
      anchors.margins: Style.marginM
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        text: I18n.tr("panels.umbriel.studioReview.rule.preview-illustrative")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Flow {
        Layout.fillWidth: true
        spacing: Style.marginS

        NButton {
          fontSize: Style.fontSizeS
          fontWeight: Style.fontWeightMedium
          text: I18n.tr("panels.umbriel.studioReview.rule.preview-focused")
          backgroundColor: root.previewState === "focused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
          textColor: root.previewState === "focused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
          hoverColor: root.previewState === "focused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
          textHoverColor: root.previewState === "focused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
          Accessible.checkable: true
          Accessible.checked: root.previewState === "focused"
          onClicked: root.previewState = "focused"
        }

        NButton {
          fontSize: Style.fontSizeS
          fontWeight: Style.fontWeightMedium
          text: I18n.tr("panels.umbriel.studioReview.rule.preview-unfocused")
          backgroundColor: root.previewState === "unfocused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
          textColor: root.previewState === "unfocused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
          hoverColor: root.previewState === "unfocused" ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
          textHoverColor: root.previewState === "unfocused" ? HydraColor.mOnPrimary : HydraColor.mOnSurface
          Accessible.checkable: true
          Accessible.checked: root.previewState === "unfocused"
          onClicked: root.previewState = "unfocused"
        }
      }

      Item {
        id: previewStage
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: Math.round(132 * Style.uiScaleRatio)

        readonly property real maxWindowWidth: Math.max(Math.round(110 * Style.uiScaleRatio),
                                                        previewStage.width - Style.marginL * 2 - root.previewOuterWidth * 2)
        readonly property real windowWidth: Math.min(Math.round(280 * Style.uiScaleRatio), maxWindowWidth)
        readonly property real windowHeight: Math.round(96 * Style.uiScaleRatio)

        Rectangle {
          anchors.centerIn: parent
          width: previewStage.windowWidth + root.previewOuterWidth * 2
          height: previewStage.windowHeight + root.previewOuterWidth * 2
          radius: root.previewRadius + root.previewOuterWidth
          color: "transparent"
          border.width: root.previewOuterWidth
          border.color: root.previewOuterColor
          visible: root.previewOuterWidth > 0
          Accessible.ignored: true
        }

        Rectangle {
          anchors.centerIn: parent
          width: previewStage.windowWidth
          height: previewStage.windowHeight
          radius: root.previewRadius
          color: HydraColor.mSurfaceContainerHigh
          border.width: Math.round(root.previewInnerWidth * Style.uiScaleRatio)
          border.color: root.previewBorderColor
          Accessible.ignored: true

          Behavior on border.color {
            enabled: Luminous.motion
            ColorAnimation { duration: Luminous.fast; easing.type: Easing.OutCubic }
          }

          NText {
            anchors.centerIn: parent
            width: parent.width - Style.margin2M
            horizontalAlignment: Text.AlignHCenter
            text: I18n.tr("panels.umbriel.studioReview.rule.preview-sample")
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }

      NText {
        Layout.fillWidth: true
        text: root.previewValueText
        family: Settings.data.ui.fontFixed
        pointSize: Style.fontSizeXS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      NText {
        Layout.fillWidth: true
        visible: root.previewEffectLabel !== ""
        text: I18n.tr("panels.umbriel.studioReview.rule.preview-effect", { "name": root.previewEffectLabel })
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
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
