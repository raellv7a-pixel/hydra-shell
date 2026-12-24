import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import "../../../../Helpers/AudioStreamMetadata.js" as StreamMetadata
import qs.Services.Media
DashboardCard {
  id: appVolumeRow

  required property var modelData
  readonly property var streamNode: modelData
  readonly property PwNodeAudio nodeAudio: streamNode?.audio ?? null
  readonly property bool streamMuted: nodeAudio?.muted ?? false
  readonly property real streamVolume: nodeAudio?.volume ?? 0
  readonly property string appName: StreamMetadata.name(streamNode, ThemeIcons)
  readonly property string streamTitle: StreamMetadata.title(streamNode, appName)
  readonly property bool motionAllowed: panelRoot.motionAllowed !== undefined ? panelRoot.motionAllowed === true : Luminous.motion
  readonly property bool rowActive: rowHover.hovered || appVolumeSlider.activeFocus

  PwObjectTracker {
    objects: appVolumeRow.streamNode ? [appVolumeRow.streamNode] : []
  }

  Layout.preferredHeight: Math.round((streamTitle ? 94 : 76) * panelRoot.panelUnit)
  color: rowActive ? HydraColor.blend(Style.materialFill(HydraColor.mSurfaceContainerHighest), HydraColor.mPrimary, 0.04) : Style.materialFill(HydraColor.mSurfaceContainerHighest)
  radius: Style.radiusS

  Behavior on color {
    ColorAnimation {
      duration: appVolumeRow.motionAllowed ? Style.animationFast : 0
      easing.type: Easing.OutCubic
    }
  }

  HoverHandler {
    id: rowHover
    blocking: false
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      IconImage {
        id: appIcon
        Layout.preferredWidth: Math.round(24 * panelRoot.panelUnit)
        Layout.preferredHeight: Layout.preferredWidth
        source: StreamMetadata.icon(appVolumeRow.streamNode, ThemeIcons)
        asynchronous: true
        opacity: appVolumeRow.streamMuted ? 0.62 : 1

        Behavior on opacity {
          NumberAnimation {
            duration: appVolumeRow.motionAllowed ? Style.animationFast : 0
            easing.type: Easing.OutCubic
          }
        }

        NIcon {
          anchors.fill: parent
          icon: "apps"
          visible: appIcon.status === Image.Error || appIcon.status === Image.Null
          color: HydraColor.mPrimary
        }
      }

      NText {
        Layout.fillWidth: true
        text: appVolumeRow.appName
        color: HydraColor.mOnSurface
        font.weight: Style.fontWeightSemiBold
        elide: Text.ElideRight
      }


      NText {
        text: Math.round(appVolumeRow.streamVolume * 100) + "%"
        color: appVolumeRow.streamMuted ? HydraColor.mOnSurfaceVariant : HydraColor.mOnSurface
        font.family: Settings.data.ui.fontFixed

        Behavior on color {
          ColorAnimation {
            duration: appVolumeRow.motionAllowed ? Style.animationFast : 0
            easing.type: Easing.OutCubic
          }
        }
      }

      NIconButton {
        icon: appVolumeRow.streamMuted ? "volume-off" : "volume"
        baseSize: Math.round(26 * panelRoot.panelUnit)
        tooltipText: appVolumeRow.streamMuted ? I18n.tr("tooltips.unmute") : I18n.tr("tooltips.mute")
        onClicked: AudioService.setPanelAppStreamMuted(appVolumeRow.streamNode, !appVolumeRow.streamMuted)
      }
    }
    NText {
      visible: appVolumeRow.streamTitle !== ""
      Layout.fillWidth: true
      text: appVolumeRow.streamTitle
      color: HydraColor.mOnSurfaceVariant
      elide: Text.ElideRight
      pointSize: Style.fontSizeXS
    }

    NSlider {
      id: appVolumeSlider
      luminous: true
      Layout.fillWidth: true
      from: 0
      to: AudioService.maxVolume
      stepSize: 0.01
      value: appVolumeRow.streamVolume
      enabled: appVolumeRow.streamNode?.ready === true && appVolumeRow.nodeAudio !== null
      onMoved: AudioService.setPanelAppStreamVolume(appVolumeRow.streamNode, value)
    }
  }
}
