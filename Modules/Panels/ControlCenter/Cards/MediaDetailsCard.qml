import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.Media

DashboardCard {
  id: mediaDetailsCard

  styleKey: "media"
  styleRoot: true
  detailTransition: true
  detailTransitionDirection: "right"
  clip: true

  readonly property bool hasPlayer: MediaService.currentPlayer !== null
  readonly property bool motionActive: panelRoot && panelRoot.motionAllowed === true && panelRoot.dashboardPerformanceMode !== true
  readonly property var availablePlayers: MediaService.getAvailablePlayers()
  readonly property int playerCount: availablePlayers ? availablePlayers.length : 0
  readonly property string titleText: {
    const title = String(MediaService.trackTitle || "").trim();
    return title !== "" ? title : I18n.tr("panels.dashboard.mediaUnknownTrack");
  }
  readonly property string artistText: {
    const artist = String(MediaService.trackArtist || "").trim();
    if (artist !== "")
      return artist;
    if (MediaService.playerIdentity !== "")
      return MediaService.playerIdentity;
    return I18n.tr("panels.dashboard.mediaUnknownArtist");
  }
  readonly property color ambientColor: heroArtwork.ambientColor
  readonly property real statusPulse: {
    if (!motionActive || !panelRoot.motion || panelRoot.motion.running !== true)
      return 0;
    return Math.max(0, Math.min(1, Number(panelRoot.motion.energy || 0)));
  }

  readonly property bool lyricsEmptyList: !LyricsService.lyrics || LyricsService.lyrics.length === 0
  readonly property string lyricsFirstLine: lyricsEmptyList ? "" : String(LyricsService.lyrics[0] || "")
  readonly property bool showLyricsMessage: !hasPlayer || String(MediaService.trackTitle || "").trim() === "" || LyricsService.isLoading || lyricsEmptyList || LyricsService.currentStatus !== "" || (!LyricsService.hasSyncedLyrics && lyricsFirstLine === "♪")
  readonly property string lyricsMessageTitle: {
    if (!hasPlayer)
      return I18n.tr("panels.dashboard.mediaNoPlayer");
    if (lyricsEmptyList)
      return I18n.tr("panels.dashboard.mediaNoLyrics");
    if (LyricsService.isLoading || LyricsService.currentStatus !== "")
      return lyricsFirstLine !== "" ? lyricsFirstLine : I18n.tr("panels.dashboard.mediaNoLyrics");
    return lyricsFirstLine;
  }
  readonly property string lyricsMessageDetail: {
    if (!hasPlayer)
      return I18n.tr("panels.dashboard.mediaNoPlayerHint");
    if (!LyricsService.isLoading && LyricsService.currentStatus !== "" && lyricsFirstLine !== LyricsService.currentStatus)
      return LyricsService.currentStatus;
    return "";
  }
  readonly property string lyricsMessageIcon: {
    if (LyricsService.isLoading)
      return "search";
    if (LyricsService.currentStatus !== "")
      return "alert-circle";
    return "music";
  }

  property int pageIndex: 0

  Component.onCompleted: MediaService.highFrequencyPositionRequests++
  Component.onDestruction: MediaService.highFrequencyPositionRequests--

  ColumnLayout {
    anchors.fill: parent
    anchors.margins: Style.marginL
    spacing: Style.marginM

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.marginM

      NIconButton {
        icon: "chevron-left"
        baseSize: Math.round(30 * panelRoot.panelUnit)
        tooltipText: panelRoot.tr("back")
        onClicked: panelRoot.activeDetailView = ""
      }

      NText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        text: panelRoot.tr("media")
        pointSize: Style.fontSizeXL
        font.weight: Style.fontWeightSemiBold
        color: HydraColor.mOnSurface
        elide: Text.ElideRight
      }

      Rectangle {
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: statusRow.implicitWidth + Style.marginM * 2
        implicitHeight: Math.round(26 * panelRoot.panelUnit)
        radius: height / 2
        color: MediaService.isPlaying ? HydraColor.mPrimaryContainer : HydraColor.mSurfaceContainerHighest

        RowLayout {
          id: statusRow
          anchors.centerIn: parent
          spacing: Style.marginXS

          Rectangle {
            width: Math.round(6 * panelRoot.panelUnit)
            height: width
            radius: width / 2
            color: MediaService.isPlaying ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
            opacity: MediaService.isPlaying ? 0.72 + mediaDetailsCard.statusPulse * 0.28 : 0.7
            Accessible.ignored: true
          }

          NText {
            text: MediaService.isPlaying ? panelRoot.tr("playing") : panelRoot.tr("idle")
            pointSize: Style.fontSizeXS
            font.weight: Style.fontWeightMedium
            color: MediaService.isPlaying ? HydraColor.mOnPrimaryContainer : HydraColor.mOnSurfaceVariant
          }
        }
      }
    }

    NTabBar {
      id: mediaTabs
      Layout.fillWidth: true
      tabHeight: Math.round(30 * panelRoot.panelUnit)
      distributeEvenly: true
      luminous: true
      currentIndex: mediaDetailsCard.pageIndex
      onCurrentIndexChanged: {
        if (mediaDetailsCard.pageIndex !== currentIndex)
          mediaDetailsCard.pageIndex = currentIndex;
        if (mediaSwipeView.currentIndex !== currentIndex)
          mediaSwipeView.currentIndex = currentIndex;
      }

      NTabButton {
        text: I18n.tr("panels.dashboard.mediaTabPlayer")
        icon: "music"
        pointSize: Style.fontSizeXS
        tabIndex: 0
        checked: mediaTabs.currentIndex === 0
        luminous: true
      }

      NTabButton {
        text: I18n.tr("panels.dashboard.mediaTabLyrics")
        icon: "file-text"
        pointSize: Style.fontSizeXS
        tabIndex: 1
        checked: mediaTabs.currentIndex === 1
        luminous: true
      }
    }

    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true
      clip: true

      SwipeView {
        id: mediaSwipeView
        anchors.fill: parent
        clip: true
        currentIndex: mediaDetailsCard.pageIndex
        onCurrentIndexChanged: {
          if (mediaDetailsCard.pageIndex !== currentIndex)
            mediaDetailsCard.pageIndex = currentIndex;
          if (mediaTabs.currentIndex !== currentIndex)
            mediaTabs.currentIndex = currentIndex;
        }

        Item {
          id: playerPage

          Flickable {
            id: playerFlickable
            anchors.fill: parent
            contentWidth: width
            contentHeight: playerLayout.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            ColumnLayout {
              id: playerLayout
              width: parent.width
              spacing: Style.marginL

              DashboardCard {
                id: mediaArtworkCard
                panelRoot: mediaDetailsCard.panelRoot
                visible: mediaDetailsCard.hasPlayer
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? Math.round(430 * panelRoot.panelUnit) : 0
                color: panelRoot.m3SurfaceContainerHigh
                radius: Style.radiusM
                clip: true
                layer.enabled: true
                layer.effect: MultiEffect {
                  maskEnabled: true
                  maskSource: ShaderEffectSource {
                    sourceItem: Rectangle {
                      width: mediaArtworkCard.width
                      height: mediaArtworkCard.height
                      radius: mediaArtworkCard.radius
                      color: "black"
                    }
                  }
                }

                MediaArtwork {
                  panelRoot: mediaDetailsCard.panelRoot
                  anchors.fill: parent
                  source: MediaService.trackArtUrl
                  radius: mediaArtworkCard.radius
                  fallbackIcon: ""
                  showBorder: false
                  samplingEnabled: false
                  blurred: true
                  opacity: panelRoot.dashboardPerformanceMode ? 0.16 : 0.3
                }

                Rectangle {
                  anchors.fill: parent
                  color: Qt.alpha(HydraColor.mSurface, 0.18)
                  Accessible.ignored: true
                }

                Item {
                  anchors.fill: parent
                  opacity: panelRoot.mediaVisualizerEffect === "halo" ? 0.85 : 0.42
                  Accessible.ignored: true

                  MusicVisualizer {
                    panelRoot: mediaDetailsCard.panelRoot
                    width: parent.width
                    height: effect === "halo" ? width : parent.height
                    y: effect === "halo" ? Style.marginL + heroArtwork.y + (heroArtwork.height - height) / 2 : 0
                    effect: panelRoot.mediaVisualizerEffect
                    active: !panelRoot.dashboardPerformanceMode && panelRoot.musicActive
                    motion: panelRoot.motion
                    options: panelRoot.motionOptions
                    coverColor: mediaDetailsCard.ambientColor
                  }
                }

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: Style.marginL
                  spacing: Style.marginM

                  Item {
                    Layout.fillHeight: true
                  }

                  MediaArtwork {
                    id: heroArtwork
                    panelRoot: mediaDetailsCard.panelRoot
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.round((panelRoot.mediaVisualizerEffect === "halo" ? 144 : 196) * panelRoot.panelUnit)
                    Layout.preferredHeight: Layout.preferredWidth
                    source: MediaService.trackArtUrl
                    radius: panelRoot.mediaVisualizerEffect === "halo" ? width / 2 : Style.radiusM
                    fallbackIcon: "music"
                    fallbackIconSize: Style.fontSizeXXXL * 2
                    halo: true
                    haloPadding: Math.round(18 * panelRoot.panelUnit)
                    borderColor: Qt.alpha(HydraColor.mOutline, 0.3)
                    fallbackColor: panelRoot.componentAccent("media")
                    samplingEnabled: mediaDetailsCard.hasPlayer
                  }

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Style.marginXXS

                    NText {
                      Layout.fillWidth: true
                      Layout.minimumWidth: 0
                      text: mediaDetailsCard.titleText
                      color: HydraColor.mOnSurface
                      pointSize: Style.fontSizeXXL
                      font.weight: Style.fontWeightBold
                      horizontalAlignment: Text.AlignHCenter
                      wrapMode: Text.WordWrap
                      maximumLineCount: 2
                      elide: Text.ElideRight
                    }

                    NText {
                      Layout.fillWidth: true
                      Layout.minimumWidth: 0
                      text: mediaDetailsCard.artistText
                      color: HydraColor.mOnSurfaceVariant
                      pointSize: Style.fontSizeL
                      horizontalAlignment: Text.AlignHCenter
                      elide: Text.ElideRight
                    }
                  }

                  Item {
                    Layout.fillHeight: true
                  }

                  MediaProgress {
                    panelRoot: mediaDetailsCard.panelRoot
                    visible: MediaService.trackLength > 0
                    Layout.fillWidth: true
                    fillColor: panelRoot.componentAccent("media")
                    cutoutColor: panelRoot.componentColor("media", "background", panelRoot.m3SurfaceContainerHigh)
                    timeColor: HydraColor.mOnSurfaceVariant
                  }

                  RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Style.marginL

                    NIconButton {
                      icon: "player-track-prev"
                      baseSize: Math.round(36 * panelRoot.panelUnit)
                      tooltipText: I18n.tr("common.previous")
                      enabled: MediaService.canGoPrevious
                      onClicked: MediaService.previous()
                      colorBg: Qt.alpha(panelRoot.componentAccent("media"), 0.12)
                      colorFg: panelRoot.componentAccent("media")
                    }

                    NIconButton {
                      icon: MediaService.isPlaying ? "player-pause" : "player-play"
                      baseSize: Math.round(52 * panelRoot.panelUnit)
                      tooltipText: MediaService.isPlaying ? I18n.tr("common.pause") : I18n.tr("common.play")
                      enabled: MediaService.currentPlayer !== null
                      onClicked: MediaService.playPause()
                      colorBg: panelRoot.componentAccent("media")
                      colorFg: HydraColor.mOnPrimary
                    }

                    NIconButton {
                      icon: "player-track-next"
                      baseSize: Math.round(36 * panelRoot.panelUnit)
                      tooltipText: I18n.tr("common.next")
                      enabled: MediaService.canGoNext
                      onClicked: MediaService.next()
                      colorBg: Qt.alpha(panelRoot.componentAccent("media"), 0.12)
                      colorFg: panelRoot.componentAccent("media")
                    }
                  }

                  Item {
                    Layout.preferredHeight: Style.marginS
                  }
                }
              }

              DashboardCard {
                id: emptyMediaCard
                panelRoot: mediaDetailsCard.panelRoot
                visible: !mediaDetailsCard.hasPlayer
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? Math.round(240 * panelRoot.panelUnit) : 0
                color: panelRoot.m3SurfaceContainerHigh
                radius: Style.radiusM

                ColumnLayout {
                  anchors.centerIn: parent
                  width: Math.min(parent.width - Style.margin2L, Math.round(320 * panelRoot.panelUnit))
                  spacing: Style.marginM

                  Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.round(70 * panelRoot.panelUnit)
                    Layout.preferredHeight: Math.round(70 * panelRoot.panelUnit)
                    radius: width / 2
                    color: Qt.alpha(panelRoot.componentAccent("media"), 0.12)
                    Accessible.ignored: true

                    NIcon {
                      anchors.centerIn: parent
                      icon: "music"
                      pointSize: Style.fontSizeXXXL
                      color: panelRoot.componentAccent("media")
                    }
                  }

                  NText {
                    Layout.fillWidth: true
                    text: I18n.tr("panels.dashboard.mediaNoPlayer")
                    pointSize: Style.fontSizeXL
                    font.weight: Style.fontWeightSemiBold
                    color: HydraColor.mOnSurface
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }

                  NText {
                    Layout.fillWidth: true
                    text: I18n.tr("panels.dashboard.mediaNoPlayerHint")
                    pointSize: Style.fontSizeS
                    color: HydraColor.mOnSurfaceVariant
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                  }
                }
              }

              EasyEffectsCard {
                panelRoot: mediaDetailsCard.panelRoot
                Layout.fillWidth: true
              }

              DashboardCard {
                id: playersCard
                panelRoot: mediaDetailsCard.panelRoot
                visible: mediaDetailsCard.playerCount > 0
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? (playersHeader.implicitHeight + playersColumn.implicitHeight + Style.marginM * 2 + Style.marginS) : 0
                color: panelRoot.m3SurfaceContainerHigh
                radius: Style.radiusS

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: Style.marginM
                  spacing: Style.marginS

                  RowLayout {
                    id: playersHeader
                    Layout.fillWidth: true
                    spacing: Style.marginS

                    NText {
                      Layout.fillWidth: true
                      Layout.minimumWidth: 0
                      text: panelRoot.tr("players")
                      color: HydraColor.mOnSurface
                      font.weight: Style.fontWeightSemiBold
                      elide: Text.ElideRight
                    }

                    NText {
                      text: String(mediaDetailsCard.playerCount)
                      color: HydraColor.mOnSurfaceVariant
                      pointSize: Style.fontSizeXS
                      font.family: Settings.data.ui.fontFixed
                    }
                  }

                  ColumnLayout {
                    id: playersColumn
                    Layout.fillWidth: true
                    spacing: Style.marginS

                    Repeater {
                      model: mediaDetailsCard.availablePlayers

                      PlayerRow {
                        id: playerDelegate
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        panelRoot: mediaDetailsCard.panelRoot
                        playerData: playerDelegate.modelData
                        playerIndex: playerDelegate.index
                      }
                    }
                  }
                }
              }
            }
          }
        }

        Item {
          id: lyricsPage

          Item {
            anchors.fill: parent
            visible: mediaDetailsCard.showLyricsMessage

            ColumnLayout {
              anchors.centerIn: parent
              width: Math.min(parent.width - Style.margin2L, Math.round(320 * panelRoot.panelUnit))
              spacing: Style.marginM

              Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.round(58 * panelRoot.panelUnit)
                Layout.preferredHeight: Math.round(58 * panelRoot.panelUnit)
                radius: width / 2
                color: Qt.alpha(panelRoot.componentAccent("media"), 0.1)
                Accessible.ignored: true

                NIcon {
                  anchors.centerIn: parent
                  icon: mediaDetailsCard.lyricsMessageIcon
                  pointSize: Style.fontSizeXXL
                  color: panelRoot.componentAccent("media")
                }
              }

              NText {
                Layout.fillWidth: true
                text: mediaDetailsCard.lyricsMessageTitle
                color: HydraColor.mOnSurface
                pointSize: Style.fontSizeL
                font.weight: Style.fontWeightSemiBold
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }

              NText {
                Layout.fillWidth: true
                visible: mediaDetailsCard.lyricsMessageDetail !== ""
                text: mediaDetailsCard.lyricsMessageDetail
                color: HydraColor.mOnSurfaceVariant
                pointSize: Style.fontSizeS
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
              }
            }
          }

          ListView {
            id: lyricsList
            anchors.fill: parent
            visible: !mediaDetailsCard.showLyricsMessage
            clip: true
            spacing: Style.marginM
            model: LyricsService.lyrics
            currentIndex: LyricsService.currentLineIndex
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: height * 0.42
            preferredHighlightEnd: height * 0.58
            highlightMoveDuration: mediaDetailsCard.motionActive ? Style.animationNormal : 0
            highlightMoveVelocity: -1

            onModelChanged: Qt.callLater(function () {
              if (lyricsList.currentIndex >= 0)
                lyricsList.positionViewAtIndex(lyricsList.currentIndex, ListView.Center);
              else
                lyricsList.positionViewAtBeginning();
            })

            header: Item {
              width: 1
              height: LyricsService.hasSyncedLyrics ? Math.max(0, lyricsList.height * 0.4) : 0
            }

            footer: Item {
              width: 1
              height: LyricsService.hasSyncedLyrics ? Math.max(0, lyricsList.height * 0.4) : 0
            }

            delegate: Item {
              id: lyricLine
              required property string modelData
              required property int index

              readonly property bool activeLine: LyricsService.hasSyncedLyrics && index === LyricsService.currentLineIndex

              width: lyricsList.width
              height: lineText.implicitHeight + Style.marginM

              NText {
                id: lineText
                x: Style.marginL
                y: Style.marginXS
                width: parent.width - Style.marginL * 2
                text: lyricLine.modelData || "· · ·"
                color: lyricLine.activeLine ? HydraColor.mPrimary : HydraColor.mOnSurfaceVariant
                pointSize: lyricLine.activeLine ? Style.fontSizeL : Style.fontSizeM
                font.weight: lyricLine.activeLine ? Style.fontWeightBold : Style.fontWeightRegular
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                opacity: LyricsService.isLoading ? 0.5 : (lyricLine.activeLine || !LyricsService.hasSyncedLyrics ? 1.0 : 0.6)
                scale: lyricLine.activeLine ? 1.04 : 1.0
                transformOrigin: Item.Center

                Behavior on color {
                  enabled: mediaDetailsCard.motionActive
                  ColorAnimation {
                    duration: Math.max(0, Style.animationFast)
                  }
                }

                Behavior on opacity {
                  enabled: mediaDetailsCard.motionActive
                  NumberAnimation {
                    duration: Math.max(0, Style.animationFast)
                  }
                }

                Behavior on scale {
                  enabled: mediaDetailsCard.motionActive
                  NumberAnimation {
                    duration: Math.max(0, Style.animationNormal)
                    easing.type: Easing.OutCubic
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
