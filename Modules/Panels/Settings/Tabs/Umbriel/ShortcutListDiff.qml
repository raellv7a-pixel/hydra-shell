pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

ColumnLayout {
  id: root

  property var diffs: []

  Layout.fillWidth: true
  Layout.fillHeight: true
  spacing: Style.marginS

  ListView {
    id: diffList
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 120
    clip: true
    spacing: Style.marginXS
    boundsBehavior: Flickable.StopAtBounds
    reuseItems: true
    cacheBuffer: 400
    model: root.diffs

    delegate: Item {
      id: diffDelegate
      required property var modelData

      width: ListView.view ? ListView.view.width : 0
      implicitHeight: diffColumn.implicitHeight + Style.marginM * 2

      readonly property bool hasOld: String(modelData.oldText || "") !== ""
      readonly property bool hasNew: String(modelData.newText || "") !== ""
      readonly property color kindInk: modelData.kind === "removed" ? HydraColor.mError
                                      : (modelData.kind === "added" ? Luminous.accent : HydraColor.mTertiary)
      readonly property color kindBg: modelData.kind === "removed" ? Qt.alpha(HydraColor.mError, 0.14)
                                       : (modelData.kind === "added" ? Qt.alpha(Luminous.accent, 0.14) : Qt.alpha(HydraColor.mTertiary, 0.14))

      Rectangle {
        anchors.fill: parent
        radius: Luminous.radius
        color: Luminous.surface
        border.color: Luminous.outline
        border.width: Style.borderS
      }

      ColumnLayout {
        id: diffColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Style.marginM
        anchors.rightMargin: Style.marginM
        anchors.topMargin: Style.marginM
        spacing: Style.marginXS

        RowLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginS

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: diffDelegate.modelData.label || diffDelegate.modelData.id || ""
            pointSize: Style.fontSizeM
            font.weight: Style.fontWeightSemiBold
            color: HydraColor.mOnSurface
            elide: Text.ElideRight
          }

          Rectangle {
            implicitWidth: kindLabel.implicitWidth + Style.marginS * 2
            implicitHeight: kindLabel.implicitHeight + Style.marginXS
            radius: height / 2
            color: diffDelegate.kindBg
            border.width: Style.borderS
            border.color: Qt.alpha(diffDelegate.kindInk, 0.3)

            NText {
              id: kindLabel
              anchors.centerIn: parent
              text: diffDelegate.modelData.title || diffDelegate.modelData.kind || ""
              pointSize: Style.fontSizeXS
              font.weight: Style.fontWeightMedium
              color: diffDelegate.kindInk
            }
          }
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: String(diffDelegate.modelData.category || "") !== ""
          text: String(diffDelegate.modelData.category || "")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: diffDelegate.hasOld
          text: StudioText.t("Before", "Antes") + ": " + String(diffDelegate.modelData.oldText || "")
          pointSize: Style.fontSizeS
          color: HydraColor.mOnSurfaceVariant
          font.strikeout: diffDelegate.modelData.kind === "removed"
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: diffDelegate.hasNew
          text: StudioText.t("After", "Depois") + ": " + String(diffDelegate.modelData.newText || "")
          pointSize: Style.fontSizeS
          font.weight: Style.fontWeightMedium
          color: diffDelegate.modelData.kind === "removed" ? HydraColor.mOnSurfaceVariant : HydraColor.mOnSurface
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: String(diffDelegate.modelData.consequence || "") !== ""
          text: String(diffDelegate.modelData.consequence || "")
          pointSize: Style.fontSizeXS
          color: HydraColor.mOnSurfaceVariant
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }

  NText {
    Layout.fillWidth: true
    visible: diffList.count === 0
    text: StudioText.t("No differences from the baseline.", "Nenhuma diferença em relação à base.")
    pointSize: Style.fontSizeM
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    elide: Text.ElideNone
  }
}
