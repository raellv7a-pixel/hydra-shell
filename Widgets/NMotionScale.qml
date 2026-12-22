import QtQuick
import qs.Commons

// A visual transform only: the control still owns its layout, input and focus.
Scale {
  id: root

  required property Item surface
  required property real targetScale
  property bool pressed: false
  property bool instant: false
  property int duration: Style.feedbackDuration
  property real classicOvershoot: 1.70158
  readonly property real goal: Style.minimalMotion ? 1 : targetScale
  readonly property bool animate: Style.motionEnabled && !instant && surface.visible
  readonly property NMotionSpring spring: NMotionSpring {
    parent: root.surface
    active: root.animate && Style.springMotion
    goal: root.goal
  }
  property real timed: goal
  Behavior on timed {
    enabled: root.animate && !Style.springMotion && root.duration > 0
    NumberAnimation {
      duration: root.duration
      easing.type: root.pressed ? Easing.OutCubic : Style.feedbackCurve
      easing.overshoot: Style.feedbackOvershoot(root.classicOvershoot)
    }
  }

  readonly property real factor: !animate || Style.minimalMotion ? goal : Style.springMotion ? spring.value : timed
  // Stretch only while travelling. Reciprocal scaling keeps the area stable.
  readonly property real stretch: {
    if (Style.motionProfile !== "liquid" || !animate)
      return 1;
    // Velocity is continuous even when a second gesture reverses the target.
    const travel = spring.velocity * Style.animationNormal / 5000;
    return 1 + Style.motionAmount * Math.max(-0.08, Math.min(0.08, travel));
  }
  origin.x: surface.width / 2
  origin.y: surface.height / 2
  xScale: factor * stretch
  yScale: factor / stretch
}
