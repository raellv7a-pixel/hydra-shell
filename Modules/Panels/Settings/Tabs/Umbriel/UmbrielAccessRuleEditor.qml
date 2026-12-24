pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "UmbrielAccessPatterns.js" as Patterns
import "UmbrielAccessShared.js" as Shared
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root

  property var rule: ({})
  property int ruleIndex: -1
  property var allRules: []
  property bool isNew: false
  property bool canEdit: true
  property bool pickerOpen: false
  property bool globalsExpanded: false

  signal edited(var nextRule)
  signal removed
  signal added(var newRule)
  signal cancelNew

  readonly property var appPatterns: Patterns.rulePatterns(root.rule, "app_id")
  readonly property var enginePatterns: Patterns.rulePatterns(root.rule, "sandbox_engine")
  readonly property var globals: Patterns.ruleGlobals(root.rule)
  readonly property var desktopApps: (typeof DesktopEntries !== "undefined" ? DesktopEntries.applications.values : []) || []
  readonly property var engines: UmbrielAccessService.sandboxEngines || []
  readonly property var catalog: UmbrielAccessService.globalsCatalog || []
  readonly property var detectedEngines: engines.filter(engine => engine && engine.available)
  readonly property int selectorCount: appPatterns.length + enginePatterns.length
  readonly property bool hasSelector: selectorCount > 0
  readonly property bool hasGlobals: globals.length > 0
  readonly property bool valid: hasSelector && hasGlobals
  readonly property var availableEngineChoices: {
    const current = root.enginePatterns;
    return root.detectedEngines.filter(engine => !current.some(entry => entry === Patterns.exactPattern(engine.id) || Patterns.literal(entry) === engine.id));
  }
  readonly property var unknownGlobals: globals.filter(name => !root.catalog.some(entry => entry && entry.name === name))
  readonly property bool hasBlockedGlobal: globals.indexOf("wp_security_context_manager_v1") !== -1
  readonly property var globalGroups: {
    const order = ["clipboard", "capture", "control", "desktop", "display", "input", "private"];
    const grouped = ({});
    for (const entry of root.catalog) {
      if (!entry || !entry.name)
        continue;
      const category = order.indexOf(entry.category) !== -1 ? entry.category : "other";
      if (!grouped[category])
        grouped[category] = {
          "category": category,
          "labelKey": "studioAccess.global-cat-" + category,
          "entries": []
        };
      grouped[category].entries.push(entry);
    }
    const result = [];
    for (const category of order) {
      if (grouped[category])
        result.push(grouped[category]);
    }
    if (grouped.other)
      result.push(grouped.other);
    return result;
  }

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: {
    if (root.isNew) {
      root.pickerOpen = true;
      root.globalsExpanded = true;
    }
  }

  function globalName(name) {
    const key = Patterns.globalKey(name);
    return I18n.hasTranslation(key) ? I18n.tr(key) : String(name);
  }

  function globalDescription(name) {
    const key = Patterns.globalDescriptionKey(name);
    return I18n.hasTranslation(key) ? I18n.tr(key) : "";
  }

  function globalOptionDescription(entry) {
    const description = root.globalDescription(entry.name);
    const riskKey = "studioAccess.sec-risk-" + String(entry.risk || "medium");
    const risk = I18n.hasTranslation(riskKey) ? I18n.tr(riskKey) : String(entry.risk || "");
    if (!risk)
      return description;
    if (description && description.indexOf(risk) !== -1)
      return description;
    return description ? description + " · " + risk : risk;
  }

  function appPatternLabel(pattern) {
    const literal = Patterns.literal(pattern);
    if (!literal)
      return I18n.tr("studioAccess.sec-custom-pattern", {
                       "pattern": String(pattern)
                     });
    return Shared.appName(literal, root.desktopApps, literal);
  }

  function enginePatternLabel(pattern) {
    const literal = Patterns.literal(pattern);
    if (!literal)
      return I18n.tr("studioAccess.sec-custom-pattern", {
                       "pattern": String(pattern)
                     });
    for (const engine of root.engines) {
      if (engine && engine.id === literal)
        return String(engine.label || engine.id);
    }
    return literal;
  }

  function emitEdited(nextRule) {
    root.edited(nextRule);
  }

  function handleScopeAction(kind, payload) {
    if (!root.canEdit)
      return;
    if (kind === "clean") {
      root.emitEdited(Patterns.dedupeRule(root.rule));
      return;
    }
    if (kind === "drop-globals" && Array.isArray(payload) && Patterns.canRemoveGlobals(root.rule, payload)) {
      const remaining = root.globals.filter(name => payload.indexOf(name) === -1);
      root.emitEdited(Patterns.withRuleGlobals(root.rule, remaining));
      return;
    }
    if (kind === "drop-pattern" && payload)
      root.removePattern(payload.key, payload.pattern);
  }

  function addAppPattern(id) {
    if (!root.canEdit || !id)
      return;
    const pattern = Patterns.exactPattern(id);
    const next = Patterns.withRulePatterns(root.rule, "app_id", Patterns.addPattern(root.appPatterns, pattern));
    root.emitEdited(next);
  }

  function removePattern(key, pattern) {
    if (!root.canEdit || !Patterns.canRemovePattern(root.rule, key, pattern))
      return;
    const remaining = Patterns.removePattern(Patterns.rulePatterns(root.rule, key), pattern);
    root.emitEdited(Patterns.withRulePatterns(root.rule, key, remaining));
  }

  function addEnginePattern(id) {
    if (!root.canEdit || !id)
      return;
    const pattern = Patterns.exactPattern(id);
    const next = Patterns.withRulePatterns(root.rule, "sandbox_engine", Patterns.addPattern(root.enginePatterns, pattern));
    root.emitEdited(next);
  }

  function toggleGlobal(name, checked) {
    if (!root.canEdit)
      return;
    let next;
    if (checked) {
      next = root.globals.indexOf(name) === -1 ? root.globals.concat([name]) : root.globals.slice();
    } else {
      if (root.globals.length <= 1)
        return;
      next = root.globals.filter(entry => entry !== name);
    }
    root.emitEdited(Patterns.withRuleGlobals(root.rule, next));
  }

  function removeGlobal(name) {
    if (!root.canEdit || root.globals.length <= 1)
      return;
    const next = root.globals.filter(entry => entry !== name);
    root.emitEdited(Patterns.withRuleGlobals(root.rule, next));
  }

  function pickedTarget(appId, desktopId, label, windowId) {
    const id = String(appId || "") || Shared.stripDesktop(String(desktopId || ""));
    if (id) {
      root.addAppPattern(id);
      root.pickerOpen = false;
    }
  }

  function submitNew() {
    if (!root.valid)
      return;
    root.added(Patterns.clone(root.rule));
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      text: root.isNew ? I18n.tr("studioAccess.sec-new-rule") : I18n.tr("studioAccess.sec-rule-n", {
                                                                          "n": root.ruleIndex + 1
                                                                        })
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeL
      font.weight: Style.fontWeightSemiBold
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      visible: !root.isNew
      text: I18n.tr("studioAccess.sec-rule-count", {
                      "apps": root.appPatterns.length,
                      "engines": root.enginePatterns.length,
                      "globals": root.globals.length
                    })
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  UmbrielAccessRuleScope {
    Layout.fillWidth: true
    rule: root.rule
    ruleIndex: root.ruleIndex
    allRules: root.allRules
    catalog: root.catalog
    engines: root.engines
    canEdit: root.canEdit
    onAction: (kind, payload) => root.handleScopeAction(kind, payload)
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioConsent.rule-apps-label")
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioConsent.rule-apps-desc")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.appPatterns.length > 0

      Repeater {
        model: root.appPatterns

        delegate: Rectangle {
          id: appChip
          required property var modelData

          implicitWidth: appChipRow.implicitWidth + Style.marginM * 2
          implicitHeight: Math.round(Style.baseWidgetSize * 0.95 * Style.uiScaleRatio)
          radius: Style.iRadiusS
          color: HydraColor.mSurfaceContainerHigh
          border.width: 0

          RowLayout {
            id: appChipRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Style.marginS
            spacing: Style.marginXXS

            NText {
              text: root.appPatternLabel(appChip.modelData)
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              elide: Text.ElideRight
              Layout.maximumWidth: 260 * Style.uiScaleRatio
            }

            NIconButton {
              icon: "x"
              baseSize: Math.round(Style.baseWidgetSize * 0.55)
              tooltipText: I18n.tr("studioAccess.common-remove")
              colorBg: "transparent"
              colorFg: HydraColor.mOnSurfaceVariant
              colorFgHover: HydraColor.mError
              border.width: 0
              enabled: root.canEdit && Patterns.canRemovePattern(root.rule, "app_id", appChip.modelData)
              onClicked: root.removePattern("app_id", appChip.modelData)
            }
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.appPatterns.length === 0
      text: I18n.tr("studioConsent.rule-apps-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      text: root.pickerOpen ? I18n.tr("studioAccess.common-close") : I18n.tr("studioAccess.sec-add-app")
      icon: root.pickerOpen ? "x" : "plus"
      outlined: true
      backgroundColor: HydraColor.mPrimary
      activeFocusOnTab: true
      enabled: root.canEdit
      onClicked: root.pickerOpen = !root.pickerOpen
    }

    Loader {
      Layout.fillWidth: true
      active: root.pickerOpen && root.canEdit
      visible: active
      sourceComponent: pickerComponent
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioConsent.rule-engines-label")
      color: HydraColor.mOnSurface
      pointSize: Style.fontSizeM
      font.weight: Style.fontWeightMedium
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioConsent.rule-engines-desc")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.enginePatterns.length > 0

      Repeater {
        model: root.enginePatterns

        delegate: Rectangle {
          id: engineChip
          required property var modelData

          implicitWidth: engineChipRow.implicitWidth + Style.marginM * 2
          implicitHeight: Math.round(Style.baseWidgetSize * 0.95 * Style.uiScaleRatio)
          radius: Style.iRadiusS
          color: HydraColor.mSurfaceContainerHigh
          border.width: 0

          RowLayout {
            id: engineChipRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Style.marginS
            spacing: Style.marginXXS

            NText {
              text: root.enginePatternLabel(engineChip.modelData)
              color: HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              elide: Text.ElideRight
              Layout.maximumWidth: 260 * Style.uiScaleRatio
            }

            NIconButton {
              icon: "x"
              baseSize: Math.round(Style.baseWidgetSize * 0.55)
              tooltipText: I18n.tr("studioAccess.common-remove")
              colorBg: "transparent"
              colorFg: HydraColor.mOnSurfaceVariant
              colorFgHover: HydraColor.mError
              border.width: 0
              enabled: root.canEdit && Patterns.canRemovePattern(root.rule, "sandbox_engine", engineChip.modelData)
              onClicked: root.removePattern("sandbox_engine", engineChip.modelData)
            }
          }
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.availableEngineChoices.length > 0

      Repeater {
        model: root.availableEngineChoices

        delegate: NButton {
          id: engineChoice
          required property var modelData

          text: String(engineChoice.modelData.label || engineChoice.modelData.id)
          icon: "plus"
          outlined: true
          backgroundColor: HydraColor.mPrimary
          activeFocusOnTab: true
          enabled: root.canEdit
          onClicked: root.addEnginePattern(engineChoice.modelData.id)
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.enginePatterns.length === 0 && root.detectedEngines.length === 0
      text: I18n.tr("studioConsent.rule-engines-none")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioConsent.rule-globals-label")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightMedium
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioConsent.rule-globals-desc")
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      NButton {
        text: root.globalsExpanded ? I18n.tr("studioAccess.sec-globals-hide") : I18n.tr("studioAccess.sec-globals-choose", {
                                                                                          "count": root.globals.length
                                                                                        })
        icon: root.globalsExpanded ? "chevron-up" : "chevron-down"
        outlined: true
        backgroundColor: HydraColor.mPrimary
        activeFocusOnTab: true
        Layout.alignment: Qt.AlignVCenter
        onClicked: root.globalsExpanded = !root.globalsExpanded
      }
    }

    Flow {
      Layout.fillWidth: true
      spacing: Style.marginS
      visible: root.globals.length > 0

      Repeater {
        model: root.globals

        delegate: Rectangle {
          id: globalChip
          required property var modelData

          readonly property bool flagged: String(globalChip.modelData) === "wp_security_context_manager_v1" || root.unknownGlobals.indexOf(String(globalChip.modelData)) !== -1

          implicitWidth: globalChipRow.implicitWidth + Style.marginM * 2
          implicitHeight: Math.round(Style.baseWidgetSize * 0.95 * Style.uiScaleRatio)
          radius: Style.iRadiusS
          color: flagged ? HydraColor.mErrorContainer : HydraColor.mSurfaceContainerHigh
          border.width: 0

          RowLayout {
            id: globalChipRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Style.marginS
            spacing: Style.marginXXS

            NText {
              text: root.globalName(globalChip.modelData)
              color: globalChip.flagged ? HydraColor.mOnErrorContainer : HydraColor.mOnSurface
              pointSize: Style.fontSizeS
              font.weight: Style.fontWeightMedium
              elide: Text.ElideRight
              Layout.maximumWidth: 280 * Style.uiScaleRatio
            }

            NIconButton {
              icon: "x"
              baseSize: Math.round(Style.baseWidgetSize * 0.55)
              tooltipText: I18n.tr("studioAccess.common-remove")
              colorBg: "transparent"
              colorFg: HydraColor.mOnSurfaceVariant
              colorFgHover: HydraColor.mError
              border.width: 0
              enabled: root.canEdit && root.globals.length > 1
              onClicked: root.removeGlobal(globalChip.modelData)
            }
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      visible: root.globals.length === 0
      text: I18n.tr("studioConsent.rule-globals-empty")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NText {
      Layout.fillWidth: true
      visible: root.hasBlockedGlobal || root.unknownGlobals.length > 0
      text: I18n.tr("studioConsent.rule-globals-warning")
      color: HydraColor.mError
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    Loader {
      Layout.fillWidth: true
      active: root.globalsExpanded
      visible: active
      sourceComponent: globalsChecklist
    }
  }

  NText {
    Layout.fillWidth: true
    visible: !root.hasSelector
    text: I18n.tr("studioConsent.rule-selector-required")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    visible: root.hasSelector && !root.hasGlobals
    text: I18n.tr("studioConsent.rule-globals-required")
    color: HydraColor.mError
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("studioConsent.rule-selector-note")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  RowLayout {
    Layout.fillWidth: true
    visible: root.isNew
    spacing: Style.marginM

    NText {
      Layout.fillWidth: true
      text: root.valid ? I18n.tr("studioConsent.rule-new-ready") : I18n.tr("studioConsent.rule-new-incomplete")
      color: root.valid ? HydraColor.mOnSurfaceVariant : HydraColor.mTertiary
      pointSize: Style.fontSizeS
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }

    NButton {
      text: I18n.tr("studioAccess.common-cancel")
      outlined: true
      backgroundColor: HydraColor.mOnSurfaceVariant
      activeFocusOnTab: true
      onClicked: root.cancelNew()
    }

    NButton {
      text: I18n.tr("studioAccess.sec-add-rule")
      icon: "plus"
      activeFocusOnTab: true
      enabled: root.canEdit && root.valid
      onClicked: root.submitNew()
    }
  }

  RowLayout {
    Layout.fillWidth: true
    visible: !root.isNew
    spacing: Style.marginM

    Item {
      Layout.fillWidth: true
    }

    NButton {
      text: I18n.tr("studioAccess.sec-remove-rule")
      icon: "trash"
      outlined: true
      backgroundColor: HydraColor.mError
      activeFocusOnTab: true
      enabled: root.canEdit
      onClicked: root.removed()
    }
  }

  Component {
    id: pickerComponent

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      UmbrielTargetPicker {
        Layout.fillWidth: true
        onPicked: (appId, desktopId, label, windowId) => root.pickedTarget(appId, desktopId, label, windowId)
      }
    }
  }

  Component {
    id: globalsChecklist

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        visible: root.catalog.length === 0 && !UmbrielAccessService.sourcesBusy && UmbrielAccessService.sourcesError === ""
        text: I18n.tr("studioConsent.rule-catalog-empty")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      Repeater {
        model: root.globalGroups

        delegate: ColumnLayout {
          id: categoryGroup
          required property var modelData

          Layout.fillWidth: true
          spacing: Style.marginXS

          NText {
            Layout.fillWidth: true
            text: I18n.tr(categoryGroup.modelData.labelKey)
            color: HydraColor.mOnSurfaceVariant
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          Repeater {
            model: categoryGroup.modelData.entries

            delegate: NCheckbox {
              id: globalCheck
              required property var modelData

              readonly property bool selected: root.globals.indexOf(globalCheck.modelData.name) !== -1

              Layout.fillWidth: true
              label: root.globalName(globalCheck.modelData.name)
              description: root.globalOptionDescription(globalCheck.modelData)
              checked: globalCheck.selected
              enabled: root.canEdit && !(globalCheck.selected && root.globals.length <= 1)
              onToggled: checked => root.toggleGlobal(globalCheck.modelData.name, checked)
            }
          }
        }
      }
    }
  }
}
