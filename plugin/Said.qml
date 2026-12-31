import QtQuick
import Quickshell
import "."

// Words of an answer, with the addresses in them as links.
Label {
  property string said: ""
  width: parent ? parent.width : 0
  wrapMode: Text.Wrap; elide: Text.ElideNone; textFormat: Text.StyledText; linkColor: Look.accent; lineHeight: 1.18
  text: Services.linked(said)
  onLinkActivated: function(u) { Quickshell.execDetached(["xdg-open", u]) }
  HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
}
