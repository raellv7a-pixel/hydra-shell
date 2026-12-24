import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

DashboardCard {
  id: easyEffectsCard

  readonly property bool motionActive: panelRoot && panelRoot.motionAllowed === true && panelRoot.dashboardPerformanceMode !== true
  readonly property bool hasPresets: panelRoot.easyEffectsPresets.length > 0

  Layout.fillWidth: true
  Layout.preferredHeight: easyEffectsLayout.implicitHeight + Style.marginM * 2
  color: panelRoot.m3SurfaceContainerHigh
  radius: Style.radiusS
  clip: true

  ColumnLayout {
    id: easyEffectsLayout
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIcon {
        icon: "adjustments-horizontal"
        pointSize: Style.fontSizeL
        color: HydraColor.mPrimary
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: panelRoot.tr("easyEffects")
        color: HydraColor.mOnSurface
        font.weight: Style.fontWeightSemiBold
        elide: Text.ElideRight
      }

      NIconButton {
        icon: "refresh"
        baseSize: Math.round(28 * panelRoot.panelUnit)
        tooltipText: panelRoot.tr("refresh")
        onClicked: panelRoot.refreshEasyEffects()
        colorBg: HydraColor.mSurfaceContainerHighest
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: Math.round(54 * panelRoot.panelUnit)
      color: Style.materialFill(HydraColor.mSurfaceContainerHighest)
      radius: Style.radiusS
      Accessible.ignored: true

      RowLayout {
        anchors.fill: parent
        anchors.margins: Style.marginS
        spacing: Math.round(6 * panelRoot.panelUnit)

        Repeater {
          model: 10

          Item {
            id: eqBand
            required property int index

            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real rawBandLevel: panelRoot.equalizerBandLevel(index, 10)
            readonly property real bandLevel: {
              if (!panelRoot.musicActive)
                return 0.18;
              if (!easyEffectsCard.motionActive)
                return 0.24 + 0.28 * Math.abs(Math.sin((index + 1) * 1.17));
              return rawBandLevel;
            }
            readonly property real barW: Math.max(4, Math.round(7 * panelRoot.panelUnit))
            readonly property color barColor: bandLevel > 0.72 ? HydraColor.mTertiary : (bandLevel > 0.4 ? HydraColor.mSecondary : HydraColor.mPrimary)
            property real peakLevel: 0

            onBandLevelChanged: {
              if (!easyEffectsCard.motionActive) {
                peakLevel = 0;
                return;
              }
              peakLevel = Math.max(peakLevel, bandLevel);
            }

            // Peak decays on the shared 50ms effect timer; snaps up instantly,
            // falls slowly (VU-meter behavior) and freezes without motion.
            Connections {
              target: panelRoot
              function onSliderEffectPhaseChanged() {
                if (!easyEffectsCard.motionActive) {
                  eqBand.peakLevel = 0;
                  return;
                }
                eqBand.peakLevel = Math.max(eqBand.bandLevel, eqBand.peakLevel - 0.035);
              }
            }

            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              width: eqBand.barW
              height: Math.max(Math.round(6 * panelRoot.panelUnit), parent.height * eqBand.bandLevel)
              radius: width / 2
              color: eqBand.barColor
              opacity: panelRoot.musicActive ? 0.86 : 0.42

              Behavior on height {
                enabled: easyEffectsCard.motionActive && panelRoot.musicActive && Style.motionTimeScale > 0
                NumberAnimation {
                  duration: Math.round(90 * Style.motionTimeScale)
                  easing.type: Easing.OutCubic
                }
              }
              Behavior on color {
                enabled: easyEffectsCard.motionActive
                ColorAnimation {
                  duration: Math.max(0, Style.animationNormal)
                }
              }
              Behavior on opacity {
                enabled: easyEffectsCard.motionActive
                NumberAnimation {
                  duration: Math.max(0, Style.animationFast)
                }
              }
            }

            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              y: parent.height - Math.max(Math.round(6 * panelRoot.panelUnit), parent.height * eqBand.peakLevel) - height
              width: eqBand.barW
              height: Math.max(2, Math.round(2 * panelRoot.panelUnit))
              radius: height / 2
              color: HydraColor.mTertiary
              visible: panelRoot.musicActive && easyEffectsCard.motionActive
              opacity: 0.85

              Behavior on y {
                enabled: easyEffectsCard.motionActive && panelRoot.musicActive && Style.motionTimeScale > 0
                NumberAnimation {
                  duration: Math.round(90 * Style.motionTimeScale)
                  easing.type: Easing.OutCubic
                }
              }
            }
          }
        }
      }
    }

    NButton {
      id: presetButton
      Layout.fillWidth: true
      implicitHeight: Math.round(36 * panelRoot.panelUnit)
      visible: easyEffectsCard.hasPresets
      enabled: panelRoot.easyEffectsAvailable
      luminous: true
      outlined: true
      text: panelRoot.activeEasyEffectsPreset !== "" ? panelRoot.activeEasyEffectsPreset : panelRoot.tr("easyEffectsPreset")
      icon: "chevron-down"
      fontSize: Style.fontSizeS
      iconSize: Style.fontSizeM
      horizontalAlignment: Qt.AlignLeft
      onClicked: {
        var items = [];
        for (var i = 0; i < panelRoot.easyEffectsPresets.length; i++) {
          items.push({
                       "label": panelRoot.easyEffectsPresets[i],
                       "action": panelRoot.easyEffectsPresets[i],
                       "icon": panelRoot.activeEasyEffectsPreset === panelRoot.easyEffectsPresets[i] ? "circle-filled" : "circle",
                       "visible": true
                     });
        }
        presetMenu.model = items;
        presetMenu.openAtItem(presetButton, 0, presetButton.height);
      }

      NContextMenu {
        id: presetMenu
        width: presetButton.width
        onTriggered: action => panelRoot.applyEasyEffectsPreset(action)
      }
    }

    NText {
      Layout.fillWidth: true
      visible: panelRoot.easyEffectsStatus !== "" || !easyEffectsCard.hasPresets
      text: panelRoot.easyEffectsStatus !== "" ? panelRoot.easyEffectsStatus : panelRoot.tr("easyEffectsNoPresets")
      color: HydraColor.mOnSurfaceVariant
      pointSize: Style.fontSizeXS
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      wrapMode: Text.WordWrap
      elide: Text.ElideNone
    }
  }
}
