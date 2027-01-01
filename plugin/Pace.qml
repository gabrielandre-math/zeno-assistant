pragma Singleton
import QtQuick
import qs.Commons
import "."

// The rhythm of everything that moves: one table of springs and times, and one slow clock for what glows.
QtObject {
  id: pace

  // ---- springs, as [frequency, damping]. Under 0.9 it passes its place a little before it rests.
  // Follows the hand, or a caret.
  readonly property var track: [60, 0.96]
  // Gives under the finger and comes back.
  readonly property var press: [38, 0.62]
  // A highlight, a knob, a handle: small and near.
  readonly property var quick: [34, 0.8]
  // One thing takes the place of another where it stands.
  readonly property var swap: [34, 0.96]
  // A symbol that jumps when it changes.
  readonly property var pop: [24, 0.52]
  // What is thrown up and falls back: an icon that hops.
  readonly property var hop: [26, 0.4]
  // The same, kept low: an icon that says it heard.
  readonly property var skip: [22, 0.56]
  // Changes place or size.
  readonly property var move: [24, 0.84]
  // Comes out of what called it, and goes back into it. Leaving is always the shorter of the two.
  readonly property var open: [19, 0.79]
  readonly property var close: [26, 0.96]
  // Opens a part of a page, which pushes what is under it.
  readonly property var unfold: [23, 0.92]
  // Large, or slow by nature: a card of the desktop, a bar that fills, a hand of a clock.
  readonly property var arrive: [13, 0.72]
  readonly property var fill: [13, 0.92]
  readonly property var drift: [8, 0.96]
  // A page under the wheel.
  readonly property var scroll: [25, 0.98]
  // No: a button or a field that shakes its head.
  readonly property var shake: [46, 0.22]

  // ---- times in milliseconds. Colour and light stay with less motion asked for; what changes place does not.
  function ms(n) { return n / Math.max(0.1, Look.prefs.speed) }
  function still(n) { return Style.reduceMotion ? 0 : ms(n) }
  // Light that answers to the pointer: at once when it comes, softly when it goes.
  readonly property real lit: 40
  readonly property real unlit: ms(170)
  readonly property real tint: ms(120)
  readonly property real fade: ms(160)
  readonly property real turn: still(220)
  readonly property real slow: still(400)
  // How long the chosen line of a menu blinks, and how long a button says that it is done.
  readonly property int blink: Style.reduceMotion ? 0 : 90
  readonly property int done: 1400

  // ---- the clock. Soft light does not need every frame of the monitor: thirty steps a second look the same, and nothing
  // is drawn in between. It stops when nobody needs it.
  property int users: 0
  // Seconds.
  property real now: 0
  property real last: 0
  readonly property Timer clock: Timer {
    interval: 33; repeat: true; running: pace.users > 0
    onRunningChanged: pace.last = Date.now()
    onTriggered: { var t = Date.now(); pace.now = (pace.now + Math.min(0.2, (t - pace.last) / 1000)) % 3600; pace.last = t }
  }
}
