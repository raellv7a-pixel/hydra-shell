import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Widgets
import "MediaSupport.js" as MediaSupport

// Album artwork with a crossfade between tracks, a theme-tuned ambient colour
// derived from the cover, an optional motion-gated halo, and a fallback icon.
Item {
  id: root

  required property var panelRoot

  property string source: ""
  property real radius: Style.radiusS
  property string fallbackIcon: "music"
  property real fallbackIconSize: Style.fontSizeXXL
  property bool halo: false
  property real haloPadding: 0
  property bool showBorder: true
  property bool samplingEnabled: true
  property bool blurred: false
  property color borderColor: Qt.alpha(HydraColor.mOutline, 0.2)
  property color fallbackColor: HydraColor.mPrimary
  property size imageDecodeSize: Qt.size(320, 320)
  property color sampledColor: "transparent"

  readonly property color ambientColor: sampledColor.a > 0.01 ? sampledColor : fallbackColor
  readonly property color haloSecondary: HydraColor.blend(ambientColor, HydraColor.mPrimary, 0.45)
  readonly property bool motionActive: panelRoot && panelRoot.motionAllowed === true && panelRoot.dashboardPerformanceMode !== true
  readonly property var motionState: panelRoot ? panelRoot.motion : null
  readonly property bool motionRunning: motionActive && motionState !== null && motionState.running === true
  readonly property real motionEnergy: {
    if (!motionRunning)
      return 0;
    const energy = Number(motionState.energy || 0);
    const onset = Number(motionState.onset || 0);
    const pulse = Number(motionState.pulse || 0);
    return Math.max(0, Math.min(1.5, energy + onset * 0.35 + pulse * 0.15));
  }
  readonly property real motionIntensity: {
    const options = panelRoot ? panelRoot.motionOptions : null;
    if (!options)
      return 1;
    const value = Number(options.intensity);
    return isFinite(value) && value >= 0 ? Math.min(2.5, value) : 1;
  }

  property string _frontSource: ""
  property string _backSource: ""
  property real _frontOpacity: 1
  property bool _ready: false
  property bool _fading: false
  property string _sampleUrl: ""
  property string _loadedUrl: ""

  function _rgba(c, alpha) {
    const color = typeof c === "string" ? Qt.color(c) : c;
    return "rgba(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + "," + alpha + ")";
  }

  function _tuneColor(raw) {
    if (!raw)
      return "transparent";
    let color = Qt.rgba(raw.r, raw.g, raw.b, 1);
    if (color.hslSaturation < 0.24)
      color = HydraColor.blend(color, HydraColor.mPrimary, 0.55);
    const lightness = color.hslLightness;
    if (lightness < 0.36 || lightness > 0.76) {
      color = Qt.hsla(color.hslHue, Math.max(0.18, Math.min(0.86, color.hslSaturation)), Math.max(0.36, Math.min(0.72, lightness)), 1);
    }
    return color;
  }

  function _releaseSampleImage() {
    if (_loadedUrl !== "") {
      try {
        sampler.unloadImage(_loadedUrl);
      } catch (error) {}
    }
    _loadedUrl = "";
    _sampleUrl = "";
  }

  function _loadSample() {
    if (!samplingEnabled) {
      _releaseSampleImage();
      return;
    }
    const url = source || "";
    if (url === "") {
      _releaseSampleImage();
      sampledColor = "transparent";
      return;
    }
    const cached = MediaSupport.cached(url);
    if (cached) {
      if (_loadedUrl !== "")
        _releaseSampleImage();
      sampledColor = _tuneColor(cached);
      return;
    }
    if (_sampleUrl === url)
      return;
    _releaseSampleImage();
    _sampleUrl = url;
    _loadedUrl = url;
    if (sampler.isImageLoaded(url)) {
      sampler.requestPaint();
    } else if (!sampler.isImageLoading(url)) {
      sampler.loadImage(url);
    }
  }

  function _handleSampleLoaded() {
    if (!samplingEnabled || _sampleUrl === "")
      return;
    if (sampler.isImageLoaded(_sampleUrl))
      sampler.requestPaint();
  }

  function _swapCover() {
    const next = source || "";
    if (next === _frontSource && _backSource === "")
      return;
    if (next === "" || _frontSource === "" || !motionActive || Style.animationNormal <= 0) {
      coverFade.stop();
      _fading = false;
      _frontSource = next;
      _backSource = "";
      _frontOpacity = 1;
      return;
    }
    _backSource = _frontSource;
    _frontSource = next;
    _frontOpacity = 0;
    _fading = true;
    coverFade.from = 0;
    coverFade.to = 1;
    coverFade.duration = Math.max(1, Style.animationNormal);
    coverFade.restart();
  }

  onSourceChanged: {
    if (!_ready)
      return;
    _swapCover();
    _loadSample();
  }

  onAmbientColorChanged: haloCanvas.requestPaint()
  onHaloSecondaryChanged: haloCanvas.requestPaint()
  onHaloPaddingChanged: haloCanvas.requestPaint()

  onMotionActiveChanged: {
    if (!motionActive && _fading) {
      coverFade.stop();
      _fading = false;
      _frontOpacity = 1;
      _backSource = "";
    }
  }

  onSamplingEnabledChanged: {
    if (!_ready)
      return;
    if (samplingEnabled)
      _loadSample();
    else
      _releaseSampleImage();
  }

  Component.onCompleted: {
    _frontSource = source || "";
    _backSource = "";
    _frontOpacity = 1;
    _ready = true;
    _loadSample();
  }

  Component.onDestruction: _releaseSampleImage()

  Behavior on sampledColor {
    enabled: root.motionActive
    ColorAnimation {
      duration: Math.max(0, Style.animationSlow)
      easing.type: Easing.OutCubic
    }
  }

  layer.enabled: root.blurred && root.panelRoot && root.panelRoot.dashboardPerformanceMode !== true
  layer.smooth: true
  layer.effect: MultiEffect {
    blurEnabled: true
    blurMax: 24
    blur: 1.0
  }

  NumberAnimation {
    id: coverFade
    target: root
    property: "_frontOpacity"
    from: 0
    to: 1
    duration: 1
    easing.type: Easing.OutCubic
    onFinished: {
      root._fading = false;
      root._frontOpacity = 1;
      root._backSource = "";
    }
  }

  // Halo: the same Canvas radial-gradient pattern used by ProfileCard's halo
  // border, drawn behind the cover and pulsing only while motion is allowed.
  Canvas {
    id: haloCanvas
    anchors.fill: parent
    visible: root.halo && root.panelRoot && root.panelRoot.dashboardPerformanceMode !== true && root.width > 0 && root.height > 0
    antialiasing: true
    opacity: Math.min(1, (0.74 + root.motionEnergy * 0.26) * Math.min(1.4, root.motionIntensity))
    scale: 1 + root.motionEnergy * 0.04 * Math.min(1.5, root.motionIntensity)
    transformOrigin: Item.Center
    Accessible.ignored: true

    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
      const ctx = getContext("2d");
      ctx.clearRect(0, 0, width, height);
      if (width <= 0 || height <= 0)
        return;
      const cx = width / 2;
      const cy = height / 2;
      const outer = Math.min(width, height) / 2;
      const pad = Math.max(0, Math.min(root.haloPadding, outer - 1));
      const inner = Math.max(1, outer - pad);
      const gradient = ctx.createRadialGradient(cx, cy, inner * 0.8, cx, cy, outer);
      gradient.addColorStop(0, root._rgba(root.ambientColor, 0));
      gradient.addColorStop(0.55, root._rgba(root.ambientColor, 0.2));
      gradient.addColorStop(0.82, root._rgba(root.haloSecondary, 0.14));
      gradient.addColorStop(1, root._rgba(root.haloSecondary, 0));
      ctx.fillStyle = gradient;
      ctx.fillRect(0, 0, width, height);
    }
  }

  Item {
    id: coverArea
    anchors.fill: parent
    anchors.margins: root.halo ? root.haloPadding : 0
    z: 1

    NImageRounded {
      id: backCover
      anchors.fill: parent
      visible: root._backSource !== ""
      radius: root.radius
      imagePath: root._backSource
      imageSourceSize: root.imageDecodeSize
      fallbackIcon: ""
      borderColor: root.borderColor
      borderWidth: root.showBorder ? Style.borderS : 0
    }

    NImageRounded {
      id: frontCover
      anchors.fill: parent
      radius: root.radius
      imagePath: root._frontSource
      imageSourceSize: root.imageDecodeSize
      fallbackIcon: root.fallbackIcon
      fallbackIconSize: root.fallbackIconSize
      borderColor: root.borderColor
      borderWidth: root.showBorder ? Style.borderS : 0
      opacity: root._frontOpacity
    }
  }

  // Offscreen sampler following the repository's Canvas loadImage pattern.
  Canvas {
    id: sampler
    width: 12
    height: 12
    visible: false

    onImageLoaded: root._handleSampleLoaded()

    onPaint: {
      if (!root.samplingEnabled || root._sampleUrl === "" || !sampler.isImageLoaded(root._sampleUrl))
        return;
      const ctx = sampler.getContext("2d");
      ctx.clearRect(0, 0, width, height);
      try {
        ctx.drawImage(root._sampleUrl, 0, 0, width, height);
        const pixels = ctx.getImageData(0, 0, width, height).data;
        let red = 0;
        let green = 0;
        let blue = 0;
        let total = 0;
        for (let i = 0; i < pixels.length; i += 4) {
          const alpha = pixels[i + 3] / 255;
          if (alpha < 0.12)
            continue;
          const r = pixels[i] / 255;
          const g = pixels[i + 1] / 255;
          const b = pixels[i + 2] / 255;
          const high = Math.max(r, g, b);
          const low = Math.min(r, g, b);
          const saturation = high > 0 ? (high - low) / high : 0;
          const weight = alpha * (0.35 + saturation * 0.65);
          red += r * weight;
          green += g * weight;
          blue += b * weight;
          total += weight;
        }
        if (total <= 0)
          return;
        const raw = {
          "r": red / total,
          "g": green / total,
          "b": blue / total
        };
        MediaSupport.remember(root._sampleUrl, raw);
        if (root.source === root._sampleUrl)
          root.sampledColor = root._tuneColor(raw);
      } catch (error) {
        // Pixels unavailable: keep the active theme colour as the fallback.
      }
    }
  }
}
