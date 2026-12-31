import QtQuick
import qs.Commons
import "."

// Damped spring solved exactly on every display frame. A new target keeps the
// current position and velocity, so a movement can be turned around midway.
FrameAnimation {
  id: spring

  property real target: 0
  property real value: 0
  property real velocity: 0
  property real frequency: 24
  property real damping: 0.86
  property real rest: 0.001
  property bool ready: false

  running: false

  function jump(to) {
    velocity = 0
    value = to
    running = false
  }

  onTargetChanged: {
    if (!ready || Style.reduceMotion) jump(target)
    else running = true
  }
  Component.onCompleted: {
    value = target
    ready = true
  }

  onTriggered: {
    // A late frame slows the movement for a moment rather than making it skip.
    var dt = Math.min(frameTime, 0.034)
    if (dt <= 0) return
    var x = value - target
    var pace = frequency * Look.prefs.speed
    // At 1 the solution below divides by nothing.
    var damp = Math.min(0.9999, Look.prefs.calm ? Math.max(damping, 0.985) : damping)
    var decay = damp * pace
    var wd = pace * Math.sqrt(1 - damp * damp)
    var e = Math.exp(-decay * dt)
    var c = Math.cos(wd * dt)
    var s = Math.sin(wd * dt)
    var b = (velocity + decay * x) / wd
    var next = e * (x * c + b * s)
    velocity = e * ((b * wd - decay * x) * c - (x * wd + decay * b) * s)
    if (Math.abs(next) < rest && Math.abs(velocity) < rest * 30) jump(target)
    else value = target + next
  }
}
