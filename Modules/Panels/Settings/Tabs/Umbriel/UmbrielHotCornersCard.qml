pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.Compositor
import qs.Widgets
import "UmbrielLiveGuides.js" as Guides

ColumnLayout {
  id: root
  readonly property var settings: UmbrielSettingsStore
  property string selectedCorner: "top_left"
  readonly property var suggestedActions: [
    "overview-toggle",
    "workspace-previous",
    "workspace-next",
    "window-toggle-floating",
    "cheatsheet-toggle"
  ]
  Layout.fillWidth: true
  spacing: Style.marginXL
  enabled: settings.loaded && !settings.isOwned("hot_corners") && !settings.busy

  function actionLabel(action) {
    const parts = Guides.actionParts(action);
    if (parts.labelKey !== "" && I18n.hasTranslation(parts.labelKey)) {
      const label = I18n.tr(parts.labelKey);
      return parts.argument !== "" ? label + " · " + parts.argument : label;
    }
    return String(action);
  }

  UmbrielCornerMap {
    Layout.fillWidth: true
    corners: root.settings.draft.hot_corners || ({})
    selectedKey: root.selectedCorner
    onSelectRequested: key => root.selectedCorner = key
  }

  GridLayout {
    Layout.fillWidth: true
    columns: root.width >= Style.sliderWidth * 4 * Style.uiScaleRatio ? 2 : 1
    columnSpacing: Style.marginL
    rowSpacing: Style.marginL

    Repeater {
      model: [
        { key: "top_left", title: I18n.tr("panels.umbriel.corner-top-left"), icon: "corner-up-left" },
        { key: "top_right", title: I18n.tr("panels.umbriel.corner-top-right"), icon: "corner-up-right" },
        { key: "bottom_left", title: I18n.tr("panels.umbriel.corner-bottom-left"), icon: "corner-down-left" },
        { key: "bottom_right", title: I18n.tr("panels.umbriel.corner-bottom-right"), icon: "corner-down-right" }
      ]
      delegate: Rectangle {
        id: cornerBlock
        required property var modelData
        readonly property var corner: root.settings.draft.hot_corners?.[modelData.key] || ({})
        readonly property bool selected: root.selectedCorner === modelData.key
        readonly property string currentAction: String(cornerBlock.corner.action || "")
        readonly property bool needsAction: cornerBlock.corner.enabled === true && cornerBlock.currentAction === ""
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignTop
        implicitHeight: controls.implicitHeight + Style.margin2XL
        radius: Style.radiusM
        color: cornerBlock.selected
          ? HydraColor.mSurfaceContainerHighest
          : cornerBlock.corner.enabled
            ? HydraColor.mSurfaceContainerHigh
            : HydraColor.mSurfaceContainerLow
        border.width: cornerBlock.selected ? Math.max(1, Math.round(Style.borderS)) : 0
        border.color: Luminous.accent

        Behavior on color {
          enabled: !HydraColor.isTransitioning
          ColorAnimation { duration: Style.animationFast }
        }
        Behavior on border.width {
          enabled: Luminous.motion
          NumberAnimation { duration: Luminous.fast; easing.type: Easing.OutCubic }
        }

        HoverHandler {
          id: cornerHover
          onHoveredChanged: {
            if (cornerHover.hovered)
              root.selectedCorner = cornerBlock.modelData.key;
          }
        }

        ColumnLayout {
          id: controls
          anchors.fill: parent
          anchors.margins: Style.marginXL
          spacing: Style.marginL

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginM
            Rectangle {
              Layout.preferredWidth: Style.baseWidgetSize * Style.uiScaleRatio
              Layout.preferredHeight: Layout.preferredWidth
              radius: Style.iRadiusM
              color: cornerBlock.corner.enabled ? HydraColor.mSecondaryContainer : HydraColor.mSurfaceContainerHigh
              NIcon {
                anchors.centerIn: parent
                icon: cornerBlock.modelData.icon
                pointSize: Style.fontSizeL
                color: cornerBlock.corner.enabled ? HydraColor.mOnSecondaryContainer : HydraColor.mOnSurfaceVariant
              }
            }
            NText {
              Layout.fillWidth: true
              text: cornerBlock.modelData.title
              font.weight: Style.fontWeightSemiBold
              pointSize: Style.fontSizeL
              color: HydraColor.mOnSurface
            }
            NToggle {
              Layout.fillWidth: false
              label: ""
              Accessible.name: cornerBlock.modelData.title + " · " + I18n.tr("panels.umbriel.hot-enabled")
              checked: !!cornerBlock.corner.enabled
              onToggled: checked => root.settings.updateCorner(cornerBlock.modelData.key, "enabled", checked)
            }
          }

          RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginS

            NIcon {
              Layout.alignment: Qt.AlignTop
              icon: cornerBlock.corner.enabled
                ? (cornerBlock.needsAction ? "alert-circle" : "circle-check")
                : "circle"
              pointSize: Style.fontSizeS
              color: cornerBlock.needsAction
                ? HydraColor.mError
                : cornerBlock.corner.enabled
                  ? Luminous.accent
                  : HydraColor.mOnSurfaceVariant
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginXXS

              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: cornerBlock.corner.enabled
                  ? I18n.tr("panels.umbriel.visual-guides.corners-card-status-active", {
                              "delay": String(Math.round(cornerBlock.corner.delay_ms ?? 500))
                            })
                  : I18n.tr("panels.umbriel.visual-guides.corners-card-status-inactive")
                pointSize: Style.fontSizeS
                font.weight: Style.fontWeightMedium
                color: cornerBlock.corner.enabled ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: cornerBlock.needsAction
                text: I18n.tr("panels.umbriel.visual-guides.corners-card-action-missing")
                pointSize: Style.fontSizeS
                color: HydraColor.mError
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
              NText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                visible: !cornerBlock.corner.enabled && cornerBlock.currentAction === ""
                text: I18n.tr("panels.umbriel.visual-guides.corners-card-enable-hint")
                pointSize: Style.fontSizeXS
                color: HydraColor.mOnSurfaceVariant
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: Style.marginL
            opacity: cornerBlock.corner.enabled ? 1 : Style.opacityHeavy
            NValueSlider {
              label: I18n.tr("panels.umbriel.hot-delay")
              description: I18n.tr("panels.umbriel.hot-delay-description")
              from: 0; to: 10000; stepSize: 50
              value: cornerBlock.corner.delay_ms ?? 500
              text: String(Math.round(value))
              onMoved: value => root.settings.updateCorner(cornerBlock.modelData.key, "delay_ms", Math.round(value))
            }
            UmbrielActionPicker {
              label: I18n.tr("panels.umbriel.hot-action")
              action: cornerBlock.corner.action || ""
              onSelected: action => root.settings.updateCorner(cornerBlock.modelData.key, "action", action)
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXS

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr("panels.umbriel.visual-guides.corners-card-suggestions")
              pointSize: Style.fontSizeXS
              font.weight: Style.fontWeightMedium
              color: HydraColor.mOnSurfaceVariant
              wrapMode: Text.WordWrap
              elide: Text.ElideNone
            }
            Flow {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              spacing: Style.marginS

              Repeater {
                model: root.suggestedActions

                delegate: NButton {
                  id: suggestionButton
                  required property string modelData
                  readonly property bool current: cornerBlock.currentAction === suggestionButton.modelData
                  text: root.actionLabel(suggestionButton.modelData)
                  fontSize: Style.fontSizeS
                  fontWeight: suggestionButton.current ? Style.fontWeightSemiBold : Style.fontWeightMedium
                  backgroundColor: suggestionButton.current ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHigh
                  textColor: suggestionButton.current ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
                  hoverColor: suggestionButton.current ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
                  textHoverColor: suggestionButton.current ? HydraColor.mOnPrimary : HydraColor.mOnSurface
                  onClicked: root.settings.updateCorner(cornerBlock.modelData.key, "action", suggestionButton.modelData)
                }
              }
            }
          }
        }
      }
    }
  }
}
