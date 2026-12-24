pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielLiveGuides.js" as Guides

// Live read-only map of the workspace rules draft. It keeps creation (named
// workspaces) visually distinct from assignment (position rules) and shows
// how the default layout flows into each entry before saving.
NBox {
  id: root

  property var draft: ({})

  readonly property var plan: Guides.workspacePlan(root.draft)
  readonly property bool narrow: root.width < Math.round(440 * Style.uiScaleRatio)
  readonly property real diagramWidth: Math.round((root.narrow ? 68 : 92) * Style.uiScaleRatio)
  readonly property real diagramHeight: Math.round(root.diagramWidth * 0.62)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: content.implicitHeight + Style.margin2M
  opacity: enabled ? 1.0 : 0.6

  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("panels.umbriel.visual-guides.layout-plan-title")
  Accessible.description: I18n.tr("panels.umbriel.visual-guides.layout-plan-description")

  function modeLabel(mode) {
    return I18n.tr(Guides.layoutModeLabelKey(mode));
  }

  function entryTitle(entry) {
    if (entry.named) {
      return entry.name !== ""
        ? I18n.tr("studioRules.layout-workspace-named", {
                    "name": entry.name
                  })
        : I18n.tr("studioRules.layout-workspace-unnamed");
    }
    return I18n.tr("studioRules.layout-workspace-index", {
                     "index": String(entry.position > 0 ? entry.position : "?")
                   });
  }

  function roleLabel(entry) {
    return entry.kind === "create"
      ? I18n.tr("panels.umbriel.visual-guides.layout-role-create")
      : I18n.tr("panels.umbriel.visual-guides.layout-role-assign");
  }

  function modeLine(entry) {
    return entry.hasOwnMode
      ? I18n.tr("panels.umbriel.visual-guides.layout-plan-own", {
                  "mode": root.modeLabel(entry.effectiveMode)
                })
      : I18n.tr("panels.umbriel.visual-guides.layout-plan-inherits", {
                  "mode": root.modeLabel(entry.effectiveMode)
                });
  }

  function infoParts(entry) {
    const parts = [];
    if (entry.named) {
      parts.push(entry.output !== ""
        ? I18n.tr("panels.umbriel.visual-guides.layout-plan-home-output", {
                    "name": entry.output
                  })
        : I18n.tr("panels.umbriel.visual-guides.layout-plan-scope-auto"));
      if (entry.order !== null)
        parts.push(I18n.tr("panels.umbriel.visual-guides.layout-plan-order", {
                             "order": String(entry.order)
                           }));
      parts.push(entry.persistent
        ? I18n.tr("panels.umbriel.visual-guides.layout-plan-persistent")
        : I18n.tr("panels.umbriel.visual-guides.layout-plan-temporary"));
    } else {
      parts.push(entry.output !== ""
        ? I18n.tr("panels.umbriel.visual-guides.layout-plan-scope-output", {
                    "name": entry.output
                  })
        : I18n.tr("panels.umbriel.visual-guides.layout-plan-scope-all"));
    }
    return parts;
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
        color: HydraColor.mPrimaryContainer
        NIcon {
          anchors.centerIn: parent
          icon: "layout-grid"
          pointSize: Style.fontSizeM
          color: HydraColor.mOnPrimaryContainer
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.layout-plan-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.layout-plan-description")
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
      implicitHeight: defaultRow.implicitHeight + Style.margin2M
      radius: Style.radiusM
      color: HydraColor.mSurfaceContainerLow

      RowLayout {
        id: defaultRow
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginM

        UmbrielLayoutDiagram {
          Layout.alignment: Qt.AlignVCenter
          Layout.preferredWidth: root.diagramWidth
          Layout.preferredHeight: root.diagramHeight
          mode: root.plan.defaultMode
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: I18n.tr("panels.umbriel.visual-guides.layout-plan-default-title", {
                            "mode": root.modeLabel(root.plan.defaultMode)
                          })
            pointSize: Style.fontSizeS
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnSurface
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: I18n.tr("panels.umbriel.visual-guides.layout-plan-default-caption")
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
          }
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.plan.entries.length > 0
      spacing: Style.marginS

      Rectangle {
        implicitHeight: Math.max(Math.round(22 * Style.uiScaleRatio), createdText.implicitHeight + Style.marginXXS * 2)
        implicitWidth: createdText.implicitWidth + Style.marginM * 2
        radius: height / 2
        color: HydraColor.mPrimaryContainer
        NText {
          id: createdText
          anchors.centerIn: parent
          text: I18n.tr("panels.umbriel.visual-guides.layout-plan-count-create", {
                          "count": String(root.plan.created)
                        })
          pointSize: Style.fontSizeXS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnPrimaryContainer
          elide: Text.ElideNone
        }
      }

      Rectangle {
        implicitHeight: Math.max(Math.round(22 * Style.uiScaleRatio), assignedText.implicitHeight + Style.marginXXS * 2)
        implicitWidth: assignedText.implicitWidth + Style.marginM * 2
        radius: height / 2
        color: HydraColor.mSecondaryContainer
        NText {
          id: assignedText
          anchors.centerIn: parent
          text: I18n.tr("panels.umbriel.visual-guides.layout-plan-count-assign", {
                          "count": String(root.plan.assigned)
                        })
          pointSize: Style.fontSizeXS
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSecondaryContainer
          elide: Text.ElideNone
        }
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: root.plan.entries.length === 0
      spacing: Style.marginS

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: I18n.tr("panels.umbriel.visual-guides.layout-plan-empty")
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurface
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }

      RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS

        Rectangle {
          implicitHeight: Math.max(Math.round(20 * Style.uiScaleRatio), createHintText.implicitHeight + Style.marginXXS * 2)
          implicitWidth: createHintText.implicitWidth + Style.marginM
          radius: height / 2
          color: HydraColor.mPrimaryContainer
          NText {
            id: createHintText
            anchors.centerIn: parent
            text: I18n.tr("panels.umbriel.visual-guides.layout-role-create")
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnPrimaryContainer
            elide: Text.ElideNone
          }
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.layout-plan-creates-hint")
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

        Rectangle {
          implicitHeight: Math.max(Math.round(20 * Style.uiScaleRatio), assignHintText.implicitHeight + Style.marginXXS * 2)
          implicitWidth: assignHintText.implicitWidth + Style.marginM
          radius: height / 2
          color: HydraColor.mSecondaryContainer
          NText {
            id: assignHintText
            anchors.centerIn: parent
            text: I18n.tr("panels.umbriel.visual-guides.layout-role-assign")
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnSecondaryContainer
            elide: Text.ElideNone
          }
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.layout-plan-assigns-hint")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Repeater {
      model: root.plan.entries

      delegate: Rectangle {
        id: entryRow
        required property var modelData
        readonly property var infoLines: root.infoParts(entryRow.modelData)
        readonly property bool creates: entryRow.modelData.kind === "create"

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitHeight: entryContent.implicitHeight + Style.margin2M
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLow

        RowLayout {
          id: entryContent
          anchors.fill: parent
          anchors.margins: Style.marginM
          spacing: Style.marginM

          UmbrielLayoutDiagram {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: root.diagramWidth
            Layout.preferredHeight: root.diagramHeight
            mode: entryRow.modelData.effectiveMode
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS

            RowLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              Rectangle {
                implicitHeight: Math.max(Math.round(20 * Style.uiScaleRatio), roleText.implicitHeight + Style.marginXXS * 2)
                implicitWidth: roleText.implicitWidth + Style.marginM
                radius: height / 2
                color: entryRow.creates ? HydraColor.mPrimaryContainer : HydraColor.mSecondaryContainer
                NText {
                  id: roleText
                  anchors.centerIn: parent
                  text: root.roleLabel(entryRow.modelData)
                  pointSize: Style.fontSizeXS
                  font.weight: Style.fontWeightSemiBold
                  color: entryRow.creates ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSecondaryContainer
                  elide: Text.ElideNone
                }
              }

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: root.entryTitle(entryRow.modelData)
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightSemiBold
                color: HydraColor.mOnSurface
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: root.modeLine(entryRow.modelData)
              pointSize: Style.fontSizeS
              color: entryRow.modelData.hasOwnMode ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }

            Flow {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXS

              Repeater {
                model: entryRow.infoLines

                delegate: Rectangle {
                  id: infoPill
                  required property var modelData
                  implicitHeight: Math.max(Math.round(20 * Style.uiScaleRatio), infoText.implicitHeight + Style.marginXXS * 2)
                  implicitWidth: infoText.implicitWidth + Style.marginM
                  radius: height / 2
                  color: HydraColor.mSurfaceContainerHigh
                  NText {
                    id: infoText
                    anchors.centerIn: parent
                    text: String(infoPill.modelData)
                    pointSize: Style.fontSizeXS
                    color: HydraColor.mOnSurfaceVariant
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
