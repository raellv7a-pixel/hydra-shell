import QtQuick
import QtQuick.Effects

Item {
  id: root
  required property string path
  required property real radius
  property real blurAmount: 0

  Rectangle {
    id: mask
    anchors.fill: parent
    radius: root.radius
    visible: false
    layer.enabled: true
  }

  Item {
    anchors.fill: parent
    clip: true
    layer.enabled: visible
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: mask
      blurEnabled: root.blurAmount > 0
      blur: root.blurAmount
      blurMax: 32
      autoPaddingEnabled: false
    }
    Image {
      anchors.fill: parent
      source: root.path
      // Decode to the display width, not the transient height of a folding banner.
      sourceSize.width: Math.max(1, Math.ceil(width * Screen.devicePixelRatio))
      asynchronous: true
      fillMode: Image.PreserveAspectCrop
    }
  }
}
