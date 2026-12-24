import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Services.System
import qs.Services.UI
import qs.Widgets
import "NotificationUtils.js" as NotifUtils

// One notification row shared by the compact and detailed grouped dashboard.
Item {
  id: notificationRow

  required property var panelRoot

  property var row: null
  property bool compact: false

  readonly property string notificationId: notificationRow.row ? String(notificationRow.row.notificationId || "") : ""
  readonly property string appKey: notificationRow.row ? String(notificationRow.row.appKey || "") : ""
  readonly property string appName: notificationRow.row ? String(notificationRow.row.appName || "") : ""
  readonly property string summary: notificationRow.row ? String(notificationRow.row.summary || "") : ""
  readonly property string body: notificationRow.row ? String(notificationRow.row.body || "") : ""
  readonly property real timestamp: notificationRow.row ? Number(notificationRow.row.timestamp || 0) : 0
  readonly property int urgency: notificationRow.row ? Number(notificationRow.row.urgency || 1) : 1
  readonly property string senderName: notificationRow.row ? String(notificationRow.row.senderName || "") : ""
  readonly property string avatarImage: notificationRow.row ? String(notificationRow.row.avatarImage || "") : ""
  readonly property string actionsJson: notificationRow.row ? String(notificationRow.row.actionsJson || "[]") : "[]"
  readonly property bool recent: notificationRow.row ? Boolean(notificationRow.row.recent) : false

  readonly property var actionsList: notificationRow.panelRoot.parseNotificationActions(notificationRow.actionsJson)
  readonly property bool canExpand: notificationRow.body.length > 0 || notificationRow.actionsList.length > 0
  readonly property bool isExpanded: notificationRow.notificationId !== "" && notificationRow.panelRoot.expandedNotificationId === notificationRow.notificationId
  readonly property string senderLabel: NotifUtils.plainText(notificationRow.senderName || notificationRow.summary || notificationRow.appName || notificationRow.panelRoot.tr("unknownApp"))
  readonly property string avatarSource: NotifUtils.safeImageSource(notificationRow.avatarImage, ImageCacheService.notificationsDir)
  readonly property string timeText: notificationRow.timestamp > 0 ? notificationRow.panelRoot.notificationTimeText(new Date(notificationRow.timestamp)) : ""
  readonly property real avatarSize: Math.round((notificationRow.compact ? 28 : 32) * notificationRow.panelRoot.panelUnit)
  readonly property real actionButtonSize: Math.round(24 * notificationRow.panelRoot.panelUnit)
  readonly property int childIndent: Math.round(14 * notificationRow.panelRoot.panelUnit)
  readonly property bool motionActive: {
    const allowed = notificationRow.panelRoot ? notificationRow.panelRoot.motionAllowed : undefined;
    const base = allowed !== undefined ? Boolean(allowed) : Luminous.motion;
    return base && notificationRow.panelRoot && !notificationRow.panelRoot.dashboardPerformanceMode;
  }

  implicitHeight: contentColumn.implicitHeight + Style.marginS * 2
  clip: true

  Rectangle {
    anchors.fill: parent
    radius: Style.radiusS
    color: Qt.alpha(HydraColor.mPrimary, notificationRow.isExpanded ? 0.06 : 0)
    Accessible.ignored: true
    Behavior on color {
      enabled: notificationRow.motionActive
      ColorAnimation { duration: Style.animationFast }
    }
  }

  Rectangle {
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: notificationRow.childIndent + Style.marginS
    anchors.rightMargin: Style.marginS
    height: Style.borderS
    color: Qt.alpha(HydraColor.mOutline, 0.24)
    Accessible.ignored: true
  }

  Behavior on implicitHeight {
    enabled: notificationRow.motionActive
    NumberAnimation {
      duration: Style.animationNormal
      easing.type: Easing.OutCubic
    }
  }

  function toggleExpanded() {
    if (!notificationRow.canExpand || notificationRow.notificationId === "")
      return;
    notificationRow.panelRoot.expandedNotificationId = notificationRow.isExpanded ? "" : notificationRow.notificationId;
  }

  function activate() {
    if (notificationRow.notificationId === "")
      return;
    const actions = notificationRow.actionsList;
    const hasDefault = actions.some(action => action.identifier === "default");
    if (hasDefault && NotificationService.invokeAction(notificationRow.notificationId, "default"))
      return;
    NotificationService.focusSenderWindow(notificationRow.appName || "");
  }

  function handleContentTap() {
    if (notificationRow.isExpanded) {
      notificationRow.activate();
    } else if (notificationRow.canExpand) {
      notificationRow.panelRoot.expandedNotificationId = notificationRow.notificationId;
    } else {
      notificationRow.activate();
    }
  }

  function dismiss() {
    if (notificationRow.notificationId === "")
      return;
    if (notificationRow.panelRoot.expandedNotificationId === notificationRow.notificationId)
      notificationRow.panelRoot.expandedNotificationId = "";
    NotificationService.removeFromHistory(notificationRow.notificationId);
  }

  ColumnLayout {
    id: contentColumn

    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: notificationRow.childIndent + Style.marginS
    anchors.rightMargin: Style.marginS
    anchors.topMargin: Style.marginS
    anchors.bottomMargin: Style.marginS
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      RowLayout {
        id: clickArea

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Style.marginS
        Accessible.role: Accessible.Button
        Accessible.name: notificationRow.senderLabel + (notificationRow.body.length > 0 ? ", " + NotifUtils.plainText(notificationRow.body) : "")
        Accessible.description: notificationRow.timeText
        Accessible.onPressAction: notificationRow.handleContentTap()

        NotificationAvatar {
          Layout.preferredWidth: notificationRow.avatarSize
          Layout.preferredHeight: notificationRow.avatarSize
          Layout.alignment: Qt.AlignTop
          imageSource: notificationRow.avatarSource
          label: notificationRow.senderLabel
          circular: true
        }

        ColumnLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          spacing: Style.marginXXS

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.marginXS

            Rectangle {
              visible: notificationRow.recent
              Layout.preferredWidth: Math.max(5, Math.round(6 * notificationRow.panelRoot.panelUnit))
              Layout.preferredHeight: Layout.preferredWidth
              Layout.alignment: Qt.AlignVCenter
              radius: width / 2
              color: notificationRow.urgency === 2 ? HydraColor.mError : HydraColor.mPrimary
            }

            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: notificationRow.senderLabel
              pointSize: Style.fontSizeS
              font.weight: notificationRow.recent ? Style.fontWeightBold : Style.fontWeightSemiBold
              color: HydraColor.mOnSurface
              elide: Text.ElideRight
              maximumLineCount: 1
            }

            NText {
              visible: notificationRow.timeText !== ""
              text: notificationRow.timeText
              pointSize: Style.fontSizeXXS
              color: HydraColor.mOnSurfaceVariant
              font.family: Settings.data.ui.fontFixed
              Layout.alignment: Qt.AlignVCenter
            }
          }

          NText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            visible: notificationRow.body.length > 0 && !notificationRow.isExpanded
            text: notificationRow.body
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            textFormat: Text.StyledText
            wrapMode: Text.NoWrap
            maximumLineCount: 1
            elide: Text.ElideRight
          }
        }

        TapHandler {
          acceptedButtons: Qt.LeftButton
          onTapped: notificationRow.handleContentTap()
        }

        HoverHandler {
          cursorShape: Qt.PointingHandCursor
        }
      }

      RowLayout {
        Layout.alignment: Qt.AlignTop
        spacing: 0

        NIconButton {
          visible: notificationRow.canExpand
          icon: notificationRow.isExpanded ? "chevron-up" : "chevron-down"
          baseSize: notificationRow.actionButtonSize
          tooltipText: notificationRow.isExpanded ? notificationRow.panelRoot.tr("collapseNotification") : notificationRow.panelRoot.tr("expandNotification")
          onClicked: notificationRow.toggleExpanded()
        }

        NIconButton {
          icon: "x"
          baseSize: notificationRow.actionButtonSize
          tooltipText: notificationRow.panelRoot.tr("removeNotification")
          onClicked: notificationRow.dismiss()
        }
      }
    }

    NText {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      visible: notificationRow.isExpanded && notificationRow.body.length > 0
      text: notificationRow.body
      pointSize: Style.fontSizeS
      color: HydraColor.mOnSurfaceVariant
      textFormat: Text.StyledText
      wrapMode: Text.WordWrap
      maximumLineCount: 8
      elide: Text.ElideRight
      onLinkActivated: link => {
                         if (NotifUtils.isSafeExternalUrl(link))
                         Qt.openUrlExternally(link);
                       }
    }

    Flow {
      Layout.fillWidth: true
      visible: notificationRow.isExpanded && notificationRow.actionsList.length > 0
      spacing: Style.marginS

      Repeater {
        model: notificationRow.actionsList

        NButton {
          required property var modelData

          text: modelData.text || notificationRow.panelRoot.tr("notificationAction")
          icon: modelData.identifier === "default" ? "external-link" : ""
          fontSize: Style.fontSizeS
          implicitHeight: Math.round(26 * notificationRow.panelRoot.panelUnit)
          backgroundColor: HydraColor.mPrimaryContainer
          textColor: HydraColor.mOnPrimaryContainer
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: NotificationService.invokeAction(notificationRow.notificationId, modelData.identifier)
        }
      }
    }
  }
}
