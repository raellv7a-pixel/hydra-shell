import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Widgets

import qs.Commons
import qs.Widgets

NBox {
  id: entry

  // Laid out by LauncherRowDelegate, which owns the row metrics and the index
  // of the entry this cell shows.
  required property var modelData
  required property int entryIndex
  required property var launcher

  readonly property bool isContextMenuTarget: launcher.appPanelItem === modelData
  readonly property bool keyboardCurrent: launcher.ignoreMouseHover && entryIndex === launcher.selectedIndex
  readonly property bool isSelected: isContextMenuTarget || (!launcher.appPanelOpen && keyboardCurrent)
  readonly property bool isHovered: !launcher.ignoreMouseHover && !launcher.appPanelOpen && mouseArea.containsMouse && !isSelected
  readonly property var badgeState: modelData.provider && modelData.provider.packageStateForItem ? modelData.provider.packageStateForItem(modelData) : modelData
  // In a single-column list the inline panel expands right underneath this entry,
  // so the two are fused into one Material 3 connected group: tight facing
  // corners, no outline, and the tonal fills carry the grouping instead.
  readonly property bool isPanelAnchor: isContextMenuTarget && launcher.rowColumns === 1

  clip: false
  radius: Style.radiusL
  bottomLeftRadius: entry.isPanelAnchor ? Style.radiusXXS : Style.radiusL
  bottomRightRadius: entry.isPanelAnchor ? Style.radiusXXS : Style.radiusL
  color: Style.interactionColor(entry.isSelected ? HydraColor.mPrimaryContainer : "transparent", entry.isSelected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface, entry.isHovered, mouseArea.pressed)
  border.color: (entry.isContextMenuTarget && !entry.isPanelAnchor) ? HydraColor.mPrimary : "transparent"
  border.width: (entry.isContextMenuTarget && !entry.isPanelAnchor) ? Style.borderM : 0
  z: entry.isContextMenuTarget ? 10 : 0
  scale: mouseArea.pressed && Luminous.motion ? 0.985 : 1.0
  transformOrigin: Item.Center
  Accessible.role: Accessible.ListItem
  Accessible.name: modelData.name || ""
  Accessible.description: modelData.description || ""
  Accessible.selected: entry.isSelected

  // Prepare item when it becomes visible (e.g., decode images)
  Component.onCompleted: {
    var provider = modelData.provider;
    if (provider && provider.prepareItem) {
      provider.prepareItem(modelData);
    }
  }

  Behavior on color {
    enabled: Luminous.motion && !HydraColor.isTransitioning
    ColorAnimation {
      duration: entry.isSelected || entry.isHovered ? Style.hoverEnterDuration : Style.hoverLeaveDuration
      easing.type: Easing.OutCubic
    }
  }

  Behavior on scale {
    enabled: Luminous.motion
    ScaleAnimator {
      duration: Luminous.fast
      easing.type: Easing.OutCubic
    }
  }

  // Focus indicator bar on the left edge
  Rectangle {
    id: focusIndicator
    anchors.left: parent.left
    anchors.leftMargin: Style.marginXS
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(3, Math.round(4 * Style.uiScaleRatio))
    height: Math.round(parent.height * 0.56)
    radius: width / 2
    color: Luminous.accent
    opacity: entry.isSelected ? 0.9 : 0.0
    scale: entry.isSelected || !Luminous.motion ? 1.0 : 0.34
    transformOrigin: Item.Center
    z: 5

    Behavior on scale {
      enabled: Luminous.motion
      ScaleAnimator {
        duration: Luminous.fast
        easing.type: Easing.OutCubic
      }
    }
    Behavior on opacity {
      enabled: Luminous.motion
      OpacityAnimator {
        duration: entry.isSelected ? Style.hoverEnterDuration : 0
        easing.type: Easing.OutCubic
      }
    }
  }

  ColumnLayout {
    id: contentLayout
    anchors.fill: parent
    anchors.leftMargin: Style.marginL
    anchors.rightMargin: Style.marginL
    anchors.topMargin: launcher.isCompactDensity ? Style.marginXS : Style.marginM
    anchors.bottomMargin: launcher.isCompactDensity ? Style.marginXS : Style.marginM
    spacing: launcher.isCompactDensity ? Style.marginXS : Style.marginS

    // Top row - Main entry content with action buttons
    RowLayout {
      Layout.fillWidth: true
      spacing: launcher.isCompactDensity ? Style.marginS : Style.marginM

      // Icon badge or Image preview or Emoji
      Item {
        visible: !modelData.hideIcon
        Layout.preferredWidth: modelData.hideIcon ? 0 : launcher.badgeSize
        Layout.preferredHeight: modelData.hideIcon ? 0 : launcher.badgeSize
        scale: entry.isSelected && Luminous.motion ? 1.05 : 1.0
        opacity: entry.isSelected ? 1.0 : 0.92

        Behavior on scale {
          enabled: Luminous.motion
          ScaleAnimator {
            duration: entry.isSelected ? Style.hoverEnterDuration : Style.hoverLeaveDuration
            easing.type: Easing.OutCubic
          }
        }

        Behavior on opacity {
          enabled: Luminous.motion
          OpacityAnimator {
            duration: entry.isSelected ? Style.hoverEnterDuration : Style.hoverLeaveDuration
            easing.type: Easing.OutCubic
          }
        }
        // Icon background
        Rectangle {
          anchors.fill: parent
          radius: Style.radiusXS
          color: HydraColor.mSurfaceContainerHighest
          visible: Settings.data.appLauncher.showIconBackground && !modelData.isImage
        }

        // Image preview - uses provider's getImageUrl if available
        NImageRounded {
          id: imagePreview
          anchors.fill: parent
          visible: !!modelData.isImage && !modelData.displayString
          radius: Style.radiusXS
          borderColor: HydraColor.mOnSurface
          borderWidth: Style.borderM
          imageFillMode: Image.PreserveAspectCrop

          // Use provider's image revision for reactive updates
          readonly property int _rev: modelData.provider && modelData.provider.imageRevision ? modelData.provider.imageRevision : 0

          // Get image URL from provider
          imagePath: {
            _rev;
            var provider = modelData.provider;
            if (provider && provider.getImageUrl) {
              return provider.getImageUrl(modelData);
            }
            return "";
          }

          Rectangle {
            anchors.fill: parent
            visible: parent.status === Image.Loading
            color: HydraColor.mSurfaceContainerHigh

            BusyIndicator {
              anchors.centerIn: parent
              running: true
              width: Style.baseWidgetSize * 0.5
              height: width
            }
          }

          onStatusChanged: status => {
            if (status === Image.Error) {
              iconLoader.visible = true;
              imagePreview.visible = false;
            }
          }
        }

        // Color swatch - shown for clipboard color entries
        Rectangle {
          anchors.fill: parent
          radius: Style.radiusXS
          color: modelData.colorHex || "transparent"
          visible: !!modelData.colorHex
          border.color: HydraColor.mOnSurface
          border.width: Style.borderM
        }

        Loader {
          id: iconLoader
          anchors.fill: parent
          anchors.margins: Style.marginXS

          visible: (!modelData.isImage && !modelData.displayString && !modelData.colorHex) || (!!modelData.isImage && imagePreview.status === Image.Error)
          active: visible

          sourceComponent: Component {
            Loader {
              anchors.fill: parent
              sourceComponent: Settings.data.appLauncher.iconMode === "tabler" && modelData.isTablerIcon ? tablerIconComponent : systemIconComponent
            }
          }

          Component {
            id: tablerIconComponent
            NIcon {
              icon: modelData.icon
              pointSize: Style.fontSizeXXXL
              visible: modelData.icon && !modelData.displayString
              color: HydraColor.mOnSurface
            }
          }

          Component {
            id: systemIconComponent
            IconImage {
              anchors.fill: parent
              source: modelData.icon ? ThemeIcons.iconFromName(modelData.icon, "application-x-executable") : ""
              visible: modelData.icon && source !== "" && !modelData.displayString
              asynchronous: true
            }
          }
        }

        // String display - takes precedence when displayString is present
        NText {
          id: stringDisplay
          anchors.centerIn: parent
          visible: !!modelData.displayString || (!imagePreview.visible && !iconLoader.visible)
          text: modelData.displayString ? modelData.displayString : (modelData.name ? modelData.name.charAt(0).toUpperCase() : "?")
          pointSize: modelData.displayString ? (modelData.displayStringSize || Style.fontSizeXXXL) : Style.fontSizeXXL
          font.weight: Style.fontWeightBold
          color: entry.isSelected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        }

        // Image type indicator overlay
        Rectangle {
          visible: !!modelData.isImage && imagePreview.visible
          anchors.bottom: parent.bottom
          anchors.right: parent.right
          anchors.margins: Style.marginXXS
          width: formatLabel.width + Style.marginXS
          height: formatLabel.height + Style.marginXXS
          color: HydraColor.mSurfaceContainerHighest
          radius: Style.radiusXXS
          NText {
            id: formatLabel
            anchors.centerIn: parent
            text: {
              if (!modelData.isImage)
                return "";
              const desc = modelData.description || "";
              const parts = desc.split(" \u2022 ");
              return parts[0] || "IMG";
            }
            pointSize: Style.fontSizeXXS
            color: HydraColor.mOnSurfaceVariant
          }
        }

        // Badge icon overlay (generic indicator for any provider)
        Rectangle {
          visible: !!entry.badgeState.badgeIcon
          anchors.bottom: parent.bottom
          anchors.right: parent.right
          anchors.margins: Style.marginXXS
          width: height
          height: Style.fontSizeM + Style.marginXS
          color: HydraColor.mSurfaceContainerHighest
          radius: Style.radiusXXS
          NIcon {
            anchors.centerIn: parent
            icon: entry.badgeState.badgeIcon || ""
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
          }
        }
      }

      // Text content (Title on top, description on the line below)
      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.marginXXS

        NText {
          text: modelData.name || "Unknown"
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          color: entry.isSelected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
          elide: Text.ElideRight
          maximumLineCount: 1
          Layout.fillWidth: true

          Behavior on color {
            enabled: Luminous.motion && !HydraColor.isTransitioning
            ColorAnimation {
              duration: entry.isSelected ? Style.hoverEnterDuration : Style.hoverLeaveDuration
              easing.type: Easing.OutCubic
            }
          }
        }

        NText {
          text: modelData.description || ""
          pointSize: Style.fontSizeS
          color: entry.isSelected ? Qt.alpha(HydraColor.mOnPrimaryContainer, 0.82) : HydraColor.mOnSurfaceVariant
          elide: Text.ElideRight
          maximumLineCount: 1
          Layout.fillWidth: true
          visible: text !== "" && !launcher.isCompactDensity

          Behavior on color {
            enabled: Luminous.motion && !HydraColor.isTransitioning
            ColorAnimation {
              duration: entry.isSelected ? Style.hoverEnterDuration : Style.hoverLeaveDuration
              easing.type: Easing.OutCubic
            }
          }
        }
      }

      LauncherPinButton {
        launcher: entry.launcher
        entry: entry.modelData
        visible: entry.launcher.isItemPinnable(entry.modelData) && (entry.isHovered || entry.isSelected)
        compactSize: Math.round(26 * Style.uiScaleRatio)
        Layout.alignment: Qt.AlignVCenter
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    z: -1
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    enabled: !Settings.data.appLauncher.ignoreMouseInput
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => {
      if (mouse.button === Qt.RightButton) {
        launcher.toggleAppPanel(modelData);
        mouse.accepted = true;
      } else if (mouse.button === Qt.LeftButton) {
        launcher.selectedIndex = entry.entryIndex;
        launcher.activate();
        mouse.accepted = true;
      }
    }
  }
}
