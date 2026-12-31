import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "."

// How the computer has been: a mark, what takes from it, every measure over time and what was put right by itself.
Flickable {
  id: page
  required property var app
  property bool on: true
  property var d: null
  property string span: "day"
  readonly property real half: (width - 38) / 2
  readonly property var found: d ? d.found : []
  readonly property var units: ({ cpu: "%", memory: "%", gpu: "%", gpuMemory: "%", disk: "%", swap: "%", wait: "%", heat: "°C", gpuHeat: "°C", vrm: "°C", board: "°C", ssd: "°C", fan: "rpm", pump: "rpm", power: "W", queue: "ms" })
  readonly property var groups: [["work", ["cpu", "memory", "gpu", "gpuMemory", "disk", "power"]], ["heat", ["heat", "gpuHeat", "vrm", "ssd", "board", "fan", "pump"]]]
  property string group: "work"
  // The measures this computer has, of the group that is open.
  readonly property var shown: {
    var all = d && d[span] || []
    return groups.find(function(g) { return g[0] === page.group })[1].map(function(k) { return { id: k, line: all.filter(function(o) { return o[k] }).map(function(o) { return [o.t, o[k][0], o[k][1]] }) } }).filter(function(m) { return m.line.length > 0 })
  }
  contentHeight: sheet.height + 28
  clip: true; boundsBehavior: Flickable.StopAtBounds
  C.ScrollBar.vertical: C.ScrollBar { policy: C.ScrollBar.AsNeeded }
  onOnChanged: if (on) reading.running = true
  Component.onCompleted: if (on) reading.running = true
  Timer { interval: 300000; repeat: true; running: page.on; onTriggered: reading.running = true }
  Process { id: reading; command: [page.app.bin + "/bosun-core", "sentinel", "history"]; stdout: StdioCollector { onStreamFinished: { try { page.d = JSON.parse(text) } catch (e) {} } } }
  function ago(at) { var s = Math.max(0, Date.now() / 1000 - at); return s < 3600 ? Math.max(1, Math.round(s / 60)) + " min" : s < 86400 ? Math.round(s / 3600) + " h" : Math.round(s / 86400) + " d" }
  // The question goes to the conversation, where the answer can be followed.
  function ask(f) { Services.send(app.t("health.ask").arg(f.title).arg(f.body || "")); Store.panelRequested("assistant", app.screen ? app.screen.name : "") }

  Spring { id: arrive; target: page.on && page.d ? 1 : 0; frequency: 9; damping: 0.95 }
  component Box: Item {
    id: box
    property int turn: 0
    default property alias inside: room.data
    readonly property real here: Math.max(0, Math.min(1, arrive.value * 1.7 - turn * 0.2))
    opacity: here
    transform: Translate { y: (1 - box.here) * 22 }
    Rectangle { anchors.fill: parent; radius: 18; color: Look.fill }
    Item { id: room; anchors.fill: parent }
  }

  Column {
    id: sheet
    x: 14; y: 14; width: page.width - 28; spacing: 10
    visible: !!page.d

    // ---- the mark, and the reason for it
    Box {
      width: parent.width; height: Math.max(132, 28 + reasons.height)
      Ring {
        x: 20; anchors.verticalCenter: parent.verticalCenter; width: 92; height: 92; thickness: 8; value: mark.value / 100
        color: !page.d ? Look.dim : page.d.score < 60 ? Look.crit : page.d.score < 80 ? Look.warn : Look.accent
        Spring { id: mark; target: page.d ? Math.max(0, page.d.score) : 0; frequency: 7; damping: 1; rest: 0.3 }
        Label { anchors.centerIn: parent; text: Math.round(mark.value); font.family: Look.display; font.pixelSize: 32; font.weight: Font.Medium; font.features: ({ tnum: 1 }) }
      }
      Column {
        id: reasons
        x: 136; anchors.verticalCenter: parent.verticalCenter; width: parent.width - x - 16; spacing: 6
        Label { visible: !page.found.length; font.pixelSize: 17; font.weight: Font.DemiBold; text: page.app.t("health.well") }
        Label { visible: !page.found.length; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; color: Look.dim; text: page.app.t(page.d && page.d.days >= 7 ? "health.well.about" : "health.new") }
        Repeater {
          model: page.found
          Item {
            id: reason
            required property var modelData
            width: reasons.width; height: 46
            Rectangle { y: 7; width: 4; height: 30; radius: 2; color: reason.modelData.weight >= 12 ? Look.crit : Look.warn }
            Label { x: 14; y: 4; height: 20; width: help.x - x - 12; font.weight: Font.DemiBold; text: reason.modelData.title }
            Label { x: 14; y: 23; height: 18; width: help.x - x - 12; font.pixelSize: 12; color: Look.dim; text: reason.modelData.body || "" }
            Press { id: help; visible: Services.on; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: helpWord.implicitWidth + 26; height: 32; radius: 10; base: Look.fill; onClicked: page.ask(reason.modelData); Label { id: helpWord; anchors.centerIn: parent; text: page.app.t("health.fix"); font.weight: Font.Medium } }
          }
        }
      }
    }

    // ---- every measure over time
    Item {
      width: parent.width; height: 44
      Segments { y: 8; options: page.groups.map(function(g) { return [g[0], page.app.t("health." + g[0])] }); value: page.group; size: 12; cell: 28; onChosen: function(to) { page.group = to } }
      Segments { y: 8; anchors.right: parent.right; options: [["day", page.app.t("health.day")], ["week", page.app.t("health.week")], ["month", page.app.t("health.month")]]; value: page.span; size: 12; cell: 28; onChosen: function(to) { page.span = to } }
    }
    Box {
      visible: page.shown.length === 0; turn: 1; width: parent.width; height: 84
      Label { anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Look.dim; text: page.app.t("health.none") }
    }
    Grid {
      columns: 2; spacing: 10; width: parent.width
      Repeater {
        model: page.shown.length
        Box {
          id: tile
          required property int index
          readonly property var m: page.shown[index] || { id: "", line: [] }
          turn: 1 + Math.floor(index / 2); width: page.half; height: 170
          Chart { x: 16; y: 14; width: parent.width - 32; tall: 96; title: tile.m.id ? page.app.says("h.m." + tile.m.id) : ""; unit: page.units[tile.m.id] || ""; line: tile.m.line }
        }
      }
    }

    // ---- what was put right without anybody asking
    Label { visible: done.count > 0; height: 34; verticalAlignment: Text.AlignBottom; font.pixelSize: 12; color: Look.dim; text: page.app.t("health.done") }
    Box {
      visible: done.count > 0; turn: 2; width: parent.width; height: rows.height + 16
      Column {
        id: rows
        y: 8; width: parent.width
        Repeater {
          id: done
          model: page.d ? page.d.done : []
          Item {
            id: row
            required property var modelData
            required property int index
            width: rows.width; height: about.visible ? 48 : 36
            Rectangle { visible: row.index > 0; x: 16; width: parent.width - 32; height: 1; color: Look.line }
            Label { x: 16; y: 8; height: 20; width: parent.width - 110; font.weight: Font.Medium; text: row.modelData.title || "" }
            Label { id: about; visible: !!row.modelData.body; x: 16; y: 25; height: 18; width: parent.width - 110; font.pixelSize: 12; color: Look.dim; text: row.modelData.body || "" }
            Label { anchors.right: parent.right; anchors.rightMargin: 16; y: 8; height: 20; font.pixelSize: 12; color: Look.faint; text: page.ago(row.modelData.at); font.features: ({ tnum: 1 }) }
          }
        }
      }
    }
    Item { width: 1; height: 4 }
  }
}
