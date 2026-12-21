pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns

// One layer rule row with lazy editor and schema-driven advanced fields.
Item {
  id: root

  property var rule: ({})
  property int entryIndex: -1
  property bool expanded: false
  property bool first: false
  property bool last: false
  property bool advancedOpen: false

  readonly property var matchData: rule.match && typeof rule.match === "object" && !Array.isArray(rule.match) ? rule.match : ({})

  signal changed(var updatedRule)
  signal removed()
  signal moveRequested(int delta)
  signal toggleRequested()

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: contentColumn.implicitHeight + Style.margin2M

  onExpandedChanged: {
    if (!root.expanded)
      root.advancedOpen = false;
  }

  function hasMatchKey(key) {
    return Object.prototype.hasOwnProperty.call(root.matchData, key);
  }

  function layerName(layer) {
    switch (layer) {
    case "background":
      return I18n.tr("studioRules.layer-layer-background");
    case "bottom":
      return I18n.tr("studioRules.layer-layer-bottom");
    case "top":
      return I18n.tr("studioRules.layer-layer-top");
    case "overlay":
      return I18n.tr("studioRules.layer-layer-overlay");
    default:
      return String(layer);
    }
  }

  function namespaceTitle() {
    if (!root.hasMatchKey("namespace"))
      return I18n.tr("studioRules.layer-title-all");
    const value = Patterns.decodedLiteral(root.matchData.namespace);
    if (value === null || value === "")
      return I18n.tr("studioRules.layer-title-custom");
    return I18n.tr("studioRules.layer-title-namespace", {
                     "namespace": value
                   });
  }

  function criteriaSummary() {
    const parts = [];
    if (root.hasMatchKey("layer")) {
      parts.push(I18n.tr("studioRules.layer-summary-layer", {
                           "layer": root.layerName(root.matchData.layer)
                         }));
    } else {
      parts.push(I18n.tr("studioRules.layer-summary-all"));
    }
    const known = (root.hasMatchKey("namespace") ? 1 : 0) + (root.hasMatchKey("layer") ? 1 : 0);
    if (known < Object.keys(root.matchData).length)
      parts.push(I18n.tr("studioRules.layer-summary-other"));
    return parts.join(" · ");
  }

  function effectsSummary() {
    const parts = [];
    if (typeof root.rule.dim_behind === "number")
      parts.push(I18n.tr("studioRules.layer-summary-dim", {
                           "value": String(Math.round(root.rule.dim_behind * 100))
                         }));
    if (root.rule.blur === true)
      parts.push(I18n.tr("studioRules.layer-summary-blur"));
    if (root.rule.blur_popups === true)
      parts.push(I18n.tr("studioRules.layer-summary-blur-popups"));
    if (root.rule.blur_optimized === false)
      parts.push(I18n.tr("studioRules.layer-summary-live-blur"));
    if (root.rule.block_capture === true)
      parts.push(I18n.tr("studioRules.layer-summary-capture"));
    if (parts.length === 0)
      return Patterns.hasEffects(root.rule) ? I18n.tr("studioRules.layer-summary-advanced") : I18n.tr("studioRules.layer-summary-none");
    return parts.join(" · ");
  }

  function applyMatch(key, value) {
    let next = Studio.updated(root.rule, "match." + key, value);
    root.changed(Patterns.pruneTables(next));
  }

  function applyEffect(key, value) {
    let next = Studio.updated(root.rule, key, value);
    root.changed(Patterns.pruneTables(next));
  }

  function layerKey() {
    const value = root.matchData.layer;
    return typeof value === "string" && ["background", "bottom", "top", "overlay"].indexOf(value) !== -1 ? value : "any";
  }

  Rectangle {
    anchors.fill: parent
    radius: Style.iRadiusM
    color: root.expanded ? HydraColor.mSurfaceContainerLow : rowHover.hovered ? HydraColor.mSurfaceContainerHigh : HydraColor.mSurfaceContainerLow
    Behavior on color {
      enabled: !HydraColor.isTransitioning
      ColorAnimation { duration: rowHover.hovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
    }
  }

  HoverHandler { id: rowHover }

  ColumnLayout {
    id: contentColumn
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS
        NText {
          Layout.fillWidth: true
          text: root.namespaceTitle()
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          text: root.criteriaSummary() + " · " + root.effectsSummary()
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NIconButton {
        icon: "arrow-up"
        tooltipText: I18n.tr("studioRules.move-up")
        baseSize: Style.baseWidgetSize * 0.8
        enabled: !root.first
        onClicked: root.moveRequested(-1)
      }
      NIconButton {
        icon: "arrow-down"
        tooltipText: I18n.tr("studioRules.move-down")
        baseSize: Style.baseWidgetSize * 0.8
        enabled: !root.last
        onClicked: root.moveRequested(1)
      }
      NButton {
        icon: root.expanded ? "chevron-up" : "pencil"
        text: root.expanded ? I18n.tr("studioRules.close-editor") : I18n.tr("studioRules.edit")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.toggleRequested()
      }
      NButton {
        icon: "trash"
        text: I18n.tr("studioRules.remove")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mError
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mError
        onClicked: root.removed()
      }
    }

    Loader {
      id: bodyLoader
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      active: root.expanded
      visible: active
      asynchronous: true
      sourceComponent: ColumnLayout {
        width: bodyLoader.width
        spacing: Style.marginL

        NText {
          Layout.fillWidth: true
          visible: !Patterns.hasCriteria(root.rule)
          text: I18n.tr("studioRules.layer-no-criteria-warning")
          pointSize: Style.fontSizeS
          color: HydraColor.mError
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          visible: Patterns.hasCriteria(root.rule) && !Patterns.hasEffects(root.rule)
          text: I18n.tr("studioRules.layer-no-effects-hint")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        UmbrielRuleNamespacePicker {
          value: root.hasMatchKey("namespace") ? root.matchData.namespace : ""
          onPicked: namespace => root.applyMatch("namespace", Patterns.exactPattern(namespace))
        }

        NButton {
          Layout.fillWidth: true
          visible: root.hasMatchKey("namespace")
          icon: "x"
          text: I18n.tr("studioRules.layer-namespace-clear")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.applyMatch("namespace", undefined)
        }

        NComboBox {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layer-layer-label")
          description: I18n.tr("studioRules.layer-layer-description")
          model: [
            {
              key: "any",
              name: I18n.tr("studioRules.layer-layer-any")
            },
            {
              key: "background",
              name: I18n.tr("studioRules.layer-layer-background")
            },
            {
              key: "bottom",
              name: I18n.tr("studioRules.layer-layer-bottom")
            },
            {
              key: "top",
              name: I18n.tr("studioRules.layer-layer-top")
            },
            {
              key: "overlay",
              name: I18n.tr("studioRules.layer-layer-overlay")
            }
          ]
          currentKey: root.layerKey()
          onSelected: key => root.applyMatch("layer", key === "any" ? undefined : key)
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.layer-effects-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightMedium
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioRules.layer-effects-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        UmbrielRuleTriState {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layer-blur-label")
          description: I18n.tr("studioRules.layer-blur-description")
          optionValue: root.rule.blur
          onOptionEdited: value => root.applyEffect("blur", value)
        }

        UmbrielRuleTriState {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layer-blur-popups-label")
          description: I18n.tr("studioRules.layer-blur-popups-description")
          optionValue: root.rule.blur_popups
          onOptionEdited: value => root.applyEffect("blur_popups", value)
        }

        UmbrielRuleTriState {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layer-blur-optimized-label")
          description: I18n.tr("studioRules.layer-blur-optimized-description")
          optionValue: root.rule.blur_optimized
          onOptionEdited: value => root.applyEffect("blur_optimized", value)
        }

        UmbrielRuleTriState {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layer-block-capture-label")
          description: I18n.tr("studioRules.layer-block-capture-description")
          optionValue: root.rule.block_capture
          onOptionEdited: value => root.applyEffect("block_capture", value)
        }

        NToggle {
          Layout.fillWidth: true
          label: I18n.tr("studioRules.layer-dim-toggle-label")
          description: I18n.tr("studioRules.layer-dim-toggle-description")
          checked: typeof root.rule.dim_behind === "number"
          onToggled: checked => root.applyEffect("dim_behind", checked ? 0.25 : undefined)
        }

        NValueSlider {
          Layout.fillWidth: true
          visible: typeof root.rule.dim_behind === "number"
          label: I18n.tr("studioRules.layer-dim-label")
          description: I18n.tr("studioRules.layer-dim-description")
          from: 0
          to: 1
          stepSize: 0.05
          value: typeof root.rule.dim_behind === "number" ? root.rule.dim_behind : 0
          text: Math.round(value * 100) + "%"
          onMoved: value => root.applyEffect("dim_behind", Math.round(value * 100) / 100)
        }

        NButton {
          Layout.fillWidth: true
          icon: "adjustments"
          text: root.advancedOpen ? I18n.tr("studioRules.rule-advanced-hide") : I18n.tr("studioRules.rule-advanced-show")
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurfaceVariant
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.advancedOpen = !root.advancedOpen
        }

        Loader {
          id: advancedLoader
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          active: root.expanded && root.advancedOpen
          visible: active
          asynchronous: true
          sourceComponent: ColumnLayout {
            width: advancedLoader.width
            spacing: Style.marginM

            NText {
              Layout.fillWidth: true
              text: I18n.tr("studioRules.layer-advanced-timing")
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            UmbrielStudioFields {
              path: "layer_rule[]"
              values: root.rule
              onEdited: (key, value) => root.applyEffect(key, value)
            }
          }
        }
      }
    }
  }
}
