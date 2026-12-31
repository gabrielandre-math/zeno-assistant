import QtQuick
import "."

// Hover fill, press squeeze and keyboard focus for anything clickable.
Item {
  id: press
  property real radius: 12
  property color base: "transparent"
  property color hover: Look.fillHover
  property bool selected: false
  // Standing on the wallpaper by itself.
  property bool glassy: false
  readonly property bool hovered: area.containsMouse
  readonly property bool down: area.pressed
  property alias cursorShape: area.cursorShape
  property alias acceptedButtons: area.acceptedButtons
  default property alias body: holder.data
  signal clicked(var mouse)
  // With this on, moving away with the button down is a pull and no longer a click.
  property bool pulls: false
  signal pulled()

  activeFocusOnTab: true
  Keys.onReturnPressed: clicked({ button: Qt.LeftButton })
  Keys.onSpacePressed: clicked({ button: Qt.LeftButton })

  Loader {
    anchors.fill: parent; active: press.glassy; scale: squeeze.value
    sourceComponent: Glass { radius: press.radius; tint: Look.block; deep: true }
  }
  Rectangle {
    anchors.fill: parent
    radius: press.radius
    color: press.selected ? Look.accent : press.hovered ? press.hover : press.base
    border.width: press.activeFocus ? 2 : 0
    border.color: Look.accent
    scale: squeeze.value
    Behavior on color { ColorAnimation { duration: 120 } }
  }
  Splash { id: splash; anchors.fill: parent; radius: press.radius; scale: squeeze.value; ink: press.selected ? Look.accentText : Look.text }
  Item { id: holder; anchors.fill: parent; scale: squeeze.value }
  Spring { id: squeeze; target: press.down ? 0.94 : 1; frequency: 34; damping: 0.5 }
  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    property point from
    property bool lifted: false
    preventStealing: press.pulls
    onPressed: function(mouse) { lifted = false; from = Qt.point(mouse.x, mouse.y); splash.at(mouse.x, mouse.y) }
    onPositionChanged: function(mouse) { if (press.pulls && pressed && !lifted && Math.hypot(mouse.x - from.x, mouse.y - from.y) > 10) { lifted = true; press.pulled() } }
    onClicked: function(mouse) { if (!lifted) press.clicked(mouse) }
  }
}
