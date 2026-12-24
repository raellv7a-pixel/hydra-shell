pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Services.UI
import qs.Widgets
import "UmbrielFieldSchema.js" as Schema

ColumnLayout {
  id: studio

  property string path: ""
  property var values: ({})
  property var exclude: []
  property var fallbacks: ({})
  signal edited(string key, var value)

  readonly property var store: UmbrielStudioStore
  readonly property var optionsList: store.options || []
  readonly property var draft: store.draft || ({})
  readonly property string excludeKey: JSON.stringify(Array.isArray(exclude) ? exclude : [])

  readonly property var fields: Schema.descriptors(optionsList, path, JSON.parse(excludeKey))
  readonly property var groups: Schema.groupFields(fields)
  readonly property var basicGroups: groups.filter(group => group.basic.length > 0)
  readonly property var advancedGroups: groups.filter(group => group.advanced.length > 0)
  readonly property int advancedCount: fields.filter(field => field.advanced).length
  readonly property bool showGroupHeadings: groups.length > 1

  property bool advancedOpen: false

  property var _searchHost: null
  property string _highlightKey: ""
  property string _lastRevealKey: ""

  Layout.fillWidth: true
  spacing: Style.marginL

  Component.onCompleted: {
    studio._attachSearchContext();
  }

  onParentChanged: {
    if (!studio._searchHost)
      studio._attachSearchContext();
  }

  onFieldsChanged: {
    studio._lastRevealKey = "";
    studio._applyStudioReveal();
  }

  Connections {
    target: studio._searchHost
    ignoreUnknownSignals: true

    function onHighlightLabelKeyChanged() {
      studio._highlightKey = studio._searchHost ? String(studio._searchHost.highlightLabelKey || "") : "";
      studio._syncStudioReveal();
    }
  }

  Connections {
    target: SettingsSearchService

    function onStudioIndexRevisionChanged() {
      studio._lastRevealKey = "";
      studio._syncStudioReveal();
    }
  }

  function _attachSearchContext() {
    if (studio._searchHost)
      return;
    const host = SettingsSearchService.settingsContentFor(studio);
    if (!host)
      return;
    studio._searchHost = host;
    studio._highlightKey = String(host.highlightLabelKey || "");
    studio._syncStudioReveal();
  }

  function _syncStudioReveal() {
    SettingsSearchService.syncStudioHighlight(studio._highlightKey);
    studio._applyStudioReveal();
  }

  function _applyStudioReveal() {
    if (studio._highlightKey === "") {
      studio._lastRevealKey = "";
      return;
    }
    if (studio._highlightKey === studio._lastRevealKey)
      return;
    const info = SettingsSearchService.studioTargetForKey(studio._highlightKey);
    if (!info)
      return;
    studio._lastRevealKey = studio._highlightKey;
    const target = String(info.path || "");
    for (let i = 0; i < studio.fields.length; i++) {
      const field = studio.fields[i];
      if (field && field.path === target) {
        if (field.advanced && !studio.advancedOpen)
          studio.advancedOpen = true;
        return;
      }
    }
  }

  function hasStudioFieldPath(path) {
    const target = String(path || "");
    if (target === "")
      return false;
    for (let i = 0; i < studio.fields.length; i++) {
      const field = studio.fields[i];
      if (field && field.path === target)
        return true;
    }
    return false;
  }

  function valueFor(key) {
    return Schema.valueAt(studio.values || ({}), key);
  }

  function hasValueFor(key) {
    const found = Schema.ownValue(studio.values || ({}), key);
    return found.present && found.value !== undefined;
  }

  function fallbackFor(descriptor) {
    const override = Schema.ownValue(studio.fallbacks || ({}), descriptor.key);
    if (override.present && override.value !== undefined) return override.value;
    if (descriptor.default !== undefined) {
      return Schema.isList(descriptor.default) ? Schema.toArray(descriptor.default) : descriptor.default;
    }
    return Schema.inheritedValue(descriptor, studio.draft, studio.optionsList);
  }

  function ownedFor(descriptor) {
    if (typeof studio.store.isOwned === "function") {
      let current = String(descriptor.path || "");
      while (current !== "") {
        if (studio.store.isOwned(current))
          return true;
        const dot = current.lastIndexOf(".");
        if (dot < 0)
          break;
        current = current.slice(0, dot);
      }
    }
    return typeof studio.store.ownersFor === "function" && studio.store.ownersFor([descriptor.path]).length > 0;
  }

  function groupTitle(group) {
    if (!group.key) return I18n.tr("studioFields.groups.general");
    const token = Schema.groupToken(group.key);
    const groupKey = "studioFields.groups." + token;
    if (I18n.hasTranslation(groupKey)) return I18n.tr(groupKey);
    const labelKey = "studioFields.labels." + token;
    if (I18n.hasTranslation(labelKey)) return I18n.tr(labelKey);
    return Schema.humanize(group.key);
  }

  Repeater {
    model: studio.basicGroups
    delegate: ColumnLayout {
      id: basicGroup
      required property var modelData
      Layout.fillWidth: true
      spacing: Style.marginM

      NText {
        Layout.fillWidth: true
        visible: studio.showGroupHeadings && basicGroup.modelData.key !== ""
        text: studio.groupTitle(basicGroup.modelData)
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeM
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      Loader {
        Layout.fillWidth: true
        active: basicGroup.modelData.basic.length > 0
        sourceComponent: fieldListComponent
        onLoaded: {
          if (item)
            item.fields = Qt.binding(function () { return basicGroup.modelData.basic; });
        }
      }
    }
  }

  Item {
    Layout.fillWidth: true
    implicitHeight: studio.advancedCount > 0 ? advancedToggle.implicitHeight : 0
    visible: studio.advancedCount > 0

    NButton {
      id: advancedToggle
      outlined: true
      icon: studio.advancedOpen ? "chevron-up" : "chevron-down"
      text: studio.advancedOpen
        ? I18n.tr("studioFields.ui.hideAdvanced")
        : I18n.tr("studioFields.ui.showAdvanced", { "count": String(studio.advancedCount) })
      onClicked: studio.advancedOpen = !studio.advancedOpen
    }
  }

  Loader {
    Layout.fillWidth: true
    active: studio.advancedOpen
    sourceComponent: advancedListComponent
  }

  Component {
    id: fieldListComponent
    ColumnLayout {
      id: groupColumn
      property var fields: []
      width: parent ? parent.width : implicitWidth
      spacing: studio.spacing

      Repeater {
        model: groupColumn.fields
        delegate: UmbrielFieldEditor {
          required property var modelData
          Layout.fillWidth: true
          descriptor: modelData
          relativeKey: modelData.key
          explicitValue: studio.valueFor(modelData.key)
          hasValue: studio.hasValueFor(modelData.key)
          fallback: studio.fallbackFor(modelData)
          owned: studio.ownedFor(modelData)
          editable: studio.store.loaded && !studio.store.busy
          onEdited: value => studio.edited(modelData.key, value)
        }
      }
    }
  }

  Component {
    id: advancedListComponent
    ColumnLayout {
      id: advancedColumn
      width: parent ? parent.width : implicitWidth
      spacing: Style.marginL

      Repeater {
        model: studio.advancedGroups
        delegate: ColumnLayout {
          id: advancedGroup
          required property var modelData
          Layout.fillWidth: true
          spacing: Style.marginM

          NText {
            Layout.fillWidth: true
            visible: studio.showGroupHeadings && advancedGroup.modelData.key !== ""
            text: studio.groupTitle(advancedGroup.modelData)
            color: HydraColor.mPrimary
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            Accessible.role: Accessible.Heading
          }

          Loader {
            Layout.fillWidth: true
            active: advancedGroup.modelData.advanced.length > 0
            sourceComponent: fieldListComponent
            onLoaded: {
              if (item)
                item.fields = Qt.binding(function () { return advancedGroup.modelData.advanced; });
            }
          }
        }
      }
    }
  }
}
