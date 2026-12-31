import QtQuick
import "."

// The small pieces the pages about the agents share.
QtObject {
  component Head: Label { height: 34; leftPadding: 4; font.pixelSize: 12; color: Look.dim; verticalAlignment: Text.AlignBottom; bottomPadding: 6 }
  component Plain: Label { font.pixelSize: 11; color: Look.dim }
  component Button: Press {
    id: button
    property string text: ""
    width: word.implicitWidth + 28; height: 34; radius: 10; base: Look.fillHover; hover: Qt.lighter(Look.fillHover, 1.2)
    Label { id: word; anchors.centerIn: parent; text: button.text; font.pixelSize: 12 }
  }
  component Logo: Item {
    id: logo
    property var agent: null
    width: 26; height: 26
    Image { visible: !letter.visible; anchors.fill: parent; source: logo.agent && logo.agent.logo ? "file://" + logo.agent.logo : ""; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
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
    Rectangle { anchors.fill: parent; radius: 10; color: "transparent"; border.width: pick.on ? 1.5 : 1; border.color: pick.on ? Look.accent : Look.line; Behavior on border.color { ColorAnimation { duration: 140 } } }
    Row {
      id: line
      anchors.centerIn: parent; spacing: 8
      Logo { visible: !!pick.agent; width: 17; height: 17; anchors.verticalCenter: parent.verticalCenter; agent: pick.agent }
      Label { text: pick.text; color: pick.on ? Look.text : Look.dim; anchors.verticalCenter: parent.verticalCenter }
    }
  }
  component Tick: Press {
    id: tick
    property string text: ""
    property bool on: false
    height: 32; radius: 9; hover: Look.fillHover
    Rectangle {
      x: 6; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; radius: 5; color: tick.on ? Look.accent : "transparent"; border.width: tick.on ? 0 : 1.5; border.color: Look.faint
      Behavior on color { ColorAnimation { duration: 120 } }
      Glyph { anchors.centerIn: parent; text: "󰄬"; font.pixelSize: 13; color: Look.accentText; scale: pop.value; Spring { id: pop; target: tick.on ? 1 : 0; frequency: 32; damping: 0.6 } }
    }
    Label { x: 31; width: parent.width - 34; elide: Text.ElideRight; height: parent.height; font.pixelSize: 12; color: tick.on ? Look.text : Look.dim; text: tick.text }
  }
  component Toggle: Press {
    id: toggle
    property bool on: false
    width: 46; height: 28; radius: 14; base: on ? Look.accent : Look.fillHover; hover: on ? Look.accent : Look.fillHover
    Rectangle { y: 4; width: 20; height: 20; radius: 10; x: knob.value; color: toggle.on ? Look.accentText : Look.pale ? "#ffffff" : Look.text }
    Spring { id: knob; target: toggle.on ? 22 : 4; frequency: 34; damping: 0.7; rest: 0.05 }
  }
}
