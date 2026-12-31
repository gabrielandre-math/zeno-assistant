import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import "."

// The settings of the assistant, how the computer has been and what crashed, in one glass card.
Stage {
  id: options
  property string page: "settings"
  signal turned(string to)
  readonly property var pages: ["settings", "health", "crashes"]
  cardWidth: 800; cardHeight: Math.min(760, (screen ? screen.height : 1080) * 0.82); level: 0.5
  focusItem: keys
  // What the pages ask of the window they live in.
  readonly property string home: Quickshell.env("HOME")
  readonly property string bin: home + "/.local/share/bosun"
  function t(k) { return Store.t("t." + k) }
  function says(k) { return Store.t(k) }

  Item {
    id: keys
    anchors.fill: parent; focus: true
    Keys.onEscapePressed: options.dismissed()
    Item {
      id: head
      width: parent.width; height: 62
      Sigil { x: 22; anchors.verticalCenter: parent.verticalCenter; size: 25; busy: Services.busy > 0 }
      Label { x: 60; anchors.verticalCenter: parent.verticalCenter; text: Services.name; font.pixelSize: 16; font.weight: Font.DemiBold; font.family: Look.display }
      Segments { anchors.right: close.left; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; options: options.pages.map(function(p) { return [p, Store.t("tab." + p)] }); value: options.page; onChosen: function(to) { if (to !== options.page) options.turned(to) } }
      Press { id: close; anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 16; onClicked: options.dismissed(); Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 13; color: Look.dim } }
      Rectangle { anchors.bottom: parent.bottom; x: 22; width: parent.width - 44; height: 1; color: Look.line }
    }
    Item {
      anchors { fill: parent; topMargin: head.height; bottomMargin: 6 }
      Flickable {
        id: roll
        anchors.fill: parent; visible: options.page === "settings"; clip: true; contentHeight: all.height + 36; boundsBehavior: Flickable.StopAtBounds
        C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
        Agents { id: all; x: 22; y: 8; width: roll.width - 44 }
      }
      Loader { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } active: options.page === "health"; sourceComponent: Health { app: options; on: options.open } }
      Loader { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } active: options.page === "crashes"; sourceComponent: Crashes { app: options; on: options.open } }
    }
  }
}
