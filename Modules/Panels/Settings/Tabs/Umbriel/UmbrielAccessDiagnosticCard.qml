pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "UmbrielAccessDiagnostics.js" as Diagnostics
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property string diagnostic: ""
  property string icon: ""
  property string title: ""
  property string description: ""
  property bool autoLoad: true

  property var payload: null
  property bool loading: false
  property bool loaded: false
  property string emptyReason: ""
  property string error: ""
  property string errorDetail: ""
  property bool expanded: false

  Layout.fillWidth: true
  spacing: Style.marginM

  readonly property bool isEmpty: Diagnostics.isEmpty(root.diagnostic, root.payload, root.emptyReason)
  readonly property string emptyMessage: I18n.tr(Diagnostics.emptyKey(root.diagnostic, root.emptyReason))
  readonly property var model: root.loaded && root.payload !== null && !root.isEmpty ? Diagnostics.model(root.diagnostic, root.payload, root.translate) : ({
                                                                                                                                                       "summary": [],
                                                                                                                                                       "highlights": [],
                                                                                                                                                       "advanced": []
                                                                                                                                                     })

  function translate(key, params) {
    return I18n.tr(key, params || {});
  }

  function refresh() {
    if (process.running)
      return;
    loading = true;
    error = "";
    errorDetail = "";
    process.running = true;
  }

  function handleResult(code, stdout, stderr) {
    const result = Diagnostics.parseResult(root.diagnostic, code, stdout, stderr, root.translate);
    root.loading = false;
    root.loaded = true;
    if (result.ok) {
      root.payload = result.data;
      root.emptyReason = result.emptyReason || "";
      root.error = "";
      root.errorDetail = "";
      return;
    }
    root.payload = null;
    root.emptyReason = "";
    root.error = result.error || I18n.tr("studioAccess.err-generic");
    root.errorDetail = result.detail || "";
  }

  function toneColor(tone) {
    if (tone === "error")
      return HydraColor.mError;
    if (tone === "warning")
      return HydraColor.mTertiary;
    if (tone === "success")
      return HydraColor.mPrimary;
    return HydraColor.mOnSurface;
  }

  Component.onCompleted: {
    if (root.autoLoad)
      root.refresh();
  }

  Component.onDestruction: {
    if (process.running)
      process.running = false;
  }

  Process {
    id: process
    command: Diagnostics.commandFor(root.diagnostic)
    stdout: StdioCollector {
      id: output
    }
    stderr: StdioCollector {
      id: errorOutput
    }
    onExited: code => root.handleResult(code, output.text, errorOutput.text)
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    NSettingsIcon {
      icon: root.icon
      size: Math.round(22 * Style.uiScaleRatio)
      pointSize: Style.fontSizeL
      color: HydraColor.mPrimary
      Layout.alignment: Qt.AlignTop
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS

      NText {
        Layout.fillWidth: true
        text: root.title
        pointSize: Style.fontSizeL
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mPrimary
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        Accessible.role: Accessible.Heading
      }

      NText {
        Layout.fillWidth: true
        text: root.description
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    NBusyIndicator {
      running: root.loading
      visible: root.loading
      size: Math.round(Style.baseWidgetSize * 0.55 * Style.uiScaleRatio)
      Layout.alignment: Qt.AlignVCenter
    }

    NButton {
      text: I18n.tr("studioAccess.diag-refresh")
      icon: "refresh"
      outlined: true
      backgroundColor: HydraColor.mPrimary
      enabled: !root.loading
      Layout.alignment: Qt.AlignVCenter
      tooltipText: I18n.tr("studioAccess.diag-refresh-tooltip", {
                             "title": root.title
                           })
      onClicked: root.refresh()
    }
  }

  RowLayout {
    Layout.fillWidth: true
    visible: root.loading && !root.loaded
    spacing: Style.marginM
    NText {
      Layout.fillWidth: true
      text: I18n.tr("studioAccess.diag-loading")
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  RowLayout {
    Layout.fillWidth: true
    visible: root.error !== ""
    spacing: Style.marginM
    NIcon {
      icon: "alert-circle"
      color: HydraColor.mError
      pointSize: Style.fontSizeL
      Layout.alignment: Qt.AlignTop
    }
    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXXS
      NText {
        Layout.fillWidth: true
        text: root.error
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      NText {
        Layout.fillWidth: true
        visible: root.errorDetail !== "" && root.errorDetail !== root.error
        text: root.errorDetail
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        wrapMode: Text.WrapAnywhere
        elide: Text.ElideNone
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    visible: root.loaded && root.error === "" && root.isEmpty
    spacing: Style.marginM
    NIcon {
      icon: "info"
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeL
      Layout.alignment: Qt.AlignTop
    }
    NText {
      Layout.fillWidth: true
      text: root.emptyMessage
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  UmbrielAccessDetailList {
    Layout.fillWidth: true
    visible: root.loaded && root.error === "" && !root.isEmpty && (root.model.summary || []).length > 0
    items: root.model.summary || []
  }

  Repeater {
    model: root.loaded && root.error === "" && !root.isEmpty ? (root.model.highlights || []) : []

    delegate: NText {
      required property var modelData

      Layout.fillWidth: true
      Layout.leftMargin: Style.marginS
      text: modelData && modelData.text ? String(modelData.text) : ""
      color: root.toneColor(modelData ? modelData.tone : "")
      pointSize: Style.fontSizeM
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }

  NButton {
    visible: root.loaded && root.error === "" && !root.isEmpty && (root.model.advanced || []).length > 0
    text: root.expanded ? I18n.tr("studioAccess.diag-hide-advanced") : I18n.tr("studioAccess.diag-show-advanced")
    icon: root.expanded ? "chevron-up" : "chevron-down"
    outlined: true
    backgroundColor: HydraColor.mOnSurfaceVariant
    onClicked: root.expanded = !root.expanded
  }

  Loader {
    Layout.fillWidth: true
    active: root.expanded && root.loaded && root.error === "" && !root.isEmpty
    visible: active
    sourceComponent: advancedComponent
  }

  Component {
    id: advancedComponent

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.marginL

      Repeater {
        model: root.model.advanced || []

        delegate: ColumnLayout {
          id: advancedSection
          required property var modelData

          Layout.fillWidth: true
          spacing: Style.marginM

          NText {
            Layout.fillWidth: true
            visible: advancedSection.modelData && advancedSection.modelData.title !== ""
            text: advancedSection.modelData ? String(advancedSection.modelData.title) : ""
            color: HydraColor.mOnSurface
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }

          UmbrielAccessDetailList {
            Layout.fillWidth: true
            compact: true
            visible: advancedSection.modelData && (advancedSection.modelData.items || []).length > 0
            items: advancedSection.modelData ? (advancedSection.modelData.items || []) : []
          }

          Repeater {
            model: advancedSection.modelData ? (advancedSection.modelData.groups || []) : []

            delegate: ColumnLayout {
              id: advancedGroup
              required property var modelData

              Layout.fillWidth: true
              spacing: Style.marginS

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.marginS
                NText {
                  Layout.fillWidth: true
                  text: advancedGroup.modelData ? String(advancedGroup.modelData.title || "") : ""
                  color: root.toneColor(advancedGroup.modelData ? advancedGroup.modelData.tone : "")
                  pointSize: Style.fontSizeS
                  font.weight: Style.fontWeightSemiBold
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
              }

              UmbrielAccessDetailList {
                Layout.fillWidth: true
                compact: true
                items: advancedGroup.modelData ? (advancedGroup.modelData.items || []) : []
              }
            }
          }
        }
      }
    }
  }
}
