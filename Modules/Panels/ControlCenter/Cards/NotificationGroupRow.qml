import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Widgets
import "NotificationUtils.js" as NotifUtils

Item {
  id: root

  required property var panelRoot

  property var row: null
  property bool compact: false

  readonly property string appKey: root.row ? String(root.row.appKey || "") : ""
  readonly property string appName: root.row ? String(root.row.appName || "") : ""
  readonly property string appIcon: root.row ? String(root.row.appIcon || "") : ""
  readonly property int count: root.row ? Number(root.row.count || 0) : 0
  readonly property int unreadCount: root.row ? Number(root.row.unreadCount || 0) : 0
  readonly property string latestPreview: root.row ? String(root.row.latestPreview || "") : ""
  readonly property real latestTimestamp: root.row ? Number(root.row.latestTimestamp || 0) : 0
  readonly property bool expanded: root.row ? Boolean(root.row.expanded) : false
  readonly property real iconSize: Math.round((root.compact ? 30 : 34) * root.panelRoot.panelUnit)
  readonly property string timeText: root.latestTimestamp > 0 ? root.panelRoot.notificationTimeText(new Date(root.latestTimestamp)) : ""

  implicitHeight: contentRow.implicitHeight + Style.marginS * 2
  clip: true


  function toggleExpanded() {
    if (root.appKey === "")
      return;
    NotificationService.toggleNotificationAppExpanded(root.appKey);
  }

  RowLayout {
    id: contentRow

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.marginS
    spacing: Style.marginS

    RowLayout {
      id: summaryArea

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.marginM
      Accessible.role: Accessible.Button
      Accessible.name: root.appName + ", " + root.count + " " + root.panelRoot.tr("notifications") + (root.unreadCount > 0 ? ", " + root.unreadCount + " " + root.panelRoot.tr("unreadNotifications") : "")
      Accessible.description: NotifUtils.plainText(root.latestPreview)
      Accessible.onPressAction: root.toggleExpanded()

      Item {
        Layout.preferredWidth: root.iconSize
        Layout.preferredHeight: root.iconSize
        Layout.alignment: Qt.AlignVCenter
        readonly property bool discordFallback: !root.appIcon && /(^|\.)discord(-canary|-ptb)?$/i.test(root.appKey)

        NotificationAvatar {
          anchors.fill: parent
          visible: !parent.discordFallback
          imageSource: root.appIcon
          label: root.appName
          circular: false
        }

        NIcon {
          anchors.centerIn: parent
          visible: parent.discordFallback
          icon: "brand-discord"
          pointSize: Style.fontSizeXL
          color: HydraColor.mPrimary
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginXXS

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginXS

          Rectangle {
            visible: root.unreadCount > 0
            Layout.preferredWidth: Math.max(5, Math.round(6 * root.panelRoot.panelUnit))
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
            radius: width / 2
            color: HydraColor.mPrimary
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.appName
            pointSize: Style.fontSizeS
            font.weight: root.unreadCount > 0 ? Style.fontWeightBold : Style.fontWeightSemiBold
            color: HydraColor.mOnSurface
            elide: Text.ElideRight
            maximumLineCount: 1
          }

          Rectangle {
            visible: root.count > 0
            Layout.preferredHeight: Math.max(Math.round(16 * root.panelRoot.panelUnit), countLabel.implicitHeight + Style.marginXXS * 2)
            Layout.preferredWidth: Math.max(Layout.preferredHeight, countLabel.implicitWidth + Style.marginXS * 2)
            radius: height / 2
            color: root.unreadCount > 0 ? HydraColor.mPrimaryContainer : Qt.alpha(HydraColor.mOnSurfaceVariant, 0.12)

            NText {
              id: countLabel

              anchors.centerIn: parent
              text: root.count > 99 ? "99+" : String(root.count)
              pointSize: Style.fontSizeXXS
              font.weight: Style.fontWeightSemiBold
              color: root.unreadCount > 0 ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
            }
          }

          NText {
            visible: root.timeText !== ""
            text: root.timeText
            pointSize: Style.fontSizeXXS
            color: HydraColor.mOnSurfaceVariant
            font.family: Settings.data.ui.fontFixed
            Layout.alignment: Qt.AlignVCenter
          }
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          visible: text !== ""
          text: root.latestPreview
          pointSize: Style.fontSizeS
          color: root.unreadCount > 0 ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
          font.weight: root.unreadCount > 0 ? Style.fontWeightMedium : Style.fontWeightRegular
          textFormat: Text.PlainText
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
          maximumLineCount: 1
        }
      }

      TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: root.toggleExpanded()
      }

      HoverHandler {
        cursorShape: Qt.PointingHandCursor
      }
    }

    NIconButton {
      Layout.alignment: Qt.AlignVCenter
      icon: root.expanded ? "chevron-up" : "chevron-down"
      baseSize: Math.round(26 * root.panelRoot.panelUnit)
      tooltipText: root.expanded ? root.panelRoot.tr("collapseAppNotifications") : root.panelRoot.tr("expandAppNotifications")
      onClicked: root.toggleExpanded()
    }
  }
}
