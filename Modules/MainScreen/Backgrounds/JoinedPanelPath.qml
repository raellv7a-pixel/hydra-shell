import QtQuick
import QtQuick.Shapes
import qs.Commons

ShapePath {
  id: root
  required property string outline
  required property color surface

  fillRule: ShapePath.OddEvenFill
  fillColor: outline ? Style.materialColor(surface) : "transparent"
  strokeWidth: outline && Style.customMaterial ? Style.borderS : -1
  strokeColor: Style.materialEdgeColor

  // Keep CurveRenderer away from empty or zero-area paths between slots.
  PathSvg { path: root.outline || "M-4 -4H-3V-3H-4Z" }
}
