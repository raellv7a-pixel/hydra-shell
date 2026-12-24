import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import qs.Commons
import qs.Widgets

DashboardCard {
  id: shortcutsCard

  styleKey: "shortcuts"
  styleRoot: true
  clip: true

  readonly property var leftShortcuts: Settings.data.controlCenter.shortcuts?.left || []
  readonly property var rightShortcuts: Settings.data.controlCenter.shortcuts?.right || []
  readonly property int totalShortcuts: leftShortcuts.length + rightShortcuts.length

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        Layout.alignment: Qt.AlignTop
        icon: "puzzle"
        pointSize: Style.fontSizeXL
        color: panelRoot.componentAccent("shortcuts")
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          text: I18n.tr("common.shortcuts")
          font.weight: Style.fontWeightSemiBold
          color: panelRoot.componentText("shortcuts", true)
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }

        NText {
          Layout.fillWidth: true
          text: shortcutsCard.totalShortcuts > 0 ? (shortcutsCard.totalShortcuts + " " + I18n.tr("common.active").toLowerCase()) : I18n.tr("panels.dashboard.settings")
          pointSize: Style.fontSizeS
          color: panelRoot.componentText("shortcuts", false)
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      ColumnLayout {
        anchors.fill: parent
        spacing: Style.marginS
        visible: shortcutsCard.totalShortcuts > 0

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS
          visible: shortcutsCard.leftShortcuts.length > 0

          Repeater {
            model: shortcutsCard.leftShortcuts
            delegate: ControlCenterWidgetLoader {
              required property var modelData
              required property int index

              Layout.fillWidth: false
              widgetId: (modelData.id !== undefined ? modelData.id : "")
              widgetScreen: panelRoot.activeScreen
              widgetProps: {
                "widgetId": modelData.id,
                "section": "quickSettings",
                "sectionWidgetIndex": index,
                "sectionWidgetsCount": shortcutsCard.leftShortcuts.length,
                "widgetSettings": modelData
              }
              Layout.alignment: Qt.AlignVCenter
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginS
          visible: shortcutsCard.rightShortcuts.length > 0

          Repeater {
            model: shortcutsCard.rightShortcuts
            delegate: ControlCenterWidgetLoader {
              required property var modelData
              required property int index

              Layout.fillWidth: false
              widgetId: (modelData.id !== undefined ? modelData.id : "")
              widgetScreen: panelRoot.activeScreen
              widgetProps: {
                "widgetId": modelData.id,
                "section": "quickSettings",
                "sectionWidgetIndex": index,
                "sectionWidgetsCount": shortcutsCard.rightShortcuts.length,
                "widgetSettings": modelData
              }
              Layout.alignment: Qt.AlignVCenter
            }
          }
        }

        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true
        }
      }

      ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width, Math.round(220 * shortcutsCard.panelRoot.panelUnit))
        spacing: Style.marginS
        visible: shortcutsCard.totalShortcuts === 0

        NIcon {
          Layout.alignment: Qt.AlignHCenter
          icon: "puzzle"
          pointSize: Style.fontSizeL
          color: panelRoot.componentText("shortcuts", false)
          opacity: 0.7
          Accessible.ignored: true
        }

        NText {
          Layout.fillWidth: true
          text: panelRoot.tr("noExtensionWidgets")
          pointSize: Style.fontSizeS
          color: panelRoot.componentText("shortcuts", false)
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.WordWrap
          elide: Text.ElideNone
        }
      }
    }
  }
}
