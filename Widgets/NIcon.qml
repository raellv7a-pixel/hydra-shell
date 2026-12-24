import QtQuick
import QtQuick.Controls.impl as ControlsImpl
import qs.Commons

Item {
  id: root

  property string icon: Icons.defaultIcon
  property real pointSize: Style.fontSizeL
  property bool applyUiScale: true
  property color color: HydraColor.mOnSurface
  property bool mirror: false

  // Text-compatible alignment properties retained for existing callers.
  property int verticalAlignment: Text.AlignVCenter
  property int horizontalAlignment: Text.AlignHCenter

  readonly property var _resolution: Icons.resolve(icon)
  readonly property bool _hasIcon: (icon !== undefined) && (icon !== "")
  readonly property bool _missing: _hasIcon && _resolution.kind === "missing"
  readonly property var _effective: _missing ? Icons.resolve(Icons.defaultIcon) : _resolution
  readonly property bool _isHugeicon: _effective.kind === "hugeicons"
  readonly property bool _isTabler: _effective.kind === "tabler"

  readonly property real _fontPointSize: Math.max(1, applyUiScale ? pointSize * Style.uiScaleRatio : pointSize)
  readonly property real _pixelSize: Math.max(1, Math.round(_fontPointSize * Screen.logicalPixelDensity * 25.4 / 72))
  readonly property real _boxWidth: _hasIcon ? _pixelSize * 1.01 : 0
  readonly property real _boxHeight: _hasIcon ? _pixelSize : 0
  readonly property real _renderSize: Math.max(1, Math.ceil(_pixelSize))

  readonly property string _glyph: _isTabler && _effective.glyph !== undefined ? String(_effective.glyph) : ""
  readonly property string _source: _isHugeicon ? Icons.hugeiconSource(icon) : ""

  // Compatibility properties for callers that measured Tabler glyphs directly.
  readonly property string text: _glyph
  readonly property font font: Qt.font({
                                          "family": Icons.fontFamily,
                                          "pointSize": _fontPointSize
                                        })
  readonly property real contentWidth: _boxWidth
  readonly property real contentHeight: _boxHeight

  implicitWidth: _boxWidth
  implicitHeight: _boxHeight
  visible: _hasIcon

  function warnMissingIcon() {
    if (!_missing)
      return;
    Logger.w("Icon", `"${icon}"`, "doesn't exist in the icons font");
    Logger.callStack();
  }

  onIconChanged: warnMissingIcon()
  Component.onCompleted: warnMissingIcon()

  Item {
    id: glyphBox
    width: root._boxWidth
    height: root._boxHeight
    x: root.horizontalAlignment === Text.AlignLeft ? 0 : root.horizontalAlignment === Text.AlignRight ? Math.max(0, root.width - width) : (root.width - width) / 2
    y: root.verticalAlignment === Text.AlignTop ? 0 : root.verticalAlignment === Text.AlignBottom ? Math.max(0, root.height - height) : (root.height - height) / 2

    transform: Scale {
      xScale: root.mirror ? -1 : 1
      origin.x: glyphBox.width / 2
      origin.y: glyphBox.height / 2
    }

    Text {
      anchors.fill: parent
      visible: root._isTabler
      text: root._glyph
      font.family: Icons.fontFamily
      font.pointSize: root._fontPointSize
      color: root.color
      verticalAlignment: Text.AlignVCenter
      horizontalAlignment: Text.AlignHCenter
    }

    // Tint the SVG alpha mask, not its original (dark) RGB luminance.
    ControlsImpl.IconImage {
      anchors.centerIn: parent
      width: root._pixelSize
      height: root._pixelSize
      visible: root._isHugeicon
      source: root._source
      sourceSize: Qt.size(root._renderSize, root._renderSize)
      fillMode: Image.PreserveAspectFit
      smooth: true
      mipmap: false
      cache: true
      color: Qt.rgba(root.color.r, root.color.g, root.color.b, 1)
      opacity: root.color.a
    }
  }
}
