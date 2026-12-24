import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets
import qs.Services.Media

// Shared playback progress with smooth animated settling, precise seeking
// (drag, click and keyboard), and graceful disabled states.
ColumnLayout {
  id: root

  required property var panelRoot

  property bool compact: false
  property bool showTimes: true
  property color fillColor: HydraColor.mPrimary
  property color cutoutColor: HydraColor.mSurfaceContainerHigh
  property color timeColor: HydraColor.mOnSurfaceVariant
  property real timePointSize: Style.fontSizeXS

  readonly property bool hasPlayer: MediaService.currentPlayer !== null
  readonly property real trackLength: MediaService.trackLength > 0 ? MediaService.trackLength : 0
  readonly property bool canSeek: hasPlayer && trackLength > 0 && MediaService.canSeek
  readonly property bool motionActive: panelRoot && panelRoot.motionAllowed === true && panelRoot.dashboardPerformanceMode !== true
  readonly property int sliderHeight: Math.round((compact ? 16 : 20) * panelRoot.panelUnit)
  readonly property int settleDuration: motionActive ? Math.max(1, Math.round((compact ? 140 : 200) * Style.motionTimeScale)) : 0

  readonly property real serviceRatio: {
    if (!hasPlayer || trackLength <= 0)
      return 0;
    const ratio = MediaService.currentPosition / trackLength;
    if (isNaN(ratio) || !isFinite(ratio))
      return 0;
    return Math.max(0, Math.min(1, ratio));
  }

  property bool _pressed: false
  property bool _ownsSeeking: false
  property bool _ready: false
  property real _localRatio: -1
  property real _lastSentRatio: -1

  property real displayRatio: (_pressed && _localRatio >= 0) ? _localRatio : serviceRatio
  readonly property string positionText: {
    if (trackLength <= 0)
      return "0:00";
    const ratio = (_pressed && _localRatio >= 0) ? _localRatio : serviceRatio;
    return MediaService.formatTime(Math.max(0, Math.min(trackLength, ratio * trackLength)));
  }
  readonly property string lengthText: trackLength > 0 ? MediaService.formatTime(trackLength) : "0:00"

  spacing: 0

  Component.onCompleted: _ready = true
  Component.onDestruction: _cancelSeek()
  onVisibleChanged: if (!visible) _cancelSeek()

  function _clamp(value) {
    const number = Number(value);
    if (isNaN(number) || !isFinite(number))
      return 0;
    return Math.max(0, Math.min(1, number));
  }

  function _cancelSeek() {
    if (!_pressed && !_ownsSeeking)
      return;
    _pressed = false;
    _localRatio = -1;
    _lastSentRatio = -1;
    if (_ownsSeeking) {
      MediaService.isSeeking = false;
      _ownsSeeking = false;
    }
  }

  function _flushSeek() {
    if (!_pressed || _localRatio < 0 || !canSeek)
      return;
    const next = _clamp(_localRatio);
    if (_lastSentRatio < 0 || Math.abs(next - _lastSentRatio) >= 0.002) {
      MediaService.seekByRatio(next);
      _lastSentRatio = next;
    }
  }

  function _finishSeek() {
    const finalRatio = _localRatio >= 0 ? _clamp(_localRatio) : serviceRatio;
    if (canSeek) {
      MediaService.isSeeking = true;
      _ownsSeeking = true;
      MediaService.seekByRatio(finalRatio);
    }
    _pressed = false;
    _localRatio = -1;
    _lastSentRatio = -1;
    if (_ownsSeeking) {
      MediaService.isSeeking = false;
      _ownsSeeking = false;
    }
  }

  function _handleMoved(value) {
    const ratio = _clamp(value);
    if (_pressed) {
      _localRatio = ratio;
      return;
    }
    if (!canSeek)
      return;
    _localRatio = ratio;
    _ownsSeeking = true;
    MediaService.isSeeking = true;
    MediaService.seekByRatio(ratio);
    _ownsSeeking = false;
    MediaService.isSeeking = false;
    _localRatio = -1;
  }

  function _handlePressed(pressed) {
    if (pressed) {
      if (!canSeek) {
        _pressed = false;
        return;
      }
      _pressed = true;
      _ownsSeeking = true;
      _localRatio = _clamp(progressSlider.value);
      _lastSentRatio = -1;
      MediaService.isSeeking = true;
      return;
    }
    if (_pressed)
      _finishSeek();
  }

  Timer {
    id: seekThrottle
    interval: 64
    repeat: true
    running: root._pressed && root._ownsSeeking && root.canSeek
    onTriggered: root._flushSeek()
  }

  Connections {
    target: MediaService
    function onCurrentPlayerChanged() {
      root._cancelSeek();
    }
    function onTrackLengthChanged() {
      root._cancelSeek();
    }
    function onCanSeekChanged() {
      if (!MediaService.canSeek)
        root._cancelSeek();
    }
  }

  Behavior on displayRatio {
    enabled: root._ready && root.motionActive && !root._pressed && !MediaService.isSeeking && root.settleDuration > 0
    NumberAnimation {
      duration: root.settleDuration
      easing.type: Easing.OutCubic
    }
  }

  NSlider {
    id: progressSlider
    Layout.fillWidth: true
    Layout.preferredHeight: root.sliderHeight
    from: 0
    to: 1
    stepSize: 0
    snapAlways: false
    enabled: root.canSeek
    heightRatio: root.compact ? 0.36 : 0.5
    value: root.displayRatio
    fillColor: root.fillColor
    cutoutColor: root.cutoutColor
    tooltipText: root.trackLength > 0 && root.canSeek ? root.positionText + " / " + root.lengthText : ""
    Accessible.name: I18n.tr("panels.dashboard.mediaSeek")
    Accessible.description: root.canSeek ? root.positionText + " / " + root.lengthText : I18n.tr("panels.dashboard.mediaSeekUnavailable")

    onMoved: root._handleMoved(progressSlider.value)
    onPressedChanged: root._handlePressed(pressed)
  }

  RowLayout {
    Layout.fillWidth: true
    visible: root.showTimes
    spacing: 0

    NText {
      text: root.positionText
      pointSize: root.timePointSize
      color: root.timeColor
      font.family: Settings.data.ui.fontFixed
    }

    Item {
      Layout.fillWidth: true
    }

    NText {
      text: root.lengthText
      pointSize: root.timePointSize
      color: root.timeColor
      font.family: Settings.data.ui.fontFixed
      horizontalAlignment: Text.AlignRight
    }
  }
}
