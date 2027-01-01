import QtQuick
import "."

// Hover light, press squeeze and keyboard focus for anything clickable.
Item {
  id: press
  property real radius: 12
  property color base: "transparent"
  // On what has a colour of its own, the same colour with more light on it.
  property color hover: base.a > 0.01 ? Qt.tint(base, Qt.alpha(Look.text, base.a > 0.5 ? 0.1 : 0.07)) : Look.fillHover
  property bool selected: false
  // The name of a button that is only a symbol, for when the pointer rests on it: a key of i18n/tips, or a word.
  property string tip: ""
  // What it stands for is changing where it stands, as the days of a page that turns: its colour goes with it, at once.
  property bool still: false
  // Standing on the wallpaper by itself.
  property bool glassy: false
  readonly property bool hovered: area.containsMouse
  // Under the finger. Let go outside, or taken away from it, it is not a click, and it shows before the finger leaves.
  readonly property bool down: !deaf && (area.containsPress && !area.lifted || typed.running)
  property alias cursorShape: area.cursorShape
  property alias acceptedButtons: area.acceptedButtons
  // Busy with the last click: another one is not taken, and it does not give in as if it were.
  property bool deaf: false
  // For the menu it opens, which goes on with the same press. With this on the left button opens it too, going down.
  readonly property alias finger: area
  property bool opens: false
  default property alias body: holder.data
  signal clicked(var mouse)
  // With this on, moving away with the button down is a pull and no longer a click.
  property bool pulls: false
  // The button is still down, pulled or not.
  readonly property bool gripped: area.pressed
  signal pulled()
  // A step of a number: it counts going down, goes on while it is held, faster after a while, and Shift makes it a big one.
  property bool repeats: false
  Timer {
    property int n: 0
    interval: n === 0 ? 420 : n < 10 ? 100 : 50; repeat: true; running: press.repeats && press.enabled && area.containsPress && area.pressedButtons === Qt.LeftButton
    onRunningChanged: if (!running) n = 0
    onTriggered: { n++; press.clicked({ button: Qt.LeftButton, modifiers: area.mods, x: area.from.x, y: area.from.y }) }
  }
  // Every side gives the same few pixels: a word would be crushed by the share that a symbol takes, and a row by far more.
  property real give: 5
  readonly property real depth: Math.min(0.09, give / Math.max(1, width, height))
  readonly property alias squeezed: squeeze.value

  activeFocusOnTab: true
  // What the keyboard does, when it is more than a click.
  property var act: null
  // A key held down is one click, not thirty a second.
  function type(e) { if (deaf || e.isAutoRepeat && !repeats) return; typed.restart(); var m = { button: Qt.LeftButton, modifiers: e.modifiers, x: width / 2, y: height / 2 }; if (act) act(m); else clicked(m) }
  Keys.onReturnPressed: function(e) { type(e) }
  Keys.onEnterPressed: function(e) { type(e) }
  Keys.onSpacePressed: function(e) { type(e) }
  Timer { id: typed; interval: 90 }

  Loader {
    anchors.fill: parent; active: press.glassy; scale: squeeze.value
    sourceComponent: Glass { radius: press.radius; tint: Look.block; deep: true }
  }
  Rectangle {
    id: face
    readonly property color bare: press.selected ? Look.accent : press.hovered ? press.hover : press.base
    readonly property color sunk: Qt.tint(bare, Qt.alpha(press.selected ? Look.accentText : Look.text, 0.08))
    anchors.fill: parent
    radius: press.radius
    // Pressed is darker on paper and lighter in the dark, from the first frame.
    color: press.down ? sunk : bare
    scale: squeeze.value
    // What it is going to, not what the pointer is doing: a motion reads its own settings before those are up to date.
    Behavior on color { id: tone; enabled: !press.still && !(tone.targetValue && Qt.colorEqual(tone.targetValue, face.sunk)); ColorAnimation { duration: tone.targetValue && Qt.colorEqual(tone.targetValue, press.base) ? Pace.unlit : Pace.lit } }
  }
  Splash { id: splash; anchors.fill: parent; radius: press.radius; scale: squeeze.value; held: area.containsPress; ink: press.selected ? Look.accentText : Look.text }
  Item { id: holder; anchors.fill: parent; scale: squeeze.value }
  Halo { on: press.activeFocus; radius: press.radius; gap: Qt.colorEqual(face.bare, Look.accent) ? 5 : 0; scale: squeeze.value }
  Spring { id: squeeze; target: press.down ? 1 - press.depth : 1; kind: Pace.press; rest: 0.0004 }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    property point from
    property bool lifted: false
    property int mods: 0
    preventStealing: press.pulls
    onPressed: function(mouse) { lifted = false; from = Qt.point(mouse.x, mouse.y); splash.at(mouse.x, mouse.y); mods = mouse.modifiers; if (!press.deaf && (press.opens || press.repeats || mouse.button === Qt.RightButton)) press.clicked(mouse) }
    onPositionChanged: function(mouse) { if (press.pulls && pressed && !lifted && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 10) { lifted = true; press.pulled() } }
    // A menu comes up with the button going down, as menus do; everything else waits for it to come up.
    onClicked: function(mouse) { if (!press.deaf && !lifted && !press.opens && !press.repeats && mouse.button !== Qt.RightButton) press.clicked(mouse) }
  }
}
