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
  // One of the springs of Pace.
  property var kind: Pace.move
  property real frequency: kind[0]
  property real damping: kind[1]
  property real rest: 0.001
  // Where it starts when what it moves has just been built: without it, a thing made already open would be there with no way in.
  property var from: undefined
  // Only light goes by it, so it stays when less motion is asked for.
  property bool fades: false
  property bool ready: false

  running: false

  function jump(to) {
    velocity = 0
    value = to
    running = false
  }

  // Started by hand: with less motion it is simply there.
  onRunningChanged: if (running && !fades && Style.reduceMotion) jump(target)
  onTargetChanged: {
    if (!ready || Style.reduceMotion && !fades) jump(target)
    else running = true
  }
  Component.onCompleted: {
    value = from === undefined || Style.reduceMotion ? target : from
    ready = true
    if (value !== target) running = true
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
