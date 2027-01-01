import QtQuick
import "."

// The small pieces the pages about the agents share.
QtObject {
  component Head: Label { height: 34; leftPadding: 4; font.pixelSize: 12; color: Look.dim; verticalAlignment: Text.AlignBottom; bottomPadding: 6 }
  component Plain: Label { font.pixelSize: 11; color: Look.dim }
  component Button: Act {}
  component Logo: Item {
    id: logo
    property var agent: null
    width: 26; height: 26
    Crisp { visible: !letter.visible; anchors.fill: parent; source: logo.agent && logo.agent.logo ? "file://" + logo.agent.logo : "" }
    Glyph { id: letter; visible: !!logo.agent && !!logo.agent.mark; anchors.centerIn: parent; text: logo.agent && logo.agent.mark || ""; font.family: "omarchy"; font.pixelSize: logo.height * 0.92 }
  }
  // One agent among several for the same job.
  component Pick: Press {
    id: pick
    property var agent: null
    property string text: agent ? agent.name : ""
    property bool on: false
    property bool able: true
    width: line.width + 24; height: 36; radius: 10; opacity: able ? 1 : 0.4; enabled: able
    base: on ? Look.fillHover : "transparent"; hover: on ? Look.fillHover : Look.fill
    Rectangle { anchors.fill: parent; radius: 10; color: "transparent"; border.width: pick.on ? 1.5 : 1; border.color: pick.on ? Look.accent : Look.line; Behavior on border.color { ColorAnimation { duration: Pace.fade } } }
    Row {
      id: line
      anchors.centerIn: parent; spacing: 8
      Logo { visible: !!pick.agent; width: 17; height: 17; anchors.verticalCenter: parent.verticalCenter; agent: pick.agent }
      Label { text: pick.text; color: pick.on ? Look.text : Look.dim; anchors.verticalCenter: parent.verticalCenter }
    }
  }
  component Tick: Tickbox {}
  component Toggle: Flip {}
}
