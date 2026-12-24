import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Services.UI
import qs.Widgets

// Playback/transition controls shared by the inspector and the Themes page.
// With the X-Wallpaper engine connected it drives the Deck session through
// XWallpaperService; otherwise it edits Hydra's native transition settings so
// the selector keeps working without a Deck.
ColumnLayout {
  id: root

  property bool showPause: true
  property string nativeTransition: (Settings.data.wallpaper.transitionType || [])[0] || "fade"
  property int draftDuration: -1
  // Target screen for the connected engine; empty means every output.
  property string screenName: ""
  property int draftVolume: -1

  readonly property bool engineAvailable: XWallpaperService.available
  readonly property bool reducedMotion: !Style.motionEnabled
  readonly property var engineTransitions: {
    const normalized = normalizeTransitions(XWallpaperService.transitions);
    if (normalized.length === 0) {
      return [];
    }
    if (normalized.indexOf("random") === -1) {
      return ["random"].concat(normalized);
    }
    return normalized;
  }
  readonly property var availableTransitions: engineAvailable ? (engineTransitions.length > 0 ? engineTransitions : WallpaperService.allTransitions) : WallpaperService.allTransitions
  readonly property int serviceDuration: engineAvailable ? Math.max(0, XWallpaperService.durationMs) : Settings.data.wallpaper.transitionDuration
  readonly property int durationValue: draftDuration >= 0 ? draftDuration : serviceDuration
  readonly property string activeTransition: engineAvailable ? String(XWallpaperService.transition || "") : nativeTransition
  readonly property bool audioMuted: XWallpaperService.audioMute
  readonly property int audioVolumeValue: draftVolume >= 0 ? draftVolume : XWallpaperService.audioVolume


  spacing: Style.marginM

  function normalizeTransitions(list) {
    if (!list || !list.length) {
      return [];
    }
    var out = [];
    for (var i = 0; i < list.length; i++) {
      var entry = list[i];
      var id = "";
      if (typeof entry === "string") {
        id = entry;
      } else if (entry && typeof entry === "object") {
        id = String(entry.id !== undefined ? entry.id : (entry.key !== undefined ? entry.key : (entry.name !== undefined ? entry.name : "")));
      }
      if (id !== "" && out.indexOf(id) === -1) {
        out.push(id);
      }
    }
    return out;
  }

  function audioOutputs() {
    if (root.screenName === "" || Settings.data.wallpaper.setWallpaperOnAllMonitors) {
      return undefined;
    }
    const output = XWallpaperService.outputForScreen(root.screenName);
    const name = output && output.name ? String(output.name) : root.screenName;
    return name !== "" ? [name] : undefined;
  }

  function toggleMute(mute) {
    XWallpaperService.setAudio(!!mute, root.audioVolumeValue, root.audioOutputs());
  }

  function commitVolume(value) {
    const clamped = Math.max(0, Math.min(100, Math.round(value)));
    root.draftVolume = clamped;
    volumeApplyTimer.restart();
  }

  function transitionLabel(id) {
    var key = "wallpaper.transitions." + id;
    var translated = I18n.tr(key);
    if (translated.indexOf("!!") === 0) {
      if (id === "none")
        return I18n.tr("common.none");
      if (id === "random")
        return I18n.tr("common.random");
      return id.charAt(0).toUpperCase() + id.slice(1);
    }
    return translated;
  }

  function selectTransition(id) {
    if (!engineAvailable) {
      var list = Array.from(Settings.data.wallpaper.transitionType || []);
      if (list.indexOf(id) === -1)
        list.push(id);
      else
        list = list.filter(function (item) {
          return item !== id;
        });
      Settings.data.wallpaper.transitionType = list;
      return;
    }
    XWallpaperService.setTransition(id, durationValue);
  }

  function commitDuration(value) {
    var clamped = Math.max(50, Math.round(value));
    draftDuration = clamped;
    if (!engineAvailable) {
      Settings.data.wallpaper.transitionDuration = clamped;
      return;
    }
    durationApplyTimer.restart();
  }

  Connections {
    target: XWallpaperService

    function onDurationMsChanged() {
      if (!root.engineAvailable) {
        return;
      }
      if (!durationApplyTimer.running && root.draftDuration >= 0 && Math.abs(XWallpaperService.durationMs - root.draftDuration) > 1) {
        root.draftDuration = -1;
      }
    }
  }

  Timer {
    id: durationApplyTimer
    interval: 140
    repeat: false
    onTriggered: {
      if (!root.engineAvailable) {
        return;
      }
      XWallpaperService.setTransition(XWallpaperService.transition, root.durationValue);
    }
  }

  Timer {
    id: volumeApplyTimer
    interval: 140
    repeat: false
    onTriggered: {
      if (root.draftVolume < 0) {
        return;
      }
      const target = root.draftVolume;
      root.draftVolume = -1;
      XWallpaperService.setAudio(XWallpaperService.audioMute, target, root.audioOutputs());
    }
  }

  NText {
    visible: root.reducedMotion
    text: I18n.tr("wallpaper.selector.reduced-motion-note")
    pointSize: Style.fontSizeXS
    color: HydraColor.mOnSurfaceVariant
    wrapMode: Text.WordWrap
    Layout.fillWidth: true
  }

  NText {
    text: I18n.tr("wallpaper.selector.transition")
    pointSize: Style.fontSizeS
    font.weight: Style.fontWeightSemiBold
    color: HydraColor.mOnSurfaceVariant
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.marginXS

    Repeater {
      model: root.availableTransitions

      NButton {
        required property string modelData

        readonly property bool selected: {
          if (root.engineAvailable) {
            return root.activeTransition === modelData;
          }
          return Array.from(Settings.data.wallpaper.transitionType || []).includes(modelData);
        }

        text: root.transitionLabel(modelData)
        fontSize: Style.fontSizeXS
        fontWeight: Style.fontWeightMedium
        buttonRadius: Style.iRadiusM
        enabled: root.engineAvailable || Settings.data.wallpaper.enabled
        backgroundColor: selected ? HydraColor.mPrimary : HydraColor.mSurfaceContainerHighest
        textColor: selected ? HydraColor.mOnPrimary : HydraColor.mOnSurfaceVariant
        onClicked: root.selectTransition(modelData)
      }
    }
  }

  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("wallpaper.selector.transition-duration")
    from: root.engineAvailable ? 50 : 500
    to: 10000
    stepSize: root.engineAvailable ? 50 : 100
    value: root.durationValue
    enabled: root.engineAvailable || Settings.data.wallpaper.enabled
    text: (root.durationValue / 1000).toFixed(1) + "s"
    onMoved: value => root.commitDuration(value)
  }

  NToggle {
    visible: root.showPause
    Layout.fillWidth: true
    label: I18n.tr("wallpaper.selector.pause-playback")
    description: root.engineAvailable ? I18n.tr("wallpaper.selector.pause-playback-description") : I18n.tr("wallpaper.selector.engine-unavailable")
    checked: root.engineAvailable ? XWallpaperService.paused : false
    enabled: root.engineAvailable
    onToggled: checked => {
                 if (root.engineAvailable) {
                   XWallpaperService.setPaused(checked);
                 }
               }
  }

  NToggle {
    Layout.fillWidth: true
    label: I18n.tr("actions.toggle-mute")
    checked: root.audioMuted
    onToggled: checked => root.toggleMute(checked)
  }

  NValueSlider {
    Layout.fillWidth: true
    label: I18n.tr("common.volume")
    from: 0
    to: 100
    stepSize: 1
    value: root.audioVolumeValue
    text: Math.round(root.audioVolumeValue) + "%"
    onMoved: value => root.commitVolume(value)
  }
}
