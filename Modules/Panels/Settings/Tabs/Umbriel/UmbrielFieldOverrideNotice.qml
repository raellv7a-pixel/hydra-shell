import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

Rectangle {
  id: root

  property var overrides: ({})

  signal openRules

  Layout.fillWidth: true
  visible: overrides && overrides.total > 0
  implicitHeight: noticeContent.implicitHeight + Style.margin2L
  radius: Style.radiusM
  color: HydraColor.mSurfaceContainerLow

  ColumnLayout {
    id: noticeContent
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NIcon {
        icon: "info"
        color: HydraColor.mPrimary
        pointSize: Style.fontSizeL
        Layout.alignment: Qt.AlignTop
        Accessible.ignored: true
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioFields.ui.appearance.overridesTitle")
          color: HydraColor.mOnSurface
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: I18n.tr("studioFields.ui.appearance.overridesDescription", {
            "windowRules": String(root.overrides.windowRules || 0),
            "layerRules": String(root.overrides.layerRules || 0)
          })
          color: HydraColor.mOnSurfaceVariant
          pointSize: Style.fontSizeS
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    NButton {
      text: I18n.tr("studioFields.ui.appearance.openRules")
      icon: "window"
      outlined: true
      onClicked: root.openRules()
    }
  }
}
