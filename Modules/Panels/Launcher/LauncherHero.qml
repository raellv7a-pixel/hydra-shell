import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../../../Helpers/ColorsConvert.js" as ColorsConvert
import qs.Commons
import qs.Services.Power
import qs.Services.System
import qs.Widgets

Item {
  id: root
  required property var launcher
  property bool compact: false
  property alias currentIndex: pages.currentIndex
  readonly property bool presented: visible && launcher.isOpen
  readonly property bool contextEnabled: Settings.data.appLauncher.heroShowContext
  readonly property bool surfaceIsLight: ColorsConvert.isLightColor(HydraColor.mSurface.toString())
  readonly property color lightTone: surfaceIsLight ? HydraColor.mSurface : HydraColor.mOnSurface
  readonly property color darkTone: surfaceIsLight ? HydraColor.mOnSurface : HydraColor.mSurface
  readonly property bool lightText: Settings.data.appLauncher.heroTextContrast !== "dark"
  readonly property color foreground: lightText ? lightTone : darkTone
  readonly property color scrimColor: lightText ? HydraColor.mShadow : (surfaceIsLight ? HydraColor.mSurface : HydraColor.mOnSurface)
  readonly property string registrationId: "launcher-hero-" + (launcher.screen?.name || "default")
  readonly property bool statsPresented: presented && contextEnabled
  readonly property bool blurActive: presented && Settings.data.appLauncher.coverBlurEnabled && !PowerProfileService.hydraPerformanceMode && Math.max(0, Math.min(1, Settings.data.appLauncher.heroBlurIntensity)) > 0.01
  readonly property real blurAmount: Math.max(0, Math.min(1, Settings.data.appLauncher.heroBlurIntensity))
  property bool automaticChange: false
  onStatsPresentedChanged: {
    if (statsPresented) SystemStatService.registerComponent(registrationId);
    else SystemStatService.unregisterComponent(registrationId);
  }
  onPresentedChanged: if (!presented) { cooldown.stop(); wheelCooldown.stop(); }
  onContextEnabledChanged: if (!contextEnabled) pages.setCurrentIndex(0)
  Component.onDestruction: SystemStatService.unregisterComponent(registrationId)
  function reset() { pages.setCurrentIndex(0); }
  function handleWheel(event) {
    if (!presented || pages.count < 2 || Settings.data.appLauncher.ignoreMouseInput) return false;
    const x = event.pixelDelta.x || event.angleDelta.x;
    const y = event.pixelDelta.y || event.angleDelta.y;
    const delta = Math.abs(x) > Math.abs(y) ? x : y;
    if (!delta) return false;
    if (wheelCooldown.running) return true;
    const next = Math.max(0, Math.min(pages.count - 1, pages.currentIndex + (delta < 0 ? 1 : -1)));
    if (next === pages.currentIndex) return false;
    pages.setCurrentIndex(next);
    wheelCooldown.restart();
    return true;
  }
  Timer { id: wheelCooldown; interval: 220 }

  Timer {
    id: cooldown
    interval: 40000
  }
  Timer {
    interval: 20000
    repeat: true
    running: root.presented && pages.count > 1 && Settings.data.appLauncher.heroAutoRotate && Luminous.motion && !hover.hovered && !cooldown.running && !pages.contentItem.moving
    onTriggered: {
      root.automaticChange = true;
      pages.setCurrentIndex((pages.currentIndex + 1) % pages.count);
      root.automaticChange = false;
    }
  }
  HoverHandler { id: hover }
  Connections {
    target: pages.contentItem
    function onMovementStarted() { if (!root.automaticChange && root.presented) cooldown.restart(); }
  }
  NDropShadow {
    anchors.fill: surface
    source: surface
    autoPaddingEnabled: true
    shadowColor: HydraColor.mShadow
    shadowOpacity: Style.shadowOpacity * Style.opacityLight
    shadowHorizontalOffset: 0
    shadowVerticalOffset: Style.marginXXS
  }
  NBox {
    id: surface
    anchors.fill: parent
    radius: Style.radiusL
    color: Style.materialFill(HydraColor.mSurfaceContainerHigh)
    forceOpaque: true
    border.width: 0

    LauncherCover {
      anchors.fill: parent
      visible: path !== ""
      path: root.launcher.profileWallpaperPath
      radius: surface.radius
      blurAmount: root.blurActive ? root.blurAmount : 0
    }

    // Authored overlay preference dims the wallpaper without hiding it.
    Rectangle {
      anchors.fill: parent
      radius: surface.radius
      color: Qt.alpha(HydraColor.mShadow, Math.max(0, Math.min(1, Settings.data.appLauncher.coverOverlay)) * 0.20)
      Accessible.ignored: true
    }
    // Contrast protection follows the chosen text polarity, keeping the
    // wallpaper visible behind the reading zone.
    Rectangle {
      anchors.fill: parent
      radius: surface.radius
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Qt.alpha(root.scrimColor, root.lightText ? 0.62 : 0.56) }
        GradientStop { position: 0.58; color: Qt.alpha(root.scrimColor, root.lightText ? 0.30 : 0.24) }
        GradientStop { position: 1.0; color: Qt.alpha(root.scrimColor, root.lightText ? 0.52 : 0.46) }
      }
      Accessible.ignored: true
    }
    Rectangle {
      anchors.fill: parent
      radius: surface.radius
      gradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: Qt.alpha(root.scrimColor, 0.0) }
        GradientStop { position: 0.68; color: Qt.alpha(root.scrimColor, 0.04) }
        GradientStop { position: 1.0; color: Qt.alpha(root.scrimColor, root.lightText ? 0.36 : 0.28) }
      }
      Accessible.ignored: true
    }

    SwipeView {
      id: pages
      anchors.fill: parent
      clip: true
      interactive: !Settings.data.appLauncher.ignoreMouseInput
      onCurrentIndexChanged: if (!root.automaticChange && root.presented) cooldown.restart()
      contentItem: ListView {
        model: pages.contentModel
        currentIndex: pages.currentIndex
        orientation: ListView.Horizontal
        interactive: pages.interactive
        snapMode: ListView.SnapOneItem
        boundsBehavior: Flickable.StopAtBounds
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: 0
        highlightMoveDuration: Luminous.motion ? Style.animationNormal : 0
      }
      Item {
        RowLayout {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Math.min(Style.margin2XL, root.width * 0.06)
          anchors.rightMargin: Math.min(Style.margin2XL, root.width * 0.06)
          spacing: root.compact ? Style.marginM : Style.marginXL
          NIcon {
            icon: Time.now.getHours() < 18 ? "sun" : "moon"
            pointSize: root.compact ? Style.fontSizeXL : Style.fontSizeXXL * 1.15
            color: root.foreground
            Accessible.ignored: true
          }
          ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Style.marginXXS
            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              text: I18n.tr(Time.now.getHours() < 12 ? "launcher-home.morning" : (Time.now.getHours() < 18 ? "launcher-home.afternoon" : "launcher-home.evening"))
              pointSize: root.compact ? Style.fontSizeL : Style.fontSizeXXL
              font.weight: Style.fontWeightBold
              color: root.foreground
              elide: Text.ElideRight
              maximumLineCount: 1
            }
            NText {
              Layout.fillWidth: true
              Layout.minimumWidth: 0
              visible: !root.compact
              text: I18n.tr("launcher-home.hero-subtitle")
              pointSize: Style.fontSizeM
              color: root.foreground
              elide: Text.ElideRight
              maximumLineCount: 1
            }
          }
          RowLayout {
            visible: !root.compact && root.width >= Math.round(720 * Style.uiScaleRatio)
            Layout.alignment: Qt.AlignBottom
            spacing: Style.marginS
            NIcon {
              icon: "hydra"
              pointSize: Style.fontSizeXXL
              color: root.foreground
              Accessible.ignored: true
            }
            NText {
              text: "Hydra Shell"
              pointSize: Style.fontSizeM
              font.weight: Style.fontWeightBold
              color: root.foreground
            }
          }
        }
      }
    }
    Loader {
      active: root.contextEnabled
      sourceComponent: contextPage
      onLoaded: pages.addItem(item)
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.marginS
      spacing: Style.marginXS
      visible: pages.count > 1
      Repeater {
        model: pages.count
        LauncherHomeButton {
          required property int index
          launcher: root.launcher
          text: I18n.tr("launcher-home.hero-page", { count: index + 1 })
          Accessible.selected: pages.currentIndex === index
          width: Math.round((pages.currentIndex === index ? 18 : 9) * Style.uiScaleRatio)
          height: Math.round(9 * Style.uiScaleRatio)
          padding: 0
          cornerRadius: height / 2
          surface: pages.currentIndex === index ? Luminous.accent : Qt.alpha(root.foreground, 0.55)
          contentItem: Item {}
          onClicked: pages.setCurrentIndex(index)
        }
      }
    }
    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      enabled: root.presented && pages.count > 1 && !Settings.data.appLauncher.ignoreMouseInput
      blocking: false
      onWheel: event => {
        blocking = root.handleWheel(event);
        event.accepted = blocking;
      }
    }
  }
  Component {
    id: contextPage
    Item {
      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.compact ? Style.marginL : Style.margin2XL
        spacing: Style.marginS
        NText { text: Time.now.toLocaleDateString(I18n.locale, Locale.LongFormat); pointSize: Style.fontSizeM; color: root.foreground; opacity: 0.86 }
        NText { text: Time.now.toLocaleTimeString(I18n.locale, Locale.ShortFormat); pointSize: root.compact ? Style.fontSizeXXL : Style.fontSizeXXXL; font.weight: Style.fontWeightBold; color: root.foreground }
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.marginL
          NIcon { icon: "cpu"; color: root.foreground; pointSize: Style.fontSizeL }
          NText { text: I18n.tr("launcher-home.cpu", { value: Math.round(SystemStatService.cpuUsage) }); pointSize: Style.fontSizeS; color: root.foreground }
          NIcon { icon: "server"; color: root.foreground; pointSize: Style.fontSizeL }
          NText { text: I18n.tr("launcher-home.memory", { value: Math.round(SystemStatService.memPercent) }); pointSize: Style.fontSizeS; color: root.foreground }
          Item { Layout.fillWidth: true }
        }
      }
    }
  }
}
