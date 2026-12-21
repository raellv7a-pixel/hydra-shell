pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets

ColumnLayout {
  id: root
  property string label: I18n.tr("panels.umbriel.picker-label")
  property string action: ""
  property string query: ""
  readonly property var catalog: UmbrielActionStore.catalog
  property string pendingAction: ""
  property bool pendingRequired: false
  property string pendingHint: ""
  signal selected(string action)
  property bool pickerOpen: false
  property bool advancedOpen: false
  readonly property var actionDescriptionKeys: ({
    "overview-toggle": "panels.umbriel.picker-description-overview-toggle",
    "overview-open": "panels.umbriel.picker-description-overview-open",
    "overview-close": "panels.umbriel.picker-description-overview-close",
    "workspace-next": "panels.umbriel.picker-description-workspace-next",
    "workspace-previous": "panels.umbriel.picker-description-workspace-previous",
    "workspace-switch": "panels.umbriel.picker-description-workspace-switch",
    "scratchpad-toggle": "panels.umbriel.picker-description-scratchpad-toggle",
    "window-close": "panels.umbriel.picker-description-window-close",
    "window-toggle-floating": "panels.umbriel.picker-description-window-toggle-floating",
    "window-toggle-fullscreen": "panels.umbriel.picker-description-window-toggle-fullscreen",
    "cheatsheet-toggle": "panels.umbriel.picker-description-cheatsheet-toggle"
  })
  readonly property var categoryKeys: ({
    "Aplicativos": "panels.umbriel.action-category-apps",
    "Foco": "panels.umbriel.action-category-focus",
    "Mover e redimensionar": "panels.umbriel.action-category-move-size",
    "Janelas": "panels.umbriel.action-category-windows",
    "Scratchpads": "panels.umbriel.action-category-scratchpads",
    "Workspaces": "panels.umbriel.action-category-workspaces",
    "Visão Geral": "panels.umbriel.action-category-overview",
    "Sistema": "panels.umbriel.action-category-system",
    "Screencast": "panels.umbriel.action-category-screencasting",
    "Scratchpad": "panels.umbriel.action-category-scratchpads",
    "Overview": "panels.umbriel.action-category-overview",
    "Apps": "panels.umbriel.action-category-apps",
    "System": "panels.umbriel.action-category-system",
    "Screencasting": "panels.umbriel.action-category-screencasting"
  })
  readonly property string displayAction: {
    if (!action)
      return I18n.tr("panels.umbriel.picker-none");
    const key = action.split(/\s+/, 1)[0];
    const item = catalog.find(entry => entry.key === key);
    return item ? descriptionFor(item) + (action.length > key.length ? " · " + action.slice(key.length + 1) : "") : action;
  }
  Layout.fillWidth: true
  spacing: Style.marginS

  readonly property var matches: {
    const q = query.toLowerCase().trim();
    return q ? catalog.filter(item => (item.key + " " + item.name + " " + item.category + " " + displayCategory(item.category) + " " + descriptionFor(item)).toLowerCase().includes(q)).slice(0, 8) : [];
  }
  function resetPending() {
    pendingAction = "";
    pendingRequired = false;
    pendingHint = "";
    argumentInput.text = "";
  }
  function resetPicker() {
    resetPending();
    query = "";
    actionSearch.text = "";
  }
  function emitSelection(value) {
    pickerOpen = false;
    advancedOpen = false;
    resetPicker();
    root.selected(value);
  }
  function togglePicker() {
    pickerOpen = !pickerOpen;
    if (!pickerOpen) {
      advancedOpen = false;
      resetPicker();
    }
  }
  function chooseAction(item) {
    if (!item)
      return;
    pendingAction = item.key;
    pendingRequired = !!item.required;
    pendingHint = item.argument || "";
    argumentInput.text = "";
    if (!pendingRequired && pendingHint === "")
      root.emitSelection(pendingAction);
  }
  function confirmWithoutArgument() {
    if (!pendingAction || pendingRequired)
      return;
    root.emitSelection(pendingAction);
  }
  function confirmWithArgument() {
    const argument = argumentInput.text.trim();
    if (!pendingAction || !argument)
      return;
    root.emitSelection(pendingAction + " " + argument);
  }
  function displayCategory(category) {
    const key = root.categoryKeys[category];
    return key ? I18n.tr(key) : category;
  }
  function descriptionFor(item) {
    const key = root.actionDescriptionKeys[item.key];
    return key && I18n.hasTranslation(key) ? I18n.tr(key) : item.name;
  }

  Component.onCompleted: UmbrielActionStore.ensureLoaded()
  NText {
    visible: UmbrielActionStore.error !== ""
    text: UmbrielActionStore.error
    color: HydraColor.mError
    Layout.fillWidth: true
    wrapMode: Text.Wrap
  }
  NText {
    text: root.label
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeM
  }
  Rectangle {
    id: selector
    Layout.fillWidth: true
    implicitHeight: Style.baseWidgetSize * 1.25 * Style.uiScaleRatio
    radius: Style.iRadiusL
    color: root.pickerOpen || selectorHover.containsMouse ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHighest
    border.color: activeFocus ? HydraColor.mPrimary : "transparent"
    border.width: activeFocus ? Style.borderM : 0
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.label + ": " + root.displayAction
    Keys.onReturnPressed: root.togglePicker()
    Keys.onSpacePressed: root.togglePicker()
    Behavior on color {
      enabled: !HydraColor.isTransitioning
      ColorAnimation { duration: selectorHover.containsMouse ? Style.hoverEnterDuration : Style.hoverLeaveDuration }
    }
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.marginL
      anchors.rightMargin: Style.marginL
      spacing: Style.marginM
      NIcon {
        icon: "bolt"
        color: root.pickerOpen || selectorHover.containsMouse ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeM
      }
      NText {
        Layout.fillWidth: true
        text: root.displayAction
        color: root.pickerOpen || selectorHover.containsMouse ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
        elide: Text.ElideRight
      }
      NIcon {
        icon: "chevron-down"
        color: root.pickerOpen || selectorHover.containsMouse ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
        rotation: root.pickerOpen ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: Style.animationFast } }
      }
    }
    MouseArea {
      id: selectorHover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.togglePicker()
    }
  }
  ColumnLayout {
    Layout.fillWidth: true
    visible: root.pickerOpen
    spacing: Style.marginM
    UmbrielSearchField {
      id: actionSearch
      label: I18n.tr("panels.umbriel.picker-search")
      placeholderText: I18n.tr("panels.umbriel.picker-search-placeholder")
      text: root.query
      onTextChanged: root.query = text
    }
    Repeater {
      model: root.matches
      delegate: NButton {
        required property var modelData
        Layout.fillWidth: true
        backgroundColor: root.pendingAction === modelData.key ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
        textColor: root.pendingAction === modelData.key ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurface
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        text: root.displayCategory(modelData.category) + " · " + root.descriptionFor(modelData)
        tooltipText: modelData.name + " (" + modelData.signature + ")"
        onClicked: root.chooseAction(modelData)
      }
    }
    NTextInput {
      id: argumentInput
      Layout.fillWidth: true
      visible: root.pendingRequired || root.pendingHint !== ""
      label: root.pendingRequired ? I18n.tr("panels.umbriel.picker-argument-label", {
                                               "hint": root.pendingHint
                                             }) : I18n.tr("panels.umbriel.picker-argument-optional-label", {
                                                            "hint": root.pendingHint
                                                          })
      placeholderText: I18n.tr("panels.umbriel.picker-argument-placeholder")
    }
    RowLayout {
      Layout.fillWidth: true
      visible: root.pendingAction !== ""
      spacing: Style.marginS
      NButton {
        Layout.fillWidth: true
        visible: !root.pendingRequired
        text: I18n.tr("panels.umbriel.picker-use-without-argument")
        backgroundColor: HydraColor.mSurfaceContainerHigh
        textColor: HydraColor.mOnSurface
        hoverColor: HydraColor.mSurfaceContainerHighest
        textHoverColor: HydraColor.mOnSurface
        onClicked: root.confirmWithoutArgument()
      }
      NButton {
        Layout.fillWidth: true
        visible: root.pendingRequired || root.pendingHint !== ""
        text: I18n.tr("panels.umbriel.picker-use-argument")
        enabled: argumentInput.text.trim() !== ""
        onClicked: root.confirmWithArgument()
      }
    }
    NButton {
      text: root.advancedOpen ? I18n.tr("panels.umbriel.picker-custom-hide") : I18n.tr("panels.umbriel.picker-custom-show")
      icon: "code"
      backgroundColor: HydraColor.mSurfaceContainerHigh
      textColor: HydraColor.mOnSurfaceVariant
      hoverColor: HydraColor.mSurfaceContainerHighest
      textHoverColor: HydraColor.mOnSurface
      onClicked: root.advancedOpen = !root.advancedOpen
    }
    NTextInput {
      visible: root.advancedOpen
      Layout.fillWidth: true
      label: I18n.tr("panels.umbriel.picker-advanced")
      description: I18n.tr("panels.umbriel.picker-advanced-description")
      text: root.action
      onEditingFinished: {
        const value = text.trim();
        if (value)
          root.emitSelection(value);
      }
    }
  }
}
