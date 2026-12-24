import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Widgets

// Icon + label + value row wrapping a ReactiveSlider. Used by AudioDetailsCard
// (volume/mic) and SystemControlsCard (brightness).
ColumnLayout {
  id: controlSlider

  required property var panelRoot

  property string iconName: ""
  property string labelText: ""
  property string valueText: ""
  property real value: 0
  property string reactiveEffect: "none"
  property bool reactiveActive: false
  property real reactiveLevel: 0
  property var reactiveValues: []
  property bool reactiveOverflow: false
  property var motion: panelRoot.motion
  property var options: panelRoot.motionOptions
  property color coverColor: "transparent"
  signal moved(real value)

  readonly property bool motionAllowed: panelRoot.motionAllowed !== undefined ? panelRoot.motionAllowed === true : Luminous.motion
  readonly property bool rowActive: sliderItem.hoveredByPointer || sliderItem.activeFocus || rowHover.hovered

  Layout.fillWidth: true
  spacing: Style.marginS
  opacity: enabled ? 1 : 0.45

  Behavior on opacity {
    NumberAnimation {
      duration: controlSlider.motionAllowed ? Style.animationFast : 0
      easing.type: Easing.OutCubic
    }
  }

  HoverHandler {
    id: rowHover
    blocking: false
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.marginM

    NIcon {
      icon: iconName
      pointSize: Style.fontSizeL
      color: controlSlider.rowActive ? HydraColor.blend(HydraColor.mPrimary, HydraColor.mTertiary, 0.32) : HydraColor.mPrimary

      Behavior on color {
        ColorAnimation {
          duration: controlSlider.motionAllowed ? Style.animationFast : 0
          easing.type: Easing.OutCubic
        }
      }
    }

    NText {
      Layout.fillWidth: true
      text: labelText
      color: HydraColor.mOnSurface
      font.weight: Style.fontWeightMedium
    }

    NText {
      text: valueText
      color: controlSlider.rowActive ? HydraColor.mOnSurface : HydraColor.mOnSurfaceVariant
      font.family: Settings.data.ui.fontFixed

      Behavior on color {
        ColorAnimation {
          duration: controlSlider.motionAllowed ? Style.animationFast : 0
          easing.type: Easing.OutCubic
        }
      }
    }
  }

  ReactiveSlider {
    id: sliderItem
    panelRoot: controlSlider.panelRoot
    Layout.fillWidth: true
    from: 0
    to: 1
    stepSize: 0.01
    value: controlSlider.value
    effect: controlSlider.reactiveEffect
    effectActive: controlSlider.reactiveActive
    effectLevel: controlSlider.reactiveLevel
    effectValues: controlSlider.reactiveValues
    overflowEffects: controlSlider.reactiveOverflow
    motion: controlSlider.motion
    options: controlSlider.options
    coverColor: controlSlider.coverColor
    Accessible.name: controlSlider.labelText
    onMoved: controlSlider.moved(value)
  }
}
