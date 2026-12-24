import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.Media

DashboardCard {
  id: mediaCard
  styleKey: "media"
  styleRoot: true
  detailTransition: true
  detailTransitionDirection: "left"

  readonly property bool hasPlayer: MediaService.currentPlayer !== null
  readonly property bool motionActive: panelRoot && panelRoot.motionAllowed === true && panelRoot.dashboardPerformanceMode !== true
  readonly property string titleText: {
    if (!hasPlayer)
      return I18n.tr("panels.dashboard.mediaNoPlayer");
    const title = String(MediaService.trackTitle || "").trim();
    return title !== "" ? title : I18n.tr("panels.dashboard.mediaUnknownTrack");
  }
  readonly property string subtitleText: {
    if (!hasPlayer)
      return I18n.tr("panels.dashboard.mediaNoPlayerHint");
    const artist = String(MediaService.trackArtist || "").trim();
    if (artist !== "")
      return artist;
    if (MediaService.playerIdentity !== "")
      return MediaService.playerIdentity;
    return I18n.tr("panels.dashboard.mediaUnknownArtist");
  }

  color: panelRoot.componentColor("media", "background", panelRoot.musicActive ? panelRoot.m3PrimaryContainer : panelRoot.m3SurfaceContainerHigh)
  border.color: borderEffectVisible ? Qt.alpha(panelRoot.componentAccent("media"), 0.42) : "transparent"
  clip: true

  Behavior on color {
    enabled: mediaCard.motionActive
    ColorAnimation {
      duration: Math.max(0, Style.animationNormal)
      easing.type: Easing.OutCubic
    }
  }

  Behavior on border.color {
    enabled: mediaCard.motionActive
    ColorAnimation {
      duration: Math.max(0, Style.animationNormal)
      easing.type: Easing.OutCubic
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: mediaCard.radius
    color: panelRoot.componentAccent("media")
    opacity: panelRoot.musicActive ? 0.04 : 0
    Accessible.ignored: true
    Behavior on opacity {
      enabled: mediaCard.motionActive
      NumberAnimation {
        duration: Math.max(0, Style.animationNormal)
        easing.type: Easing.OutCubic
      }
    }
  }

  MusicVisualizer {
    panelRoot: mediaCard.panelRoot
    anchors.fill: parent
    anchors.margins: Math.round(4 * panelRoot.panelUnit)
    effect: panelRoot.mediaVisualizerEffect
    opacity: active ? 0.46 : 0.14
    active: !panelRoot.dashboardPerformanceMode && panelRoot.musicActive
    motion: panelRoot.motion
    options: panelRoot.motionOptions
    coverColor: compactCover.ambientColor
    clipRadius: Math.max(0, mediaCard.radius - Math.round(4 * panelRoot.panelUnit))
  }

  // Empty state: no controllable media player is available.
  Item {
    anchors.fill: parent
    anchors.margins: Style.marginM
    visible: !mediaCard.hasPlayer

    RowLayout {
      anchors.fill: parent
      spacing: Style.marginM

      Rectangle {
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: Math.round(44 * panelRoot.panelUnit)
        Layout.preferredHeight: Math.round(44 * panelRoot.panelUnit)
        radius: width / 2
        color: Qt.alpha(panelRoot.componentAccent("media"), 0.12)
        Accessible.ignored: true

        NIcon {
          anchors.centerIn: parent
          icon: "music"
          pointSize: Style.fontSizeXL
          color: panelRoot.componentAccent("media")
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: mediaCard.titleText
          color: panelRoot.componentText("media", true)
          pointSize: Style.fontSizeM
          font.weight: Style.fontWeightSemiBold
          elide: Text.ElideRight
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: mediaCard.subtitleText
          color: panelRoot.componentText("media", false)
          pointSize: Style.fontSizeXS
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          elide: Text.ElideRight
        }
      }

      SubmoduleButton {
        panelRoot: mediaCard.panelRoot
        targetView: "media"
        tooltipText: panelRoot.tr("details")
        Layout.alignment: Qt.AlignVCenter
      }
    }
  }

  // Active player: readable identity and compact controls.
  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginM
    spacing: Style.marginS
    visible: mediaCard.hasPlayer

    RowLayout {
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: Style.marginM

      MediaArtwork {
        id: compactCover
        panelRoot: mediaCard.panelRoot
        Layout.preferredWidth: Math.round(58 * panelRoot.panelUnit)
        Layout.preferredHeight: Math.round(58 * panelRoot.panelUnit)
        Layout.alignment: Qt.AlignVCenter
        source: MediaService.trackArtUrl
        radius: Style.radiusS
        fallbackIcon: "music"
        fallbackIconSize: Style.fontSizeXL
        borderColor: Qt.alpha(HydraColor.mOutline, 0.2)
        fallbackColor: panelRoot.componentAccent("media")
        samplingEnabled: true
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.marginXXS

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: panelRoot.tr("media")
          color: panelRoot.componentText("media", false)
          pointSize: Style.fontSizeXS
          font.weight: Style.fontWeightSemiBold
          elide: Text.ElideRight
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: mediaCard.titleText
          color: panelRoot.componentText("media", true)
          font.weight: Style.fontWeightSemiBold
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          elide: Text.ElideRight
        }

        NText {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          text: mediaCard.subtitleText
          color: panelRoot.componentText("media", false)
          pointSize: Style.fontSizeS
          elide: Text.ElideRight
        }
      }

      NIconButton {
        Layout.alignment: Qt.AlignVCenter
        icon: MediaService.isPlaying ? "player-pause" : "player-play"
        baseSize: Math.round(36 * panelRoot.panelUnit)
        tooltipText: MediaService.isPlaying ? I18n.tr("common.pause") : I18n.tr("common.play")
        enabled: mediaCard.hasPlayer
        onClicked: MediaService.playPause()
        colorBg: panelRoot.componentAccent("media")
        colorFg: HydraColor.mOnPrimary
      }

      SubmoduleButton {
        panelRoot: mediaCard.panelRoot
        targetView: "media"
        tooltipText: panelRoot.tr("details")
        Layout.alignment: Qt.AlignVCenter
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginS

      NIconButton {
        Layout.alignment: Qt.AlignVCenter
        icon: "player-track-prev"
        baseSize: Math.round(26 * panelRoot.panelUnit)
        tooltipText: I18n.tr("common.previous")
        enabled: MediaService.canGoPrevious
        onClicked: MediaService.previous()
        colorBg: HydraColor.mSurfaceContainerHighest
        colorFg: panelRoot.componentAccent("media")
      }

      MediaProgress {
        id: compactProgress
        panelRoot: mediaCard.panelRoot
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        visible: MediaService.trackLength > 0
        compact: true
        fillColor: panelRoot.componentAccent("media")
        cutoutColor: mediaCard.color
        timeColor: panelRoot.componentText("media", false)
        timePointSize: Style.fontSizeXS
      }

      Item {
        Layout.fillWidth: MediaService.trackLength <= 0
        visible: MediaService.trackLength <= 0
      }

      NIconButton {
        Layout.alignment: Qt.AlignVCenter
        icon: "player-track-next"
        baseSize: Math.round(26 * panelRoot.panelUnit)
        tooltipText: I18n.tr("common.next")
        enabled: MediaService.canGoNext
        onClicked: MediaService.next()
        colorBg: HydraColor.mSurfaceContainerHighest
        colorFg: panelRoot.componentAccent("media")
      }
    }
  }
}
