pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Responsive display illustration for the selected output. The decoration is
// ignored by assistive tech; the same facts are always written beside it.
NMaterialSurface {
  id: root

  property var output: null
  property bool selected: true
  property int workspaceCount: 4
  property real preferredStageHeight: Math.round(200 * Style.uiScaleRatio)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  Layout.preferredHeight: root.preferredStageHeight

  color: HydraColor.mSurfaceContainerLow
  radius: Style.iRadiusM
  Accessible.ignored: true

  readonly property string outputName: String(root.output?.name || root.output?.outputId || "")
  readonly property real sourceAspect: {
    var width = Number(root.output?.logicalWidth || root.output?.width);
    var height = Number(root.output?.logicalHeight || root.output?.height);
    if (!(width > 0) || !(height > 0))
      return 16 / 9;
    return Math.max(0.55, Math.min(2.6, width / height));
  }
  readonly property real margin: Math.round(16 * Style.uiScaleRatio)
  readonly property real standHeight: Math.round(22 * Style.uiScaleRatio)
  readonly property real availableWidth: Math.max(1, root.width - root.margin * 2)
  readonly property real availableHeight: Math.max(1, root.height - root.margin * 2 - root.standHeight)
  readonly property real frameWidth: Math.max(1, Math.min(root.availableWidth, root.availableHeight * root.sourceAspect))
  readonly property real frameHeight: Math.max(1, Math.min(root.availableHeight, root.availableWidth / root.sourceAspect))
  readonly property real frameX: Math.max(0, (root.width - root.frameWidth) / 2)
  readonly property real frameY: root.margin + Math.max(0, (root.availableHeight - root.frameHeight) / 2)
  readonly property real bezel: Math.max(2, Math.min(Math.round(6 * Style.uiScaleRatio),
                                                     Math.floor(Math.min(root.frameWidth, root.frameHeight) / 8)))
  readonly property int visibleWorkspaces: Math.max(1, Math.min(6, Math.round(root.workspaceCount || 4)))

  Rectangle {
    id: neck
    x: Math.round(root.frameX + root.frameWidth / 2 - width / 2)
    y: Math.round(root.frameY + root.frameHeight)
    width: Math.max(2, Math.round(root.frameWidth * 0.14))
    height: Math.max(1, Math.round(root.standHeight * 0.52))
    color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.42)
  }

  Rectangle {
    id: base
    x: Math.round(root.frameX + root.frameWidth / 2 - width / 2)
    y: Math.round(neck.y + neck.height)
    width: Math.max(neck.width, Math.round(root.frameWidth * 0.42))
    height: Math.max(1, Math.round(root.standHeight * 0.28))
    radius: Math.min(Style.iRadiusXS, height / 2)
    color: Qt.alpha(HydraColor.mOnSurfaceVariant, 0.55)
  }

  Rectangle {
    id: frame
    x: Math.round(root.frameX)
    y: Math.round(root.frameY)
    width: Math.max(1, Math.round(root.frameWidth))
    height: Math.max(1, Math.round(root.frameHeight))
    radius: Math.min(Style.iRadiusS, Math.min(width, height) / 5)
    color: HydraColor.mSurfaceContainerHigh
    border.width: root.selected ? Style.borderM : Style.borderS
    border.color: root.selected ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOutline, 0.45)

    Rectangle {
      id: screen
      anchors.fill: parent
      anchors.margins: root.bezel
      radius: Math.max(1, frame.radius - root.bezel / 2)
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.alpha(HydraColor.mPrimary, 0.62) }
        GradientStop { position: 0.55; color: Qt.alpha(HydraColor.mTertiary, 0.34) }
        GradientStop { position: 1.0; color: HydraColor.mSurfaceContainerHighest }
      }

      Rectangle {
        id: titleBar
        x: Style.marginS
        y: Style.marginS
        width: Math.max(0, Math.min(screen.width * 0.42, Math.round(96 * Style.uiScaleRatio)))
        height: Math.max(2, Math.round(4 * Style.uiScaleRatio))
        radius: height / 2
        color: Qt.alpha(HydraColor.mOnSurface, 0.72)
        visible: screen.width > Style.margin2L && screen.height > Style.margin2L
      }

      Rectangle {
        x: titleBar.x
        y: titleBar.y + titleBar.height + Style.marginXXS
        width: Math.max(0, Math.min(screen.width * 0.28, Math.round(64 * Style.uiScaleRatio)))
        height: Math.max(1, Math.round(3 * Style.uiScaleRatio))
        radius: height / 2
        color: Qt.alpha(HydraColor.mOnSurface, 0.35)
        visible: titleBar.visible
      }

      Row {
        id: workspaceStrip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Style.marginS
        anchors.rightMargin: Style.marginS
        anchors.bottomMargin: Style.marginS
        spacing: Style.marginXXS
        visible: screen.width > Math.round(70 * Style.uiScaleRatio) &&
                 screen.height > Math.round(44 * Style.uiScaleRatio)

        Repeater {
          model: root.visibleWorkspaces

          delegate: Rectangle {
            required property int index
            width: Math.max(4, Math.min(Math.round(24 * Style.uiScaleRatio),
                                        Math.max(1, (workspaceStrip.width - workspaceStrip.spacing * (root.visibleWorkspaces - 1)) / root.visibleWorkspaces)))
            height: Math.max(3, Math.round(6 * Style.uiScaleRatio))
            radius: Math.min(Style.iRadiusXXXS, height / 2)
            color: index === 0 ? Qt.alpha(HydraColor.mPrimary, 0.95) : Qt.alpha(HydraColor.mOnSurface, 0.28)
          }
        }
      }
    }
  }
}
