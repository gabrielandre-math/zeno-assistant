import QtQuick
import qs.Commons
import "."

// How a page scrolls under the wheel: it runs to where it was sent, each notch adds to the last, and at its end it gives a
// little and comes back. Put inside a Flickable or a list. Pulling a page with the mouse is for a finger, not for a mouse.
WheelHandler {
  id: reel
  property Flickable flick: null
  // A list inside a page: the wheel that is moving the page goes on moving it over the list, and at an end of the list it is the page that moves.
  property Reel outer: null
  // Pixels for one notch.
  property real step: 100
  parent: flick
  acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
  readonly property real top: flick ? flick.originY - flick.topMargin : 0
  readonly property real bottom: flick ? Math.max(top, flick.originY + flick.contentHeight + flick.bottomMargin - flick.height) : 0
  property bool writing: false
  property bool ended: false
  // Where it is going, or where it is.
  readonly property real aim: roll.running ? roll.target : flick ? flick.contentY : 0
  readonly property bool going: roll.running
  function stop() { roll.running = false }
  signal turned()
  Component.onCompleted: {
    if (!flick) return
    if ("acceptedButtons" in flick) flick.acceptedButtons = Qt.NoButton
    flick.Keys.pressed.connect(key)
  }
  // The keys of any page: arrows, Page Up and Down, the space bar, Home and End. True when it was for the page.
  function key(e) {
    if (e.accepted || bottom - top < 1 || e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return false
    var page = Math.max(60, flick.height - 60), k = e.key, at = aim
    // On a control the space bar is for the control.
    if (k === Qt.Key_Space && holds(keen)) return false
    if (k === Qt.Key_Down) at += 60; else if (k === Qt.Key_Up) at -= 60
    else if (k === Qt.Key_PageDown || k === Qt.Key_Space && !(e.modifiers & Qt.ShiftModifier)) at += page
    else if (k === Qt.Key_PageUp || k === Qt.Key_Space) at -= page
    else if (k === Qt.Key_Home) at = top; else if (k === Qt.Key_End) at = bottom; else return false
    to(Math.max(top, Math.min(bottom, at))); turned(); e.accepted = true
    return true
  }
  function holds(item) { for (var p = item; p; p = p.parent) if (p === flick.contentItem) return true; return false }
  // Whoever the Tab key lands on is brought into sight, and no more than that.
  readonly property Item keen: flick && flick.Window.window ? flick.Window.activeFocusItem : null
  onKeenChanged: {
    if (!keen || keen === flick || !flick.visible) return
    if (!holds(keen)) return
    var y = keen.mapToItem(flick.contentItem, 0, 0).y, mid = y + keen.height / 2
    if (mid < flick.contentY + 14 || mid > flick.contentY + flick.height - 14) see(y - 18, Math.min(keen.height + 36, flick.height))
  }

  function put(y) { writing = true; flick.contentY = y; writing = false }
  function to(y) {
    var from = roll.running ? 0 : flick.contentY, goal = Math.max(top, Math.min(bottom, y)), fresh = !roll.running
    ended = y < top || y > bottom
    if (fresh) roll.jump(from)
    roll.target = goal
    if (Style.reduceMotion) { put(goal); return }
    // The page is already moving in the frame of the wheel itself, not in the one after.
    if (fresh) { roll.value = from + (goal - from) * 0.09; roll.velocity = (goal - from) * 9 }
    roll.running = true
  }
  // Runs until that stretch of the page is in sight.
  function see(y, tall) { var at = roll.running ? roll.target : flick.contentY, goal = y < at ? y : y + tall > at + flick.height ? y + tall - flick.height : at; if (Math.abs(goal - at) > 0.5) to(goal) }
  // A list keeps for itself a wheel it has no use for, unless it is told to stand still.
  function pass(w) { w.accepted = false; if (outer && flick.interactive) { flick.interactive = false; Qt.callLater(function() { flick.interactive = true }) } }
  onWheel: function(w) {
    if (bottom - top < 1 || outer && outer.going) { pass(w); return }
    var d = w.angleDelta.y, fine = w.pixelDelta.y && Math.abs(d) % 120 !== 0
    if (!d && !fine) { w.accepted = false; return }
    if (fine) { roll.running = false; put(Math.max(top, Math.min(bottom, flick.contentY - w.pixelDelta.y))); return }
    var base = roll.running ? roll.target : flick.contentY, goal = base - d / 120 * step
    if (outer && !roll.running && (base <= top + 0.5 && d > 0 || base >= bottom - 0.5 && d < 0)) { pass(w); return }
    // Already at the end: only a hint that there is no more.
    if (!roll.running && (base <= top + 0.5 && d > 0 || base >= bottom - 0.5 && d < 0)) { if (Style.reduceMotion) return; ended = true; roll.jump(flick.contentY); roll.target = base; roll.velocity = d > 0 ? -460 : 460; roll.running = true; return }
    to(goal); turned()
  }
  property Connections watch: Connections {
    target: reel.flick
    function onContentYChanged() { if (!reel.writing && roll.running) roll.running = false }
    function onMovementStarted() { roll.running = false }
  }
  property Spring spring: Spring { id: roll; kind: Pace.scroll; damping: reel.ended ? 0.8 : kind[1]; rest: 0.1; onValueChanged: if (running) reel.put(value); onRunningChanged: if (!running && reel.flick) { var y = Math.max(reel.top, Math.min(reel.bottom, reel.flick.contentY)); if (Math.abs(y - reel.flick.contentY) > 0.01) reel.put(y) } }
}
