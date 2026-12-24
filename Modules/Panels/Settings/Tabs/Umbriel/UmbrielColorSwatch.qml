import QtQuick
import qs.Commons

// Rounded color preview with a subtle checkerboard behind translucent colors.
Rectangle {
  id: root

  property color swatchColor: "transparent"
  property real swatchRadius: Style.iRadiusM
  property color borderColor: HydraColor.mOutline
  property real borderWidth: Style.borderS

  implicitWidth: Math.round(38 * Style.uiScaleRatio)
  implicitHeight: implicitWidth
  color: "transparent"
  antialiasing: true
  Accessible.ignored: true

  Rectangle {
    anchors.fill: parent
    anchors.margins: Math.max(0, root.borderWidth)
    radius: Math.max(0, root.swatchRadius - root.borderWidth)
    color: HydraColor.mSurfaceContainerHighest

    Canvas {
      id: checker
      anchors.fill: parent
      visible: root.swatchColor.a < 1
      readonly property color ink: HydraColor.mSurfaceContainerLowest
      readonly property real corner: Math.max(0, root.swatchRadius - root.borderWidth)
      onInkChanged: requestPaint()
      onCornerChanged: requestPaint()
      onVisibleChanged: if (visible) requestPaint()
      onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.beginPath();
        ctx.roundedRect(0, 0, width, height, corner, corner);
        ctx.clip();
        ctx.fillStyle = ink;
        for (let row = 0; row < 4; ++row)
          for (let column = row % 2; column < 4; column += 2)
            ctx.fillRect(column * width / 4, row * height / 4, width / 4, height / 4);
      }
    }

    Rectangle {
      anchors.fill: parent
      radius: Math.max(0, root.swatchRadius - root.borderWidth)
      color: root.swatchColor
    }
  }

  Rectangle {
    anchors.fill: parent
    radius: root.swatchRadius
    color: "transparent"
    border.color: root.borderColor
    border.width: root.borderWidth
  }
}
