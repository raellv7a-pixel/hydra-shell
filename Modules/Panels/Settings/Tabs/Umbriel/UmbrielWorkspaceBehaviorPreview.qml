pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Read-only live schematic for the workspace behavior settings. It mirrors the
// draft values so empty-above, back-and-forth and cross-output switching are
// understandable before saving.
NBox {
  id: root

  property var workspaces: ({})

  readonly property bool emptyAbove: root.workspaces.empty_above ?? false
  readonly property bool backAndForth: root.workspaces.back_and_forth ?? false
  readonly property string crossOutput: root.workspaces.cross_output_switch === "pull" ? "pull" : "focus"
  readonly property bool wide: root.width >= Math.round(460 * Style.uiScaleRatio)
  readonly property string mainName: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-main")
  readonly property string secondName: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-second")
  readonly property bool focusSecond: root.crossOutput === "focus"
  readonly property bool pullToMain: root.crossOutput === "pull"

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: content.implicitHeight + Style.margin2M
  opacity: enabled ? 1.0 : 0.6

  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-title")
  Accessible.description: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-description")

  readonly property var outputModels: [
    {
      key: "main",
      title: root.mainName,
      focused: root.pullToMain
    },
    {
      key: "second",
      title: root.secondName,
      focused: root.focusSecond
    }
  ]

  function workspaceLabel(number) {
    return I18n.tr("panels.umbriel.keybind-label-workspace", {
                     "number": String(number)
                   });
  }

  function outputRows(which) {
    const rows = [];
    if (which === "main") {
      if (root.emptyAbove) {
        rows.push({
          icon: "circle",
          label: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-empty"),
          badge: "",
          tone: "ghost",
          active: false,
          focused: false,
          dimmed: false
        });
      } else {
        rows.push({
          icon: "layout-grid",
          label: root.workspaceLabel(1),
          badge: "",
          tone: "normal",
          active: false,
          focused: false,
          dimmed: false
        });
      }
      rows.push({
        icon: root.backAndForth ? "arrows-exchange" : "circle-dot",
        label: root.workspaceLabel(2),
        badge: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-active"),
        tone: "active",
        active: true,
        focused: root.pullToMain,
        dimmed: false
      });
      if (root.pullToMain) {
        rows.push({
          icon: "arrow-left",
          label: root.workspaceLabel(4),
          badge: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-pulled"),
          tone: "incoming",
          active: false,
          focused: false,
          dimmed: false
        });
      }
      rows.push({
        icon: "layout-grid",
        label: root.workspaceLabel(3),
        badge: "",
        tone: "normal",
        active: false,
        focused: false,
        dimmed: false
      });
      return rows;
    }
    rows.push({
      icon: "circle-dot",
      label: root.workspaceLabel(4),
      badge: root.focusSecond ? I18n.tr("panels.umbriel.visual-guides.workspaces-preview-active") : "",
      tone: "active",
      active: true,
      focused: root.focusSecond,
      dimmed: root.pullToMain
    });
    rows.push({
      icon: "layout-grid",
      label: root.workspaceLabel(5),
      badge: "",
      tone: "normal",
      active: false,
      focused: false,
      dimmed: root.pullToMain
    });
    return rows;
  }

  function tileColor(tone) {
    if (tone === "incoming")
      return HydraColor.mPrimaryContainer;
    if (tone === "active")
      return HydraColor.mSecondaryContainer;
    if (tone === "ghost")
      return HydraColor.mSurfaceContainerLow;
    return HydraColor.mSurfaceContainerHigh;
  }

  function tileInk(tone) {
    if (tone === "incoming")
      return HydraColor.mOnPrimaryContainer;
    if (tone === "active")
      return HydraColor.mOnSecondaryContainer;
    if (tone === "ghost")
      return HydraColor.mOnSurfaceVariant;
    return HydraColor.mOnSurface;
  }

  ColumnLayout {
    id: content
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      Rectangle {
        Layout.preferredWidth: Math.round(34 * Style.uiScaleRatio)
        Layout.preferredHeight: Layout.preferredWidth
        Layout.alignment: Qt.AlignTop
        radius: Math.min(Luminous.radius, Math.round(17 * Style.uiScaleRatio))
        color: HydraColor.mSecondaryContainer
        NIcon {
          anchors.centerIn: parent
          icon: "layout-grid"
          pointSize: Style.fontSizeM
          color: HydraColor.mOnSecondaryContainer
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      implicitHeight: monitorGrid.implicitHeight + Style.margin2M
      radius: Style.radiusM
      color: HydraColor.mSurfaceContainerLowest

      GridLayout {
        id: monitorGrid
        anchors.fill: parent
        anchors.margins: Style.marginM
        columns: root.wide ? 2 : 1
        columnSpacing: Style.marginM
        rowSpacing: Style.marginM

        Repeater {
          model: root.outputModels

          delegate: Rectangle {
            id: outputCard
            required property var modelData
            readonly property var rows: root.outputRows(outputCard.modelData.key)

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignTop
            implicitHeight: outputContent.implicitHeight + Style.margin2M
            radius: Style.radiusM
            color: HydraColor.mSurfaceContainerLow
            border.width: outputCard.modelData.focused ? Math.max(1, Math.round(Style.borderS)) : 0
            border.color: Luminous.accent

            ColumnLayout {
              id: outputContent
              anchors.fill: parent
              anchors.margins: Style.marginM
              spacing: Style.marginS

              RowLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginS

                NIcon {
                  icon: "device-desktop"
                  pointSize: Style.fontSizeS
                  color: outputCard.modelData.focused ? Luminous.accent : HydraColor.mOnSurfaceVariant
                }
                NText {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  text: outputCard.modelData.title
                  pointSize: Style.fontSizeS
                  font.weight: Style.fontWeightSemiBold
                  color: HydraColor.mOnSurface
                  wrapMode: Text.WordWrap
                  elide: Text.ElideNone
                }
                Rectangle {
                  visible: outputCard.modelData.focused
                  implicitHeight: Math.max(Math.round(20 * Style.uiScaleRatio), focusText.implicitHeight + Style.marginXXS * 2)
                  implicitWidth: focusText.implicitWidth + Style.marginM
                  radius: height / 2
                  color: HydraColor.mPrimaryContainer
                  NText {
                    id: focusText
                    anchors.centerIn: parent
                    text: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-focus")
                    pointSize: Style.fontSizeXS
                    font.weight: Style.fontWeightSemiBold
                    color: HydraColor.mOnPrimaryContainer
                    elide: Text.ElideNone
                  }
                }
              }

              ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: Style.marginXS

                Repeater {
                  model: outputCard.rows

                  delegate: Rectangle {
                    id: workspaceTile
                    required property var modelData
                    readonly property color surfaceColor: root.tileColor(workspaceTile.modelData.tone)
                    readonly property color inkColor: root.tileInk(workspaceTile.modelData.tone)

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: tileRow.implicitHeight + Style.marginXS * 2
                    radius: Style.iRadiusS
                    color: workspaceTile.surfaceColor
                    opacity: workspaceTile.modelData.dimmed ? 0.55 : 1.0

                    Behavior on color {
                      enabled: Luminous.motion
                      ColorAnimation {
                        duration: Luminous.fast
                        easing.type: Easing.OutCubic
                      }
                    }

                    RowLayout {
                      id: tileRow
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      anchors.leftMargin: Style.marginS
                      anchors.rightMargin: Style.marginS
                      spacing: Style.marginXS

                      NIcon {
                        icon: workspaceTile.modelData.icon
                        pointSize: Style.fontSizeXS
                        color: workspaceTile.inkColor
                      }
                      NText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: workspaceTile.modelData.label
                        pointSize: Style.fontSizeXS
                        font.weight: workspaceTile.modelData.active || workspaceTile.modelData.tone === "incoming"
                          ? Style.fontWeightSemiBold
                          : Style.fontWeightMedium
                        color: workspaceTile.inkColor
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                      }
                      NText {
                        visible: workspaceTile.modelData.badge !== ""
                        text: workspaceTile.modelData.badge
                        pointSize: Style.fontSizeXS
                        font.weight: Style.fontWeightSemiBold
                        color: workspaceTile.inkColor
                        elide: Text.ElideNone
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    RowLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      NIcon {
        Layout.alignment: Qt.AlignTop
        icon: "arrows-exchange"
        pointSize: Style.fontSizeS
        color: Luminous.accent
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: root.pullToMain
          ? I18n.tr("panels.umbriel.visual-guides.workspaces-preview-cross-pull", {
                      "other": root.secondName,
                      "main": root.mainName
                    })
          : I18n.tr("panels.umbriel.visual-guides.workspaces-preview-cross-focus", {
                      "other": root.secondName
                    })
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          Layout.alignment: Qt.AlignTop
          icon: "arrow-up"
          pointSize: Style.fontSizeS
          color: root.emptyAbove ? Luminous.accent : HydraColor.mOnSurfaceVariant
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.emptyAbove
            ? I18n.tr("panels.umbriel.visual-guides.workspaces-preview-empty-on")
            : I18n.tr("panels.umbriel.visual-guides.workspaces-preview-empty-off")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        NIcon {
          Layout.alignment: Qt.AlignTop
          icon: "arrows-exchange"
          pointSize: Style.fontSizeS
          color: root.backAndForth ? Luminous.accent : HydraColor.mOnSurfaceVariant
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: root.backAndForth
            ? I18n.tr("panels.umbriel.visual-guides.workspaces-preview-back-on")
            : I18n.tr("panels.umbriel.visual-guides.workspaces-preview-back-off")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.umbriel.visual-guides.workspaces-preview-scope-note")
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
