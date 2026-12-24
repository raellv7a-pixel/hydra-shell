import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.Media

DashboardCard {
  id: playerRow

  property var playerData: null
  property int playerIndex: 0
  property bool hovered: false

  readonly property bool selected: playerIndex === MediaService.selectedPlayerIndex
  readonly property bool motionActive: panelRoot && panelRoot.motionAllowed === true && panelRoot.dashboardPerformanceMode !== true
  readonly property string playerLabel: panelRoot.playerLabel(playerData)
  readonly property string trackLabel: {
    if (!playerData)
      return "";
    const title = String(playerData.trackTitle || "").trim();
    return title !== "" ? title : panelRoot.tr("nothingPlaying");
  }

  Layout.preferredHeight: Math.round(52 * panelRoot.panelUnit)
  color: selected ? HydraColor.mPrimaryContainer : (hovered ? panelRoot.m3SurfaceContainerHigh : panelRoot.m3SurfaceContainerHighest)
  radius: Style.radiusS
  border.color: activeFocus ? panelRoot.componentAccent("media") : (selected ? Qt.alpha(HydraColor.mPrimary, 0.38) : "transparent")
  border.width: activeFocus ? Math.max(1, Style.borderM) : Style.borderS

  activeFocusOnTab: true
  Accessible.role: Accessible.RadioButton
  Accessible.name: playerLabel !== "" ? playerLabel + " — " + trackLabel : trackLabel
  Accessible.checked: selected
  Accessible.onPressAction: if (playerRow.enabled)
                              playerRow.activate()

  function activate() {
    if (playerRow.playerData)
      MediaService.switchToPlayer(playerRow.playerIndex);
  }

  Behavior on color {
    enabled: playerRow.motionActive
    ColorAnimation {
      duration: Math.max(0, Style.animationFast)
      easing.type: Easing.OutCubic
    }
  }

  Behavior on border.color {
    enabled: playerRow.motionActive
    ColorAnimation {
      duration: Math.max(0, Style.animationFast)
      easing.type: Easing.OutCubic
    }
  }

  RowLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    NIcon {
      icon: playerRow.selected ? "circle-filled" : "circle"
      pointSize: Style.fontSizeM
      color: playerRow.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: 0

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: playerRow.playerLabel
        color: playerRow.selected ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurface
        font.weight: Style.fontWeightSemiBold
        elide: Text.ElideRight
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: playerRow.trackLabel
        color: playerRow.selected ? Qt.alpha(HydraColor.mOnPrimaryContainer, 0.78) : HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeXS
        elide: Text.ElideRight
      }
    }

    NIcon {
      visible: playerRow.selected
      icon: "check"
      pointSize: Style.fontSizeS
      color: HydraColor.mOnPrimaryContainer
      Accessible.ignored: true
    }
  }

  MouseArea {
    id: rowMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton
    onEntered: playerRow.hovered = true
    onExited: playerRow.hovered = false
    onClicked: {
      playerRow.forceActiveFocus(Qt.MouseFocusReason);
      playerRow.activate();
    }
  }

  Keys.onReturnPressed: playerRow.activate()
  Keys.onSpacePressed: playerRow.activate()
}
