import QtMultimedia
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Central 16:9 preview for an XExplore result with its download/apply actions.
FocusScope {
  id: root

  property var item: null
  property string sourceLabel: ""
  property string previewPath: ""
  property bool busy: false
  property string statusText: ""
  property string errorText: ""

  signal closeRequested
  signal downloadRequested
  signal applyRequested

  readonly property bool hasVideo: root.item !== null && root.item.media === "video" && root.videoUrl !== ""
  readonly property string videoUrl: root.item ? (root.item.videoUrl || "") : ""
  readonly property bool localItem: root.item !== null && (root.item.kind === "local" || root.item.sourceId === "library" || root.item.sourceId === "favorites")
  readonly property string imageUrl: {
    if (root.previewPath !== "") {
      return root.previewPath;
    }
    if (!root.item) {
      return "";
    }
    return root.item.preview || root.item.fullUrl || root.item.thumb || "";
  }
  readonly property real scale: Style.uiScaleRatio
  readonly property real cardWidth: Math.max(280 * scale, Math.min(root.width - Style.margin2XL, 1030 * scale))
  readonly property real previewHeight: Math.max(150 * scale, Math.min(cardWidth * 9 / 16, root.height - Style.margin2XL - 150 * scale))
  readonly property real revealStart: Style.motionEnabled ? 0.985 : 1
  property real reveal: 0
  property bool playing: false

  visible: root.item !== null
  enabled: visible
  z: 100
  activeFocusOnTab: false

  function t(key, fallback) {
    const value = I18n.tr(key);
    return (!I18n.isLoaded || value === key || value.indexOf("!!") === 0) ? fallback : value;
  }

  onItemChanged: {
    if (root.item !== null) {
      if (Style.motionEnabled) {
        root.reveal = 0;
        openAnimation.restart();
      } else {
        root.reveal = 1;
      }
      root.forceActiveFocus();
      player.stop();
      root.playing = false;
      if (root.hasVideo) {
        player.source = root.videoUrl;
        if (Style.motionEnabled) {
          player.play();
          root.playing = true;
        }
      }
    } else {
      openAnimation.stop();
      root.reveal = 0;
      player.stop();
      root.playing = false;
    }
  }

  onHasVideoChanged: {
    if (root.hasVideo) {
      player.source = root.videoUrl;
      if (Style.motionEnabled) {
        player.play();
        root.playing = true;
      }
    } else {
      player.stop();
      root.playing = false;
    }
  }

  Keys.onEscapePressed: event => {
    root.closeRequested();
    event.accepted = true;
  }

  ParallelAnimation {
    id: openAnimation
    NumberAnimation {
      target: root
      property: "reveal"
      from: root.revealStart
      to: 1
      duration: Style.animationFast
      easing.type: Easing.OutCubic
    }
  }

  Rectangle {
    anchors.fill: parent
    color: Qt.rgba(HydraColor.mSurfaceContainerLowest.r, HydraColor.mSurfaceContainerLowest.g, HydraColor.mSurfaceContainerLowest.b, 0.74 * root.reveal)

    MouseArea {
      anchors.fill: parent
      onClicked: root.closeRequested()
    }
  }

  NBox {
    id: card

    anchors.centerIn: parent
    width: root.cardWidth
    height: cardColumn.implicitHeight + Style.margin2L
    color: HydraColor.mSurfaceContainerLow
    radius: Style.radiusL
    opacity: root.reveal
    scale: root.revealStart + (1 - root.revealStart) * root.reveal
    border.width: Style.borderS
    border.color: Qt.alpha(HydraColor.mPrimary, 0.35)

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      hoverEnabled: true
    }

    ColumnLayout {
      id: cardColumn
      anchors.fill: parent
      anchors.margins: Style.marginL
      spacing: Style.marginM

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        ColumnLayout {
          Layout.fillWidth: true
          spacing: 0

          NText {
            Layout.fillWidth: true
            text: root.item ? (root.item.title || root.item.id || root.t("wallpaper.live-video.unnamed", "Wallpaper")) : ""
            pointSize: Style.fontSizeL
            font.weight: Style.fontWeightBold
            color: HydraColor.mOnSurface
            elide: Text.ElideRight
          }

          NText {
            Layout.fillWidth: true
            text: {
              if (!root.item) {
                return "";
              }
              const parts = [];
              if (root.sourceLabel !== "") {
                parts.push(root.sourceLabel);
              }
              if (root.item.resolution) {
                parts.push(root.item.resolution);
              }
              if (root.item.fileSize > 0) {
                parts.push(root.formatSize(root.item.fileSize));
              }
              if (root.item.attribution) {
                parts.push(root.item.attribution);
              }
              return parts.join(" · ");
            }
            pointSize: Style.fontSizeXS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideRight
          }
        }

        NIconButton {
          icon: "close"
          tooltipText: I18n.tr("common.close")
          baseSize: 32
          colorBg: HydraColor.mSurfaceContainerHigh
          colorBgHover: HydraColor.mSurfaceContainerHighest
          colorFg: HydraColor.mOnSurfaceVariant
          colorFgHover: HydraColor.mOnSurface
          colorBorder: "transparent"
          colorBorderHover: "transparent"
          onClicked: root.closeRequested()
        }
      }

      Rectangle {
        Layout.fillWidth: true
        Layout.preferredWidth: card.width - Style.margin2L
        Layout.preferredHeight: root.previewHeight
        radius: Style.radiusM
        color: HydraColor.mSurfaceContainerLowest
        clip: true

        Image {
          id: previewImage
          anchors.fill: parent
          source: root.imageUrl
          sourceSize: Qt.size(Math.round(width), Math.round(height))
          asynchronous: true
          cache: true
          smooth: true
          fillMode: Image.PreserveAspectFit
          visible: !root.hasVideo || !root.playing
        }

        VideoOutput {
          id: videoOutput
          anchors.fill: parent
          visible: root.hasVideo && (root.playing || player.position > 0)
          fillMode: VideoOutput.PreserveAspectFit
        }

        MediaPlayer {
          id: player
          videoOutput: videoOutput
          loops: MediaPlayer.Infinite
          audioOutput: AudioOutput {
            muted: true
          }
          onErrorOccurred: {
            if (root.hasVideo) {
              root.playing = false;
            }
          }
        }

        MouseArea {
          anchors.fill: parent
          enabled: root.hasVideo
          hoverEnabled: true
          cursorShape: root.hasVideo ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: {
            if (root.playing) {
              player.pause();
              root.playing = false;
            } else {
              player.play();
              root.playing = true;
            }
          }
        }

        NBusyIndicator {
          anchors.centerIn: parent
          visible: !root.busy && previewImage.status === Image.Loading && !root.hasVideo
          running: visible && Style.motionEnabled
          size: 30 * root.scale
        }

        NIcon {
          anchors.centerIn: parent
          visible: previewImage.status === Image.Error && !root.hasVideo
          icon: "alert-circle"
          pointSize: Style.fontSizeXXL
          color: HydraColor.mOnSurfaceVariant
        }

        NIcon {
          anchors.centerIn: parent
          visible: root.hasVideo && !root.playing
          icon: "player-play"
          pointSize: Style.fontSizeXXL
          color: HydraColor.mOnSurface
          opacity: 0.85
        }

        Rectangle {
          anchors.fill: parent
          visible: root.busy
          color: Qt.rgba(HydraColor.mSurfaceContainerLowest.r, HydraColor.mSurfaceContainerLowest.g, HydraColor.mSurfaceContainerLowest.b, 0.55)

          ColumnLayout {
            anchors.centerIn: parent
            spacing: Style.marginS

            NBusyIndicator {
              Layout.alignment: Qt.AlignHCenter
              running: Style.motionEnabled
              size: 32 * root.scale
              color: HydraColor.mOnSurface
            }

            NText {
              Layout.alignment: Qt.AlignHCenter
              text: root.statusText
              pointSize: Style.fontSizeS
              color: HydraColor.mOnSurface
            }
          }
        }
      }

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.marginM

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.marginXXS

          NText {
            Layout.fillWidth: true
            visible: root.errorText !== ""
            text: root.errorText
            pointSize: Style.fontSizeS
            color: HydraColor.mError
            wrapMode: Text.WordWrap
          }

          NText {
            Layout.fillWidth: true
            visible: root.statusText !== "" && !root.busy && root.errorText === ""
            text: root.statusText
            pointSize: Style.fontSizeS
            color: HydraColor.mOnSurfaceVariant
            elide: Text.ElideMiddle
          }
        }

        NButton {
          visible: !root.localItem
          text: root.t("wallpaper.x-explore.download", "Baixar")
          icon: "download"
          fontSize: Style.fontSizeS
          enabled: !root.busy
          backgroundColor: HydraColor.mSurfaceContainerHigh
          textColor: HydraColor.mOnSurface
          hoverColor: HydraColor.mSurfaceContainerHighest
          textHoverColor: HydraColor.mOnSurface
          onClicked: root.downloadRequested()
        }

        NButton {
          text: root.t("wallpaper.x-explore.apply", "Aplicar")
          icon: "check"
          fontSize: Style.fontSizeS
          enabled: !root.busy
          onClicked: root.applyRequested()
        }
      }
    }
  }

  function formatSize(bytes) {
    const value = Number(bytes) || 0;
    if (value <= 0) {
      return "";
    }
    if (value >= 1024 * 1024 * 1024) {
      return (value / (1024 * 1024 * 1024)).toFixed(1) + " GB";
    }
    if (value >= 1024 * 1024) {
      return (value / (1024 * 1024)).toFixed(1) + " MB";
    }
    if (value >= 1024) {
      return Math.round(value / 1024) + " KB";
    }
    return value + " B";
  }
}
