pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "Studio.js" as Studio
import "UmbrielRulePatterns.js" as Patterns
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

// One window rule row. The summary and reorder controls stay cheap; the
// persistent demonstration, condition editor, guided stages and advanced
// schema fields are created only while the row is expanded.
Item {
  id: root

  property var rule: ({})
  property int entryIndex: -1
  property Flickable viewport
  property bool expanded: false
  property bool first: false
  property bool last: false
  property bool advancedOpen: false
  property bool conditionOpen: false
  property string stage: "behavior"
  property string highlightKey: ""
  property string highlightPath: ""
  property var allRules: []
  property var draft: ({})
  property bool _conditionTouched: false

  readonly property var matchData: rule.match && typeof rule.match === "object" && !Array.isArray(rule.match) ? rule.match : ({})
  readonly property var target: Patterns.ruleTarget(root.rule)
  readonly property string targetAppId: root.target.kind === "app" ? root.target.appId : ""
  readonly property string targetIconName: {
    if (root.target.kind !== "app" || root.target.appId === "")
      return "";
    try {
      if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup) {
        const entry = DesktopEntries.heuristicLookup(root.target.appId);
        if (entry && entry.icon)
          return String(entry.icon);
      }
    } catch (error) {}
    return "";
  }
  readonly property string targetFallbackIcon: {
    if (root.target.kind === "app")
      return "apps";
    if (root.target.kind === "output")
      return "device-desktop";
    if (root.target.kind === "layout")
      return "layout";
    if (root.target.kind === "all")
      return "window";
    if (root.target.kind === "title")
      return "window";
    return "adjustments";
  }
  readonly property string targetName: root.resolveTargetName()
  readonly property var stages: [
    {
      "key": "behavior",
      "labelKey": "studioRules.rule-stage-behavior",
      "icon": "adjustments"
    },
    {
      "key": "destination",
      "labelKey": "studioRules.rule-stage-destination",
      "icon": "map-pin"
    },
    {
      "key": "appearance",
      "labelKey": "studioRules.rule-stage-appearance",
      "icon": "palette"
    },
    {
      "key": "review",
      "labelKey": "studioRules.rule-stage-review",
      "icon": "checklist"
    }
  ]
  readonly property int stageIndex: {
    for (let index = 0; index < root.stages.length; index++) {
      if (root.stages[index].key === root.stage)
        return index;
    }
    return 0;
  }

  signal changed(var updatedRule)
  signal removed
  signal moveRequested(int delta)
  signal toggleRequested
  signal focusRuleRequested(int index)
  signal openScratchpadsRequested
  signal targetPicked(string appId, string label, string desktopId)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: contentColumn.implicitHeight + Style.margin2M

  onExpandedChanged: {
    if (!root.expanded) {
      root.advancedOpen = false;
      return;
    }
    if (!root._conditionTouched)
      root.conditionOpen = !root.hasMatchKey("app_id");
    root.revealSearch();
  }

  onHighlightKeyChanged: root.revealSearch()
  onHighlightPathChanged: root.revealSearch()

  Component.onCompleted: {
    if (root.expanded) {
      if (!root._conditionTouched)
        root.conditionOpen = !root.hasMatchKey("app_id");
      root.revealSearch();
    }
  }

  function hasMatchKey(key) {
    return Object.prototype.hasOwnProperty.call(root.matchData, key);
  }

  function resolveTargetName() {
    const info = root.target;
    if (info.kind === "app")
      return root.appLabel(info.appId);
    if (info.kind === "title")
      return info.text !== "" ? info.text : I18n.tr("studioRules.rule-demo-target-custom");
    if (info.kind === "output")
      return info.text;
    if (info.kind === "layout")
      return root.modeLabel(info.text);
    if (info.kind === "all")
      return I18n.tr("studioRules.rule-demo-target-all");
    return I18n.tr("studioRules.rule-demo-target-custom");
  }

  function modeLabel(mode) {
    switch (mode) {
    case "scrolling":
      return I18n.tr("studioRules.layout-mode-scrolling");
    case "dwindle":
      return I18n.tr("studioRules.layout-mode-dwindle");
    case "master":
      return I18n.tr("studioRules.layout-mode-master");
    case "stacking":
      return I18n.tr("studioRules.layout-mode-stacking");
    default:
      return String(mode);
    }
  }

  function appLabel(appId) {
    const id = String(appId || "");
    if (!id)
      return I18n.tr("studioRules.target-unknown-app");
    try {
      if (typeof DesktopEntries !== "undefined" && DesktopEntries.heuristicLookup) {
        const entry = DesktopEntries.heuristicLookup(id);
        if (entry && entry.name)
          return String(entry.name);
      }
    } catch (error) {}
    return CompositorService.getCleanAppName(id, "") || id;
  }

  function titleTextParts() {
    if (!root.hasMatchKey("title"))
      return null;
    const raw = Patterns.firstString(root.matchData.title);
    if (raw === null)
      return {
        kind: "custom",
        "text": ""
      };
    const exact = Patterns.literalExact(raw);
    if (exact !== null)
      return {
        kind: "exact",
        "text": exact
      };
    const contains = Patterns.literalContains(raw);
    if (contains !== null)
      return {
        kind: "contains",
        "text": contains
      };
    return {
      kind: "custom",
      "text": ""
    };
  }

  function criteriaSummary() {
    const match = root.matchData;
    const keys = Object.keys(match);
    if (keys.length === 0)
      return I18n.tr("studioRules.rule-summary-all-windows");
    const parts = [];
    let known = 0;
    if (root.hasMatchKey("app_id")) {
      known += 1;
      const value = Patterns.decodedLiteral(match.app_id);
      parts.push(value === null ? I18n.tr("studioRules.rule-summary-custom-app") : root.appLabel(value));
    }
    if (root.hasMatchKey("title")) {
      known += 1;
      const info = root.titleTextParts();
      if (info.kind === "exact")
        parts.push(I18n.tr("studioRules.rule-summary-exact-title", {
                             "title": info.text
                           }));
      else if (info.kind === "contains")
        parts.push(I18n.tr("studioRules.rule-summary-contains-title", {
                             "title": info.text
                           }));
      else
        parts.push(I18n.tr("studioRules.rule-summary-custom-title"));
    }
    if (root.hasMatchKey("output")) {
      known += 1;
      const value = Patterns.decodedLiteral(match.output);
      parts.push(value === null ? I18n.tr("studioRules.rule-summary-custom-output") : I18n.tr("studioRules.rule-summary-output", {
                                                                                                "output": value
                                                                                              }));
    }
    if (root.hasMatchKey("layout")) {
      known += 1;
      const value = match.layout;
      if (typeof value === "string" && ["scrolling", "dwindle", "master", "stacking"].indexOf(value) !== -1)
        parts.push(root.modeLabel(value));
      else
        parts.push(I18n.tr("studioRules.rule-summary-custom-layout"));
    }
    if (known === 0 || known < keys.length)
      parts.push(I18n.tr("studioRules.rule-summary-other-criteria"));
    return parts.join(" · ");
  }

  function effectsSummary() {
    const rule = root.rule;
    const parts = [];
    if (rule.default_floating === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-floating"));
    if (rule.default_position !== null && typeof rule.default_position === "object") {
      if (rule.default_position.anchor === "center")
        parts.push(I18n.tr("studioRules.rule-summary-effect-centered"));
      else
        parts.push(I18n.tr("studioRules.rule-summary-effect-position"));
    }
    if (rule.default_maximize === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-maximized"));
    if (rule.default_maximize_to_edges === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-maximized-edges"));
    if (rule.default_fullscreen === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-fullscreen"));
    if (typeof rule.default_output === "string" && rule.default_output !== "")
      parts.push(I18n.tr("studioRules.rule-summary-effect-output", {
                           "output": rule.default_output
                         }));
    if (rule.default_workspace !== undefined && rule.default_workspace !== null && rule.default_workspace !== "") {
      if (typeof rule.default_workspace === "number")
        parts.push(I18n.tr("studioRules.rule-summary-effect-workspace-position", {
                             "position": String(rule.default_workspace)
                           }));
      else
        parts.push(I18n.tr("studioRules.rule-summary-effect-workspace-name", {
                             "name": String(rule.default_workspace)
                           }));
    }
    if (typeof rule.default_scratchpad === "string" && rule.default_scratchpad !== "")
      parts.push(I18n.tr("studioRules.rule-summary-effect-scratchpad", {
                           "name": rule.default_scratchpad
                         }));
    if (typeof rule.opacity === "number")
      parts.push(I18n.tr("studioRules.rule-summary-effect-opacity", {
                           "value": String(Math.round(rule.opacity * 100))
                         }));
    if (rule.blur === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-blur"));
    if (rule.block_capture === true)
      parts.push(I18n.tr("studioRules.rule-summary-effect-capture"));
    const customColors = ["border_color_focused", "border_color_unfocused", "border_color_outer"].some(key => Patterns.isValidColor(rule[key]));
    if (customColors)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-colors"));
    const customShape = ["border_width", "outer_border_width", "corner_radius"].some(key => {
      const state = Patterns.borderNumberState(rule, root.draft, key);
      return state.custom && state.valid;
    });
    if (customShape)
      parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-border-shape"));
    for (const kind of ["border", "window", "backdrop"]) {
      const effect = Patterns.borderEffectState(rule, kind + "_effect");
      if (effect.custom)
        parts.push(I18n.tr("panels.umbriel.studioReview.rule.summary-" + kind + "-effect", {
                             "name": effect.off ? I18n.tr("panels.umbriel.studioReview.rule.effect-off") : effect.value
                           }));
    }
    if (typeof rule.border_effect_unfocused === "boolean")
      parts.push(rule.border_effect_unfocused ? I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect-unfocused") : I18n.tr("panels.umbriel.studioReview.rule.summary-border-effect-focused-only"));
    if (parts.length === 0)
      return Patterns.hasEffects(rule) ? I18n.tr("studioRules.rule-summary-effect-advanced") : I18n.tr("studioRules.rule-summary-effect-none");
    return parts.join(" · ");
  }

  function ruleTitle() {
    if (root.hasMatchKey("app_id")) {
      const appId = Patterns.decodedLiteral(root.matchData.app_id);
      return appId === null ? I18n.tr("studioRules.rule-title-custom") : I18n.tr("studioRules.rule-title-app", {
                                                                                   "app": root.appLabel(appId)
                                                                                 });
    }
    if (root.hasMatchKey("title")) {
      const info = root.titleTextParts();
      if (info.kind !== "custom")
        return I18n.tr("studioRules.rule-title-title", {
                         "title": info.text
                       });
      return I18n.tr("studioRules.rule-title-custom");
    }
    if (root.hasMatchKey("output")) {
      const output = Patterns.decodedLiteral(root.matchData.output);
      return output === null ? I18n.tr("studioRules.rule-title-custom") : I18n.tr("studioRules.rule-title-output", {
                                                                                    "output": output
                                                                                  });
    }
    if (root.hasMatchKey("layout")) {
      const value = root.matchData.layout;
      return typeof value === "string" && ["scrolling", "dwindle", "master", "stacking"].indexOf(value) !== -1 ? I18n.tr("studioRules.rule-title-layout", {
                                                                                                                           "layout": root.modeLabel(value)
                                                                                                                         }) : I18n.tr("studioRules.rule-title-custom");
    }
    if (Object.keys(root.matchData).length > 0)
      return I18n.tr("studioRules.rule-title-custom");
    return I18n.tr("studioRules.rule-title-all");
  }

  function applyAdvanced(key, value) {
    let next = Studio.updated(root.rule, key, value);
    root.changed(Patterns.pruneTables(next));
  }

  function setStage(key) {
    for (const item of root.stages) {
      if (item.key === key) {
        root.stage = key;
        return;
      }
    }
  }

  function nextStage() {
    if (root.stageIndex < root.stages.length - 1)
      root.stage = root.stages[root.stageIndex + 1].key;
  }

  function previousStage() {
    if (root.stageIndex > 0)
      root.stage = root.stages[root.stageIndex - 1].key;
  }

  function toggleCondition() {
    root._conditionTouched = true;
    root.conditionOpen = !root.conditionOpen;
  }

  function revealSearch() {
    if (!root.expanded)
      return;
    const key = String(root.highlightKey || "");
    const path = String(root.highlightPath || "");
    let targetStage = path !== "" ? Patterns.stageForField(path) : "";
    if (targetStage === "" && key !== "")
      targetStage = Patterns.stageForKey(key);
    if (targetStage === "condition") {
      root._conditionTouched = true;
      root.conditionOpen = true;
      return;
    }
    if (targetStage === "advanced") {
      root.advancedOpen = true;
      return;
    }
    if (targetStage === "behavior" || targetStage === "destination" || targetStage === "appearance" || targetStage === "review")
      root.stage = targetStage;
  }

  Rectangle {
    anchors.fill: parent
    radius: Luminous.radius
    color: rowHover.hovered && !root.expanded ? Luminous.hover : Luminous.surface
    Behavior on color {
      enabled: Luminous.motion
      ColorAnimation {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
  }

  HoverHandler {
    id: rowHover
  }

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
      spacing: Style.marginM

      Rectangle {
        Layout.preferredWidth: Math.round(32 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        Layout.alignment: Qt.AlignTop
        radius: Luminous.radius
        color: HydraColor.mSurfaceContainerHigh
        Accessible.ignored: true

        UmbrielRuleIcon {
          anchors.centerIn: parent
          appId: root.targetAppId
          iconName: root.targetIconName
          fallbackIcon: root.targetFallbackIcon
          iconSize: 18
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: root.ruleTitle()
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
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS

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
      sourceComponent: GridLayout {
        id: editorGrid
        width: bodyLoader.width
        readonly property bool wide: width >= 790 * Style.uiScaleRatio
        columns: wide ? 2 : 1
        columnSpacing: Style.marginL
        rowSpacing: Style.marginM

        ColumnLayout {
          id: overview
          Layout.alignment: Qt.AlignTop
          Layout.fillWidth: !editorGrid.wide
          Layout.preferredWidth: editorGrid.wide ? Math.round(editorGrid.width * 0.36) : editorGrid.width
          Layout.minimumWidth: 0
          spacing: Style.marginM

          // Keep the preview and navigation beside long forms without covering fields.
          transform: Translate {
            y: {
              const view = root.viewport;
              if (!view || !editorGrid.wide || overview.height >= view.height)
                return 0;
              const scroll = view.contentY;
              const top = editorGrid.mapToItem(view.contentItem, 0, 0).y;
              return Math.max(0, Math.min(editorGrid.height - overview.height, scroll - top + Style.marginS));
            }
          }

          UmbrielRuleDemo {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            rule: root.rule
            draft: root.draft
            targetLabel: root.targetName
            appId: root.targetAppId
            iconName: root.targetIconName
            fallbackIcon: root.targetFallbackIcon
          }

          Component {
            id: conditionCard
            Rectangle {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              implicitHeight: conditionContent.implicitHeight + Style.marginM * 2
              radius: Luminous.radius
              color: HydraColor.mSurfaceContainerLow

              ColumnLayout {
                id: conditionContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.marginM
                spacing: Style.marginM

                RowLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  spacing: Style.marginS

                  NIcon {
                    icon: "filter"
                    pointSize: Style.fontSizeM
                    color: Luminous.accent
                    Accessible.ignored: true
                  }

                  NText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: I18n.tr("studioRules.rule-condition-title")
                    pointSize: Style.fontSizeM
                    font.weight: Style.fontWeightMedium
                    color: HydraColor.mOnSurface
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  NButton {
                    fontSize: Style.fontSizeS
                    fontWeight: Style.fontWeightMedium
                    icon: root.conditionOpen ? "chevron-up" : "pencil"
                    text: root.conditionOpen ? I18n.tr("studioRules.rule-condition-hide") : I18n.tr("studioRules.rule-condition-show")
                    backgroundColor: HydraColor.mSurfaceContainerHigh
                    textColor: HydraColor.mOnSurfaceVariant
                    hoverColor: HydraColor.mSurfaceContainerHighest
                    textHoverColor: HydraColor.mOnSurface
                    Accessible.expanded: root.conditionOpen
                    onClicked: root.toggleCondition()
                  }
                }

                NText {
                  Layout.fillWidth: true
                  visible: !root.conditionOpen
                  text: root.criteriaSummary()
                  pointSize: Style.fontSizeS
                  color: HydraColor.mOnSurface
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                NText {
                  Layout.fillWidth: true
                  visible: root.conditionOpen
                  text: I18n.tr("studioRules.rule-condition-description")
                  pointSize: Style.fontSizeS
                  color: HydraColor.mOnSurfaceVariant
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }

                Loader {
                  id: conditionLoader
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  active: root.conditionOpen
                  visible: active
                  asynchronous: true
                  sourceComponent: UmbrielRuleCriteria {
                    width: conditionLoader.width
                    rule: root.rule
                    onChanged: updated => root.changed(Patterns.pruneTables(updated))
                    onTargetPicked: (appId, label, desktopId) => root.targetPicked(appId, label, desktopId)
                  }
                }
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: Style.marginS

            Repeater {
              model: root.stages

              delegate: NButton {
                id: stageButton
                required property var modelData

                fontSize: Style.fontSizeS
                fontWeight: Style.fontWeightMedium
                icon: stageButton.modelData.icon
                text: I18n.tr(stageButton.modelData.labelKey)
                backgroundColor: root.stage === stageButton.modelData.key ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
                textColor: root.stage === stageButton.modelData.key ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
                hoverColor: root.stage === stageButton.modelData.key ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest
                textHoverColor: root.stage === stageButton.modelData.key ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
                Accessible.checkable: true
                Accessible.checked: root.stage === stageButton.modelData.key
                onClicked: root.setStage(stageButton.modelData.key)
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NButton {
              visible: root.stageIndex > 0
              fontSize: Style.fontSizeS
              fontWeight: Style.fontWeightMedium
              icon: "arrow-left"
              text: I18n.tr("studioRules.rule-stage-previous")
              backgroundColor: HydraColor.mSurfaceContainerHigh
              textColor: HydraColor.mOnSurface
              hoverColor: HydraColor.mSurfaceContainerHighest
              textHoverColor: HydraColor.mOnSurface
              onClicked: root.previousStage()
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              horizontalAlignment: Text.AlignHCenter
              text: I18n.tr("studioRules.rule-stage-position", {
                              "current": String(root.stageIndex + 1),
                              "total": String(root.stages.length)
                            })
              pointSize: Style.fontSizeXS
              color: HydraColor.mOnSurfaceVariant
              elide: Text.ElideRight
              wrapMode: Text.NoWrap
            }

            NButton {
              visible: root.stageIndex < root.stages.length - 1
              fontSize: Style.fontSizeS
              fontWeight: Style.fontWeightMedium
              icon: root.stageIndex === root.stages.length - 2 ? "eye" : "arrow-right"
              text: root.stageIndex === root.stages.length - 2 ? I18n.tr("studioRules.rule-stage-review-action") : I18n.tr("studioRules.rule-stage-next")
              backgroundColor: HydraColor.mPrimaryContainer
              textColor: HydraColor.mOnPrimaryContainer
              hoverColor: HydraColor.mPrimaryContainer
              textHoverColor: HydraColor.mOnPrimaryContainer
              onClicked: root.nextStage()
            }
          }
        }

        ColumnLayout {
          Layout.alignment: Qt.AlignTop
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginM

          Loader {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            sourceComponent: conditionCard
          }

          Loader {
            id: stageLoader
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            active: true
            asynchronous: true
            sourceComponent: root.stage === "behavior" ? behaviorStageComponent : root.stage === "destination" ? destinationStageComponent : root.stage === "appearance" ? appearanceStageComponent : reviewStageComponent
          }

          NButton {
            Layout.fillWidth: true
            icon: "adjustments"
            text: root.advancedOpen ? I18n.tr("studioRules.rule-advanced-hide") : I18n.tr("studioRules.rule-advanced-show")
            backgroundColor: HydraColor.mSurfaceContainerHigh
            textColor: HydraColor.mOnSurfaceVariant
            hoverColor: HydraColor.mSurfaceContainerHighest
            textHoverColor: HydraColor.mOnSurface
            Accessible.expanded: root.advancedOpen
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
                text: I18n.tr("studioRules.rule-advanced-timing")
                pointSize: Style.fontSizeS
                color: HydraColor.mOnSurfaceVariant
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              UmbrielStudioFields {
                path: "window_rule[]"
                values: root.rule
                onEdited: (key, value) => root.applyAdvanced(key, value)
              }
            }
          }
        }
      }
    }
  }

  Component {
    id: behaviorStageComponent

    ColumnLayout {
      Layout.minimumWidth: 0
      spacing: Style.marginM

      UmbrielRuleActions {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        section: "behavior"
        rule: root.rule
        onChanged: updated => root.changed(Patterns.pruneTables(updated))
      }
    }
  }

  Component {
    id: destinationStageComponent

    ColumnLayout {
      Layout.minimumWidth: 0
      spacing: Style.marginM

      UmbrielRuleActions {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        section: "destination"
        rule: root.rule
        onChanged: updated => root.changed(Patterns.pruneTables(updated))
      }
    }
  }

  Component {
    id: appearanceStageComponent

    ColumnLayout {
      Layout.minimumWidth: 0
      spacing: Style.marginM

      UmbrielRuleAppearance {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        rule: root.rule
        draft: root.draft
        onChanged: updated => root.changed(Patterns.pruneTables(updated))
      }
    }
  }

  Component {
    id: reviewStageComponent

    ColumnLayout {
      Layout.minimumWidth: 0
      spacing: Style.marginM

      UmbrielRulePreview {
        Layout.fillWidth: true
        rule: root.rule
        entryIndex: root.entryIndex
        allRules: root.allRules
        draft: root.draft
        onFocusRuleRequested: index => root.focusRuleRequested(index)
        onClearFieldRequested: key => root.applyAdvanced(key, undefined)
        onOpenScratchpadsRequested: root.openScratchpadsRequested()
      }

      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioRules.rule-review-save-note")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }
  }
}
