import QtQuick
import Quickshell.Io
import "."

// Whether Caps Lock is on for the keyboard in use, while something hidden is being written. It asks when that begins, at the
// first letter and when the key itself is touched, and not at all otherwise.
Item {
  id: caps
  property bool watched: false
  property bool on: false
  property bool again: false
  function look() { if (ask.running) again = true; else ask.running = true }
  function key(e) { if (watched && e.key === Qt.Key_CapsLock && !e.isAutoRepeat) soon.restart() }
  onWatchedChanged: if (watched) look(); else on = false
  Component.onCompleted: if (watched) look()
  Timer { id: soon; interval: 30; onTriggered: caps.look() }
  Process {
    id: ask
    command: ["hyprctl", "devices", "-j"]
    stdout: StdioCollector {
      onStreamFinished: { try { var k = JSON.parse(text).keyboards.find(function(d) { return d.main }); caps.on = caps.watched && !!k && k.capsLock === true } catch (e) { caps.on = false } }
    }
    onRunningChanged: if (!running && caps.again) { caps.again = false; running = true }
  }
  // The sign itself: an arrow on its bar, as on the key.
  property int size: 16
  property color ink: Look.dim
  property string tip: "caps"
  implicitWidth: size; implicitHeight: size
  visible: come.value > 0.02; opacity: Math.max(0, Math.min(1, come.value)); scale: 0.7 + 0.3 * come.value
  Spring { id: come; target: caps.on ? 1 : 0; kind: Pace.swap }
  Symbol { anchors.centerIn: parent; name: "caps"; size: caps.size; color: caps.ink; stroke: 1.7 }
}
