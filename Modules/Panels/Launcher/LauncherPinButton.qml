import QtQuick
import Quickshell
import qs.Commons
import qs.Widgets

// Direct pin/unpin affordance shared by hovered rows and keyboard-selected
// entries. The owning surface keeps the context menu action untouched.
NIconButton {
  id: root

  required property var launcher
  property var entry: null
  property bool pinned: launcher && entry ? launcher.isItemPinned(entry) : false
  property real compactSize: Math.round(28 * Style.uiScaleRatio)
  readonly property bool canPin: launcher && entry ? launcher.isItemPinnable(entry) : false

  visible: root.canPin && (root.visibleRequested !== undefined ? root.visibleRequested : true)
  property bool visibleRequested: true
  baseSize: root.compactSize
  icon: root.pinned ? "unpin" : "pin"
  tooltipText: I18n.tr(root.pinned ? "common.unpin" : "common.pin")
  colorBg: "transparent"
  colorBorder: "transparent"
  colorFg: HydraColor.mOnSurfaceVariant
  colorFgHover: HydraColor.mOnPrimaryContainer
  colorBgHover: HydraColor.mPrimaryContainer
  customRadius: Math.round(Style.radiusS * 0.75)
  Accessible.selected: root.pinned
  Accessible.name: root.tooltipText
  enabled: root.canPin
  onClicked: {
    if (root.launcher && root.entry)
      root.launcher.toggleItemPin(root.entry);
  }
}
