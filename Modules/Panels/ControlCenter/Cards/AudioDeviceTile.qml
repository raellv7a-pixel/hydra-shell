import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
DashboardCard {
  id: audioDeviceTile

  property string titleText: ""
  property string valueText: ""
  property string iconName: ""
  property bool muted: false
  property var devices: []
  property string currentDeviceKey: ""
  property bool reactive: false
  property var motion: panelRoot.motion
  property var options: panelRoot.motionOptions
  signal toggleMuted
  signal deviceSelected(string key)

  readonly property bool motionAllowed: panelRoot.motionAllowed !== undefined ? panelRoot.motionAllowed === true : Luminous.motion
  readonly property bool reactiveHover: hoverHandler.hovered && enabled
  readonly property real reactiveLevel: {
    if (!reactive || muted || !motionAllowed || !motion)
      return 0;
    if (motion.running !== true)
      return 0;
    const o = options;
    const raw = o && typeof o === "object" ? Number(o.intensity) : 1;
    const intensity = Number.isFinite(raw) ? Math.max(0, Math.min(4, raw)) : 1;
    const e = Number(motion.energy) || 0;
    const b = Number(motion.bass) || 0;
    return Math.max(0, Math.min(1, (e * 0.5 + b * 0.5) * intensity));
  }

  Layout.preferredHeight: Math.round(102 * panelRoot.panelUnit)
  color: reactiveHover ? HydraColor.blend(panelRoot.m3SurfaceContainerHigh, HydraColor.mPrimary, 0.045) : panelRoot.m3SurfaceContainerHigh
  radius: Style.radiusS
  clip: true

  Behavior on color {
    ColorAnimation {
      duration: audioDeviceTile.motionAllowed ? Style.animationFast : 0
      easing.type: Easing.OutCubic
    }
  }

  HoverHandler {
    id: hoverHandler
    blocking: false
  }

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        icon: audioDeviceTile.iconName
        pointSize: Style.fontSizeL
        color: audioDeviceTile.muted ? HydraColor.mError : (audioDeviceTile.reactiveLevel > 0.01 ? HydraColor.blend(HydraColor.mPrimary, HydraColor.mTertiary, 0.18 + audioDeviceTile.reactiveLevel * 0.4) : HydraColor.mPrimary)
      }

      NText {
        Layout.fillWidth: true
        text: audioDeviceTile.titleText
        color: HydraColor.mOnSurfaceVariant
        pointSize: Style.fontSizeS
        elide: Text.ElideRight
      }

      NIconButton {
        icon: audioDeviceTile.muted ? "volume-off" : "volume"
        baseSize: Math.round(26 * panelRoot.panelUnit)
        tooltipText: audioDeviceTile.muted ? I18n.tr("tooltips.unmute") : I18n.tr("tooltips.mute")
        onClicked: audioDeviceTile.toggleMuted()
      }
    }

    NComboBox {
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(34 * panelRoot.panelUnit)
      model: audioDeviceTile.devices
      currentKey: audioDeviceTile.currentDeviceKey
      placeholder: audioDeviceTile.valueText
      minimumWidth: Math.max(88, audioDeviceTile.width - Style.marginM * 2)
      popupHeight: 240
      enabled: audioDeviceTile.devices.length > 0
      onSelected: key => audioDeviceTile.deviceSelected(key)
    }
  }
}
