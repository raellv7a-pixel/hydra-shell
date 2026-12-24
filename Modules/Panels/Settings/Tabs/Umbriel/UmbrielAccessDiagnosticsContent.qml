pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  Layout.fillWidth: true
  spacing: Style.marginL

  readonly property var diagnostics: [
    {
      "key": "version",
      "icon": "info-circle",
      "titleKey": "studioAccess.diag-title-version",
      "descriptionKey": "studioAccess.diag-desc-version"
    },
    {
      "key": "config-validate",
      "icon": "check",
      "titleKey": "studioAccess.diag-title-config-validate",
      "descriptionKey": "studioAccess.diag-desc-config-validate"
    },
    {
      "key": "outputs",
      "icon": "device-desktop",
      "titleKey": "studioAccess.diag-title-outputs",
      "descriptionKey": "studioAccess.diag-desc-outputs"
    },
    {
      "key": "keyboard-layouts",
      "icon": "keyboard",
      "titleKey": "studioAccess.diag-title-keyboard-layouts",
      "descriptionKey": "studioAccess.diag-desc-keyboard-layouts"
    },
    {
      "key": "workspaces",
      "icon": "layout-grid",
      "titleKey": "studioAccess.diag-title-workspaces",
      "descriptionKey": "studioAccess.diag-desc-workspaces"
    },
    {
      "key": "windows",
      "icon": "app-window",
      "titleKey": "studioAccess.diag-title-windows",
      "descriptionKey": "studioAccess.diag-desc-windows"
    },
    {
      "key": "layers",
      "icon": "stack",
      "titleKey": "studioAccess.diag-title-layers",
      "descriptionKey": "studioAccess.diag-desc-layers"
    },
    {
      "key": "color",
      "icon": "palette",
      "titleKey": "studioAccess.diag-title-color",
      "descriptionKey": "studioAccess.diag-desc-color"
    },
    {
      "key": "tearing",
      "icon": "screen-share",
      "titleKey": "studioAccess.diag-title-tearing",
      "descriptionKey": "studioAccess.diag-desc-tearing"
    },
    {
      "key": "effects",
      "icon": "sparkles",
      "titleKey": "studioAccess.diag-title-effects",
      "descriptionKey": "studioAccess.diag-desc-effects"
    }
  ]

  readonly property string query: searchField.text.trim().toLowerCase()
  readonly property int matchCount: root.diagnostics.reduce((total, entry) => {
    return total + (root.matches(entry) ? 1 : 0);
  }, 0)

  function matches(entry) {
    if (root.query === "")
      return true;
    const text = (I18n.tr(entry.titleKey) + " " + I18n.tr(entry.descriptionKey) + " " + entry.key).toLowerCase();
    return text.indexOf(root.query) !== -1;
  }

  function refreshAll() {
    for (let index = 0; index < cards.count; index++) {
      const card = cards.itemAt(index);
      if (card && card.visible && card.refresh)
        card.refresh();
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS
      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioAccess.diag-intro-title")
        color: HydraColor.mOnSurface
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      NText {
        Layout.fillWidth: true
        text: I18n.tr("studioAccess.diag-intro")
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NButton {
      text: I18n.tr("studioAccess.diag-refresh-all")
      icon: "refresh"
      Layout.alignment: Qt.AlignVCenter
      onClicked: root.refreshAll()
    }
  }

  UmbrielSearchField {
    id: searchField
    Layout.fillWidth: true
    label: I18n.tr("studioAccess.diag-search-label")
    placeholderText: I18n.tr("studioAccess.diag-search-placeholder")
  }

  NText {
    Layout.fillWidth: true
    visible: root.matchCount === 0
    text: I18n.tr("studioAccess.diag-search-empty")
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }

  Repeater {
    id: cards
    model: root.diagnostics

    delegate: UmbrielAccessDiagnosticCard {
      required property var modelData

      Layout.fillWidth: true
      visible: root.matches(modelData)
      diagnostic: modelData.key
      icon: modelData.icon
      title: I18n.tr(modelData.titleKey)
      description: I18n.tr(modelData.descriptionKey)
    }
  }

  NText {
    Layout.fillWidth: true
    text: I18n.tr("studioAccess.diag-footer")
    color: HydraColor.mOnSurfaceVariant
    pointSize: Style.fontSizeS
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
