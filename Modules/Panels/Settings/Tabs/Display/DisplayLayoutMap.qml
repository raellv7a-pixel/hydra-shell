pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import "DisplayProfiles.js" as Logic

// Responsive miniature map of the active display arrangement. It is a visual
// aid beside explicit names/actions, so the decoration stays out of the
// accessible tree and never captures input.
NMaterialSurface {
  id: root

  property var outputs: []
  property string selectedOutputId: ""
  property string primaryOutputId: ""
  property real preferredStageHeight: Math.round(150 * Style.uiScaleRatio)
  property int padding: Math.round(14 * Style.uiScaleRatio)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  Layout.preferredHeight: root.preferredStageHeight

  color: HydraColor.mSurfaceContainerLow
  radius: Style.iRadiusM

  readonly property var stage: Logic.scaledLayout(root.outputs, Math.max(1, root.width),
                                                  Math.max(1, root.height), root.padding)
  readonly property bool hasVisibleOutputs: {
    var rects = root.stage ? root.stage.rects : [];
    return rects.length > 0;
  }

  Accessible.ignored: true

  Repeater {
    model: root.stage ? root.stage.rects : []

    delegate: Rectangle {
      id: tile

      required property var modelData
      readonly property bool selected: modelData.outputId !== "" && modelData.outputId === root.selectedOutputId
      readonly property bool primary: modelData.outputId !== "" && modelData.outputId === root.primaryOutputId

      x: modelData.x
      y: modelData.y
      width: Math.max(2, modelData.width)
      height: Math.max(2, modelData.height)
      radius: Math.min(Style.iRadiusXS, Math.min(width, height) / 3)
      color: tile.selected ? Qt.alpha(HydraColor.mPrimary, 0.24)
           : tile.primary ? HydraColor.mSecondaryContainer
           : HydraColor.mSurfaceContainerHigh
      border.width: tile.selected ? Style.borderM : Style.borderS
      border.color: tile.selected ? HydraColor.mPrimary : Qt.alpha(HydraColor.mOutline, 0.32)

      NText {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Style.marginXS
        anchors.rightMargin: Style.marginXS
        anchors.verticalCenter: parent.verticalCenter
        visible: tile.width >= Math.round(38 * Style.uiScaleRatio) &&
                 tile.height >= Math.round(20 * Style.uiScaleRatio)
        text: tile.modelData.name || tile.modelData.outputId || ""
        pointSize: Style.fontSizeXS
        color: tile.selected ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        maximumLineCount: 1
      }

      NIcon {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Style.marginXXS
        visible: tile.primary &&
                 tile.width >= Math.round(52 * Style.uiScaleRatio) &&
                 tile.height >= Math.round(30 * Style.uiScaleRatio)
        icon: "star"
        pointSize: Style.fontSizeXS
        color: tile.selected ? HydraColor.mPrimary : HydraColor.mOnSecondaryContainer
      }
    }
  }

  NText {
    anchors.centerIn: parent
    width: Math.max(0, parent.width - Style.margin2L)
    visible: !root.hasVisibleOutputs
    text: I18n.tr("panels.display.overview-no-outputs")
    pointSize: Style.fontSizeXS
    color: HydraColor.mOnSurfaceVariant
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
