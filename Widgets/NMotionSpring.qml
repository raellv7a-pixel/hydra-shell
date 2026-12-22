import QtQuick
import qs.Commons

// Non-visual damped spring driver. It owns motion only; callers bind `goal`
// and read `value`, keeping their own visual and lifecycle decisions.
Item {
  id: root

  width: 0
  height: 0

  property real goal: 1
  property bool active: false
  readonly property real value: _value
  readonly property real velocity: _velocity

  property real _value: 1
  property real _velocity: 0
  property bool _ready: false
  readonly property bool _runningAllowed: _ready && active && visible && enabled && Style.animationNormal > 0
  readonly property real _omega: _runningAllowed ? 2000 * Math.PI / Style.animationNormal : 0
  readonly property real _damping: 1 - 0.5 * Style.motionAmount

  readonly property real _maxStep: 0.05
  readonly property real _restPosition: 0.0005
  readonly property real _restVelocity: 0.01

  function _snap() {
    root._velocity = 0;
    if (root._value !== root.goal)
      root._value = root.goal;
    if (frameAnimation.running)
      frameAnimation.stop();
  }

  function _sync() {
    if (!_runningAllowed)
      _snap();
    else if (!frameAnimation.running && root._value !== root.goal)
      frameAnimation.start();
  }

  // Analytic damped harmonic oscillator around the current goal. Relative
  // position/velocity carry over on retarget, so a redirected goal keeps the
  // existing velocity instead of restarting from rest.
  function _step(frameDelta) {
    const dt = Math.min(Math.max(frameDelta, 0), _maxStep);
    if (dt <= 0)
      return;

    const omega = _omega;
    const damping = _damping;

    const y = root._value - root.goal;
    const v = root._velocity;

    let nextY;
    let nextV;
    if (damping >= 1 - 0.0001) {
      // Critically damped: no oscillation (motionAmount == 0).
      const b = v + omega * y;
      const decay = Math.exp(-omega * dt);
      nextY = (y + b * dt) * decay;
      nextV = (v - omega * b * dt) * decay;
    } else {
      const alpha = damping * omega;
      const wd = omega * Math.sqrt(1 - damping * damping);
      const decay = Math.exp(-alpha * dt);
      const cos = Math.cos(wd * dt);
      const sin = Math.sin(wd * dt);
      const b = (v + alpha * y) / wd;
      nextY = decay * (y * cos + b * sin);
      nextV = decay * (v * cos - (alpha * b + y * wd) * sin);
    }

    root._value = root.goal + nextY;
    root._velocity = nextV;

    if (Math.abs(nextY) <= _restPosition && Math.abs(nextV) <= _restVelocity)
      _snap();
  }

  onGoalChanged: _sync()
  on_RunningAllowedChanged: _sync()

  FrameAnimation {
    id: frameAnimation
    running: false
    onTriggered: root._step(frameTime)
  }

  Component.onCompleted: {
    root._value = root.goal;
    root._ready = true;
  }
}
