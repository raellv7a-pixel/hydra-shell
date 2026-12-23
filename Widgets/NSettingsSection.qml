import QtQuick
import QtQuick.Layouts
import qs.Commons

// Open subsections separate related controls without adding another card or
// collapsing form state. The owning group provides the containing surface.
ColumnLayout {
  id: root

  property string icon: ""
  property string title: ""
  property string description: ""
  property Component headerAction: null
  property bool luminous: Luminous.inSettings(root)

  Layout.fillWidth: true
  Layout.minimumWidth: 0
  Layout.topMargin: root.luminous ? Style.marginM + Style.marginXS : Style.marginXL
  spacing: Style.marginM
  Accessible.role: Accessible.Grouping
  Accessible.name: title
  Accessible.description: description

  default property alias content: contentColumn.data

  RowLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM
    visible: root.title !== "" || root.icon !== ""

    NSettingsIcon {
      icon: root.icon
      size: Math.round(24 * Style.uiScaleRatio)
      pointSize: Style.fontSizeL
      color: root.luminous ? Luminous.accent : HydraColor.mPrimary
      visible: root.icon !== "" && (!root.luminous || root.title === "")
      Layout.alignment: root.luminous ? Qt.AlignVCenter : Qt.AlignTop
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginXS

      RowLayout {
        id: titleRow
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS
        visible: root.title !== "" || (root.luminous && root.icon !== "")

        NSettingsIcon {
          icon: root.icon
          size: Math.round(24 * Style.uiScaleRatio)
          pointSize: Style.fontSizeL
          color: Luminous.accent
          visible: root.luminous && root.icon !== ""
          Layout.alignment: Qt.AlignVCenter
        }

        NText {
          id: titleText
          Layout.fillWidth: !root.luminous
          Layout.minimumWidth: 0
          Layout.alignment: root.luminous ? Qt.AlignVCenter : 0
          text: root.title
          pointSize: root.luminous ? Style.fontSizeL + 1 : Style.fontSizeL
          font.weight: Style.fontWeightSemiBold
          color: root.luminous ? Luminous.accent : HydraColor.mPrimary
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
          visible: root.title !== ""
          Accessible.ignored: true
        }

        Rectangle {
          visible: root.luminous && root.title !== ""
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          Layout.preferredHeight: Math.max(1, Style.borderS)
          Layout.alignment: Qt.AlignVCenter
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.alpha(Luminous.accent, 0.55) }
            GradientStop { position: 0.55; color: Qt.alpha(Luminous.accent, 0.2) }
            GradientStop { position: 1.0; color: "transparent" }
          }
        }

        Loader {
          id: headerActionLoader
          active: root.headerAction !== null
          visible: active
          sourceComponent: root.headerAction
          Layout.alignment: Qt.AlignVCenter
        }
      }

      NText {
        text: root.description
        pointSize: Style.fontSizeS
        color: HydraColor.mOnSurfaceVariant
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.leftMargin: root.luminous && root.icon !== "" ? Math.round(24 * Style.uiScaleRatio) + Style.marginS : 0
        visible: root.description !== ""
        elide: Text.ElideNone
        Accessible.ignored: true
      }
    }
  }

  // Fine divider keeps hierarchy legible without enclosing another card.
  Rectangle {
    Layout.fillWidth: true
    Layout.preferredHeight: Style.borderS
    visible: !root.luminous && (root.title !== "" || root.icon !== "")
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.0; color: Qt.alpha(HydraColor.mPrimary, 0.38) }
      GradientStop { position: 0.5; color: Qt.alpha(HydraColor.mOutline, 0.16) }
      GradientStop { position: 1.0; color: Qt.alpha(HydraColor.mTertiary, 0.28) }
    }
  }

  // Controls share one alignment, even on narrow panes; nested indentation
  // would consume the space their descriptions and editors need.
  ColumnLayout {
    id: contentColumn
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.marginM
  }
}
