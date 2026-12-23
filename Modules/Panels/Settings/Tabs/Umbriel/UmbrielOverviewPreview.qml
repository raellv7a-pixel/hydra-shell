pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "UmbrielLiveGuides.js" as Guides

// Read-only live map of Umbriel's native Overview draft. Every visual element
// is driven by the same settings the controls below edit, and the scope chips
// name what the current spread covers before saving.
NBox {
  id: root

  property var overview: ({})
  property var spread: ({})
  property string keysText: ""

  readonly property bool blurEnabled: root.overview.background_blur ?? true
  readonly property bool wallpaperEnabled: root.overview.workspace_wallpaper ?? true
  readonly property bool shortcutsEnabled: root.overview.shortcuts ?? true
  readonly property bool titlesEnabled: root.overview.titles ?? true
  readonly property bool closeButtonsEnabled: root.overview.close_buttons ?? true
  readonly property bool rightPanEnabled: root.overview.right_button_pan ?? false
  readonly property real zoomValue: root.clampNumber(root.overview.zoom, 0.1, 0.75, 0.5)
  readonly property real horizontalValue: root.clampNumber(root.overview.scroll_factor_horizontal, 0.1, 10, 1)
  readonly property real verticalValue: root.clampNumber(root.overview.scroll_factor_vertical, 0.1, 10, 1)
  readonly property bool stripVisible: root.spread.workspace_strip ?? true
  readonly property bool allWorkspaces: root.spread.all_workspaces ?? true
  readonly property bool allOutputs: root.spread.all_outputs ?? true
  readonly property var keyCheck: Guides.validateShortcutKeys(root.keysText)
  readonly property string keyErrorText: root.keyErrorMessage()
  readonly property real zoomScale: 0.55 + ((root.zoomValue - 0.1) / 0.65) * 0.45
  readonly property int outputCount: root.allOutputs ? 2 : 1
  readonly property int activeWorkspaceIndex: 1
  readonly property int activeWorkspaceNumber: root.activeWorkspaceIndex + 1
  readonly property int workspaceCount: root.allWorkspaces ? 3 : 1
  readonly property real stageHeight: Math.max(Math.round(220 * Style.uiScaleRatio), Math.min(Math.round(root.width * 0.48), Math.round(360 * Style.uiScaleRatio)))
  readonly property real stripHeight: Math.round(58 * Style.uiScaleRatio)

  readonly property var scopeChips: [
    {
      text: I18n.tr("panels.umbriel.visual-guides.overview-preview-scope"),
      primary: true
    },
    {
      text: root.allOutputs
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-scope-outputs-all")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-scope-outputs-one"),
      primary: false
    },
    {
      text: root.allWorkspaces
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-scope-workspaces-all")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-scope-workspaces-one"),
      primary: false
    },
    {
      text: root.stripVisible
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-strip-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-strip-off"),
      primary: false
    }
  ]

  readonly property var legendItems: [
    {
      icon: "blur",
      text: root.blurEnabled
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-blur-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-blur-off"),
      active: root.blurEnabled
    },
    {
      icon: "wallpaper-selector",
      text: root.wallpaperEnabled
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-wallpaper-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-wallpaper-off"),
      active: root.wallpaperEnabled
    },
    {
      icon: "text-size",
      text: root.titlesEnabled
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-titles-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-titles-off"),
      active: root.titlesEnabled
    },
    {
      icon: "close",
      text: root.closeButtonsEnabled
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-close-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-close-off"),
      active: root.closeButtonsEnabled
    },
    {
      icon: "hand-finger",
      text: root.rightPanEnabled
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-pan-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-pan-off"),
      active: root.rightPanEnabled
    },
    {
      icon: "keyboard",
      text: root.shortcutsEnabled
        ? I18n.tr("panels.umbriel.visual-guides.overview-preview-shortcuts-on")
        : I18n.tr("panels.umbriel.visual-guides.overview-preview-shortcuts-off"),
      active: root.shortcutsEnabled
    }
  ]

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  implicitHeight: content.implicitHeight + Style.margin2M
  opacity: enabled ? 1.0 : 0.6

  Accessible.role: Accessible.Grouping
  Accessible.name: I18n.tr("panels.umbriel.visual-guides.overview-preview-title")
  Accessible.description: I18n.tr("panels.umbriel.visual-guides.overview-preview-description")

  function clampNumber(value, minimum, maximum, fallback) {
    const number = Number(value);
    if (!Number.isFinite(number))
      return fallback;
    return Math.max(minimum, Math.min(maximum, number));
  }

  function keyErrorMessage() {
    if (root.keyCheck.valid)
      return "";
    if (root.keyCheck.error === "short")
      return I18n.tr("panels.umbriel.visual-guides.overview-preview-key-error-short");
    if (root.keyCheck.error === "duplicate") {
      return I18n.tr("panels.umbriel.visual-guides.overview-preview-key-error-duplicate", {
                       "key": root.keyCheck.duplicate
                     });
    }
    return I18n.tr("panels.umbriel.visual-guides.overview-preview-key-error-printable");
  }

  function keyFor(workspaceNumber) {
    return Guides.keyForWorkspace(root.keysText, workspaceNumber);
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
          icon: "layout-dashboard"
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
          text: I18n.tr("panels.umbriel.visual-guides.overview-preview-title")
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: I18n.tr("panels.umbriel.visual-guides.overview-preview-description")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginS

      Repeater {
        model: root.scopeChips

        delegate: Rectangle {
          id: scopeChip
          required property var modelData
          implicitHeight: Math.max(Math.round(22 * Style.uiScaleRatio), chipText.implicitHeight + Style.marginXXS * 2)
          implicitWidth: chipText.implicitWidth + Style.marginM * 2
          radius: height / 2
          color: scopeChip.modelData.primary ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHigh
          NText {
            id: chipText
            anchors.centerIn: parent
            text: scopeChip.modelData.text
            pointSize: Style.fontSizeXS
            font.weight: scopeChip.modelData.primary ? Style.fontWeightSemiBold : Style.fontWeightMedium
            color: scopeChip.modelData.primary ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
            elide: Text.ElideNone
          }
        }
      }
    }

    Rectangle {
      id: stage
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.preferredHeight: root.stageHeight
      radius: Style.radiusM
      clip: true
      color: HydraColor.mSurfaceContainerLowest

      Accessible.role: Accessible.Grouping
      Accessible.name: I18n.tr("panels.umbriel.visual-guides.overview-preview-stage-label")

      Rectangle {
        anchors.fill: parent
        visible: root.wallpaperEnabled
        gradient: Gradient {
          GradientStop {
            position: 0.0
            color: HydraColor.blend(HydraColor.mSurfaceContainerLow,
                                    HydraColor.mPrimaryContainer,
                                    root.blurEnabled ? 0.32 : 0.5)
          }
          GradientStop {
            position: 0.55
            color: HydraColor.blend(HydraColor.mSurfaceContainerLow,
                                    HydraColor.mSecondaryContainer,
                                    root.blurEnabled ? 0.28 : 0.46)
          }
          GradientStop {
            position: 1.0
            color: HydraColor.blend(HydraColor.mSurfaceContainerLow,
                                    HydraColor.mTertiaryContainer,
                                    root.blurEnabled ? 0.34 : 0.52)
          }
        }
      }

      Rectangle {
        visible: root.wallpaperEnabled
        width: stage.height * 0.8
        height: width
        radius: width / 2
        x: stage.width * 0.06
        y: -height * 0.38
        color: Qt.alpha(HydraColor.mPrimary, root.blurEnabled ? 0.28 : 0.5)
        Accessible.ignored: true
      }

      Rectangle {
        visible: root.wallpaperEnabled
        width: stage.width * 0.42
        height: width
        radius: width / 2
        x: stage.width * 0.64
        y: stage.height * 0.38
        color: Qt.alpha(HydraColor.mTertiary, root.blurEnabled ? 0.22 : 0.42)
        Accessible.ignored: true
      }

      Rectangle {
        anchors.fill: parent
        visible: root.blurEnabled
        color: Qt.alpha(HydraColor.mSurface, root.wallpaperEnabled ? 0.26 : 0.16)
        Accessible.ignored: true
      }

      ColumnLayout {
        anchors.fill: parent
        anchors.margins: Style.marginM
        spacing: Style.marginS

        Item {
          id: spreadArea
          readonly property real inset: Math.round(4 * Style.uiScaleRatio)
          readonly property real frameGap: Math.round(6 * Style.uiScaleRatio)
          readonly property real framePad: Math.round(6 * Style.uiScaleRatio)
          readonly property real cardGap: Math.round(4 * Style.uiScaleRatio)
          readonly property real frameWidth: {
            const available = Math.max(0, spreadArea.width - spreadArea.inset * 2 - spreadArea.frameGap * (root.outputCount - 1));
            return available / root.outputCount;
          }
          readonly property real frameHeight: Math.max(0, spreadArea.height - spreadArea.inset * 2)
          readonly property real cardWidth: {
            const available = Math.max(0, spreadArea.frameWidth - spreadArea.framePad * 2 - spreadArea.cardGap * (root.workspaceCount - 1));
            const maxCard = available / root.workspaceCount;
            return Math.max(Math.round(18 * Style.uiScaleRatio), Math.min(maxCard, maxCard * root.zoomScale));
          }
          readonly property real cardHeight: {
            const maxHeight = Math.max(0, spreadArea.frameHeight - spreadArea.framePad * 2);
            return Math.max(Math.round(24 * Style.uiScaleRatio), Math.min(maxHeight, spreadArea.cardWidth * 0.62));
          }

          Layout.fillWidth: true
          Layout.fillHeight: true
          Layout.minimumHeight: Math.round(84 * Style.uiScaleRatio)
          clip: true

          Row {
            anchors.centerIn: parent
            spacing: spreadArea.frameGap

            Repeater {
              model: root.outputCount

              delegate: Rectangle {
                id: outputFrame
                required property int index

                width: spreadArea.frameWidth
                height: spreadArea.frameHeight
                radius: Math.max(2, Math.round(8 * Style.uiScaleRatio))
                color: Qt.alpha(HydraColor.mSurface, 0.42)
                border.width: Math.max(1, Math.round(Style.borderS))
                border.color: Qt.alpha(HydraColor.mOnSurfaceVariant, outputFrame.index === 0 ? 0.5 : 0.3)
                opacity: outputFrame.index === 0 ? 1.0 : 0.82

                Item {
                  anchors.fill: parent
                  anchors.margins: spreadArea.framePad

                  Row {
                    anchors.centerIn: parent
                    spacing: spreadArea.cardGap

                    Repeater {
                      model: root.workspaceCount

                      delegate: Rectangle {
                        id: workspaceCard
                        required property int index
                        readonly property int workspaceNumber: root.allWorkspaces ? workspaceCard.index + 1 : root.activeWorkspaceNumber
                        readonly property bool activeWorkspace: workspaceCard.workspaceNumber === root.activeWorkspaceNumber
                        readonly property bool highlighted: outputFrame.index === 0 && workspaceCard.activeWorkspace
                        readonly property string cardKey: root.shortcutsEnabled ? root.keyFor(workspaceCard.workspaceNumber) : ""

                        width: spreadArea.cardWidth
                        height: spreadArea.cardHeight
                        radius: Math.max(2, Math.round(6 * Style.uiScaleRatio))
                        clip: true
                        color: root.wallpaperEnabled
                          ? Qt.alpha(HydraColor.mSurfaceContainerLow, 0.88)
                          : HydraColor.mSurfaceContainerLow
                        border.width: workspaceCard.highlighted ? Math.max(1, Math.round(Style.borderM)) : 0
                        border.color: HydraColor.mPrimary

                        Rectangle {
                          anchors.fill: parent
                          visible: root.wallpaperEnabled
                          color: Qt.alpha(HydraColor.blend(HydraColor.mSurfaceContainerLow,
                                                           workspaceCard.activeWorkspace ? HydraColor.mPrimaryContainer : HydraColor.mTertiaryContainer,
                                                           0.28), 0.75)
                          Accessible.ignored: true
                        }

                        ColumnLayout {
                          anchors.fill: parent
                          anchors.margins: Math.max(2, Math.round(4 * Style.uiScaleRatio))
                          spacing: Math.max(1, Math.round(2 * Style.uiScaleRatio))

                          Repeater {
                            model: 2

                            delegate: Rectangle {
                              id: windowTile
                              required property int index

                              Layout.fillWidth: true
                              Layout.fillHeight: true
                              Layout.minimumHeight: 0
                              radius: Math.max(1, Math.round(3 * Style.uiScaleRatio))
                              color: windowTile.index === 0
                                ? HydraColor.mPrimaryContainer
                                : HydraColor.mSurfaceContainerHigh

                              Rectangle {
                                visible: root.closeButtonsEnabled && workspaceCard.width >= Math.round(30 * Style.uiScaleRatio)
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                                width: Math.max(3, Math.round(5 * Style.uiScaleRatio))
                                height: width
                                radius: width / 2
                                color: windowTile.index === 0 ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                                opacity: 0.72
                              }

                              Rectangle {
                                visible: root.titlesEnabled
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                                height: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                                radius: height / 2
                                color: windowTile.index === 0 ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
                                opacity: 0.72
                              }
                            }
                          }
                        }

                        Rectangle {
                          visible: root.shortcutsEnabled && workspaceCard.cardKey !== "" && workspaceCard.width >= Math.round(24 * Style.uiScaleRatio)
                          anchors.top: parent.top
                          anchors.left: parent.left
                          anchors.margins: Math.max(2, Math.round(3 * Style.uiScaleRatio))
                          width: Math.round(14 * Style.uiScaleRatio)
                          height: width
                          radius: width / 2
                          color: HydraColor.mSurfaceContainerHighest
                          NText {
                            anchors.centerIn: parent
                            text: workspaceCard.cardKey
                            pointSize: Style.fontSizeXS
                            font.weight: Style.fontWeightSemiBold
                            color: HydraColor.mOnSurface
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

        Rectangle {
          id: strip
          readonly property real inset: Math.round(5 * Style.uiScaleRatio)
          readonly property real gap: Math.round(5 * Style.uiScaleRatio)
          readonly property real miniWidth: {
            const available = Math.max(0, strip.width - strip.inset * 2 - strip.gap * 3);
            return Math.max(Math.round(24 * Style.uiScaleRatio), Math.min(Math.round(66 * Style.uiScaleRatio), available / 4));
          }
          readonly property real miniHeight: Math.max(Math.round(34 * Style.uiScaleRatio), root.stripHeight - strip.inset * 2)

          Layout.fillWidth: true
          Layout.minimumWidth: 0
          Layout.preferredHeight: root.stripHeight
          visible: root.stripVisible
          radius: Math.max(2, Math.round(8 * Style.uiScaleRatio))
          color: Qt.alpha(HydraColor.mSurface, 0.5)
          clip: true

          Row {
            anchors.centerIn: parent
            spacing: strip.gap

            Repeater {
              model: 4

              delegate: Rectangle {
                id: miniature
                required property int index
                readonly property bool activeWorkspace: miniature.index === root.activeWorkspaceIndex
                readonly property string cardKey: root.shortcutsEnabled ? root.keyFor(miniature.index + 1) : ""

                width: strip.miniWidth
                height: strip.miniHeight
                radius: Math.max(2, Math.round(5 * Style.uiScaleRatio))
                color: miniature.activeWorkspace
                  ? Qt.alpha(HydraColor.mSecondaryContainer, 0.95)
                  : Qt.alpha(HydraColor.mSurfaceContainerHigh, 0.9)
                border.width: miniature.activeWorkspace ? Math.max(1, Math.round(Style.borderS)) : 0
                border.color: HydraColor.mPrimary

                Item {
                  anchors.fill: parent
                  anchors.margins: Math.max(2, Math.round(3 * Style.uiScaleRatio))
                  anchors.topMargin: root.shortcutsEnabled && miniature.cardKey !== ""
                    ? Math.max(2, Math.round(14 * Style.uiScaleRatio))
                    : Math.max(2, Math.round(3 * Style.uiScaleRatio))

                  Row {
                    anchors.fill: parent
                    spacing: Math.max(1, Math.round(2 * Style.uiScaleRatio))

                    Rectangle {
                      width: Math.max(2, (parent.width - parent.spacing) / 2)
                      height: parent.height
                      radius: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                      color: miniature.activeWorkspace
                        ? HydraColor.mPrimaryContainer
                        : Qt.alpha(HydraColor.mSurfaceContainerHighest, 0.75)
                    }
                    Rectangle {
                      width: Math.max(2, (parent.width - parent.spacing) / 2)
                      height: parent.height
                      radius: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                      color: Qt.alpha(HydraColor.mSurfaceContainerHighest, 0.6)
                    }
                  }
                }

                Rectangle {
                  visible: root.shortcutsEnabled && miniature.cardKey !== ""
                  anchors.top: parent.top
                  anchors.left: parent.left
                  anchors.margins: Math.max(1, Math.round(2 * Style.uiScaleRatio))
                  width: Math.round(13 * Style.uiScaleRatio)
                  height: width
                  radius: width / 2
                  color: HydraColor.mSurfaceContainerHighest
                  NText {
                    anchors.centerIn: parent
                    text: miniature.cardKey
                    pointSize: Style.fontSizeXS
                    font.weight: Style.fontWeightSemiBold
                    color: HydraColor.mOnSurface
                    elide: Text.ElideNone
                  }
                }
              }
            }
          }
        }
      }
    }

    Flow {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM

      Repeater {
        model: root.legendItems

        delegate: Row {
          id: legendRow
          required property var modelData
          spacing: Style.marginXS

          NIcon {
            icon: legendRow.modelData.icon
            pointSize: Style.fontSizeS
            color: legendRow.modelData.active ? Luminous.accent : HydraColor.mOnSurfaceVariant
          }
          NText {
            text: legendRow.modelData.text
            pointSize: Style.fontSizeXS
            color: legendRow.modelData.active ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
            elide: Text.ElideNone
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
        visible: !root.keyCheck.valid
        icon: "alert-circle"
        pointSize: Style.fontSizeS
        color: HydraColor.mError
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: !root.keyCheck.valid
        text: root.keyErrorText
        pointSize: Style.fontSizeS
        color: HydraColor.mError
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        visible: root.keyCheck.valid
        text: I18n.tr("panels.umbriel.visual-guides.overview-preview-keys-valid", {
                        "keys": root.keyCheck.keys.join(" ")
                      })
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
      }
    }

    Flow {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Math.max(2, Math.round(4 * Style.uiScaleRatio))

      Repeater {
        model: root.keyCheck.keys

        delegate: Rectangle {
          id: keyCap
          required property var modelData
          readonly property string keyText: String(modelData)

          implicitWidth: Math.max(Math.round(24 * Style.uiScaleRatio), keyLabel.implicitWidth + Style.marginM)
          implicitHeight: Math.round(24 * Style.uiScaleRatio)
          radius: Style.iRadiusXS
          color: root.keyCheck.valid ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
          NText {
            id: keyLabel
            anchors.centerIn: parent
            text: keyCap.keyText
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightSemiBold
            color: root.keyCheck.valid ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
            elide: Text.ElideNone
          }
        }
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      text: I18n.tr("panels.umbriel.visual-guides.overview-preview-zoom", {
                      "value": Number(root.zoomValue).toFixed(2)
                    }) + " · " + I18n.tr("panels.umbriel.visual-guides.overview-preview-scroll", {
                                           "horizontal": Number(root.horizontalValue).toFixed(1),
                                           "vertical": Number(root.verticalValue).toFixed(1)
                                         })
      pointSize: Style.fontSizeXS
      color: HydraColor.mOnSurfaceVariant
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
