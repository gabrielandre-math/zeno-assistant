import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "."

// What crashed, why, and what was done about it. The watcher writes the list and the repairs go into it.
Item {
  readonly property alias reel: reel_
  id: page
  required property var app
  property bool on: true
  property var list: []
  // The lists of files that are open, by repair.
  property var open: ({})
  // The crash whose repair nobody took.
  property string refused: ""
  readonly property string home: Quickshell.env("HOME")

  FileView {
    path: page.home + "/.local/state/zeno/crashes.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { page.list = JSON.parse(text()) } catch (e) {} }
  }
  // Their names are data, in agents.json. Newer repairs also say which account it was.
  readonly property var names: { var all = {}; try { JSON.parse(book.text()).agents.forEach(function(a) { all[a.id] = a.name }) } catch (e) {} return all }
  FileView { id: book; path: Qt.resolvedUrl("agents.json").toString().replace("file://", ""); blockLoading: true; printErrors: false }
  function named(fix) { return fix.name || names[fix.agent] || "" }
  // One request at a time; what comes of it shows up in the list.
  Process { id: asking; property string about: ""; onExited: function(code) { if (code !== 0 && about) page.refused = about } }
  function mechanic(about, words) { if (asking.running) return; refused = ""; asking.about = about; asking.command = [home + "/.local/share/zeno/zeno-core", "repair"].concat(words); asking.running = true }

  function when(at) {
    var d = new Date(at * 1000), now = new Date(), days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
    return (days === 0 ? app.t("cr.today") : days === 1 ? app.t("cr.yesterday") : d.toLocaleDateString(app.loc, Locale.ShortFormat)) + ", " + Qt.formatTime(d, "HH:mm")
  }

  Column {
    visible: !page.list.length; anchors.centerIn: parent; spacing: 6
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: page.app.t("cr.none"); font.pixelSize: 15; font.weight: Font.DemiBold }
    Label { anchors.horizontalCenter: parent.horizontalCenter; text: page.app.t("cr.noneMore"); color: Look.dim }
  }

  component Said: Column {
    property string title: ""
    property string text: ""
    property bool mono: false
    visible: text !== ""; width: parent.width; spacing: 1
    Label { text: parent.title; font.pixelSize: 11; color: Look.dim }
    Label { width: parent.width; wrapMode: Text.Wrap; text: parent.text; font.family: parent.mono ? "monospace" : Look.font; font.pixelSize: parent.mono ? 12 : 13 }
  }
  component Button: Press {
    id: button
    property string text: ""
    width: word.implicitWidth + 28; height: 34; radius: 10; base: Look.fillHover; hover: Qt.lighter(Look.fillHover, 1.2); opacity: enabled ? 1 : 0.5
    Label { id: word; anchors.centerIn: parent; text: button.text; font.pixelSize: 12 }
  }

  ListView {
    id: view
    Reel { id: reel_; flick: view }
    anchors { fill: parent; margins: 14 }
    clip: true; spacing: 10; boundsBehavior: Flickable.StopAtBounds
    C.ScrollBar.vertical: Rail {}
    // A number, so that news about one crash does not rebuild the others.
    model: page.list.length
    delegate: Rectangle {
      id: row
      required property int index
      readonly property var crash: page.list[index] || ({ ref: [] })
      readonly property var fix: crash.fix || null
      readonly property string key: crash.at + " " + crash.title
      readonly property bool plain: ["fixed", "alone", "reopened", "open"].indexOf(crash.done) >= 0
      readonly property bool going: !!fix && (fix.state === "queued" || fix.state === "working")
      readonly property var files: fix && fix.files || []
      readonly property string step: fix && fix.command && !fix.applied && (fix.state === "found" || fix.state === "fixed" && files.length > 0) ? fix.command : ""
      readonly property bool askable: (!fix || ["failed", "unknown", "undone"].indexOf(fix.state) >= 0) && crash.done !== "fixed" && (crash.ref || []).length === 4
      width: view.width; height: words.height + 28; radius: 18; color: Look.fill

      Column {
        id: words
        x: 16; y: 14; width: parent.width - 32; spacing: 12
        Item {
          width: parent.width; height: Math.max(what.height, ask.visible ? ask.height : 0)
          Column {
            id: what
            width: parent.width - (ask.visible ? ask.width + 14 : 0); spacing: 4
            Row {
              spacing: 10
              Label { id: name; text: row.crash.title || ""; font.pixelSize: 14; font.weight: Font.DemiBold }
              Label { height: name.height; color: Look.dim; font.pixelSize: 12; text: page.when(row.crash.at) }
              Label { height: name.height; color: Look.dim; font.pixelSize: 12; visible: row.crash.times > 1; text: page.app.t("cr.times").replace("%1", row.crash.times) }
            }
            Label { width: parent.width; wrapMode: Text.Wrap; text: page.app.t("cr." + row.crash.why) + (row.crash.where ? " " + page.app.t("cr.where").replace("%1", row.crash.where) + "." : "") }
            Label { width: parent.width; visible: !!row.crash.said; elide: Text.ElideRight; color: Look.dim; font.family: "monospace"; font.pixelSize: 11; text: row.crash.said || "" }
            Label { visible: !!row.crash.done; font.pixelSize: 12; color: row.plain ? Look.dim : Look.warn; text: page.app.t("cr." + row.crash.done) }
          }
          Button {
            id: ask
            visible: row.askable; enabled: !asking.running
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            text: page.app.t(row.fix ? "cr.again" : "cr.repair")
            onClicked: page.mechanic(row.key, ["ask"].concat(row.crash.ref))
          }
        }
        // Nobody is set to repair: where to choose who does.
        Item {
          visible: page.refused === row.key; width: parent.width; height: 34
          Label { height: parent.height; width: parent.width - pick.width - 14; font.pixelSize: 12; color: Look.warn; text: page.app.t("cr.nobody") }
          Button { id: pick; anchors.right: parent.right; text: page.app.t("cr.choose"); onClicked: Store.panelRequested("settings", Screen.name) }
        }

        Rectangle { visible: !!row.fix; width: parent.width; height: 1; color: Look.line }
        Item {
          visible: !!row.fix; width: parent.width; height: Math.max(20, undo.visible ? undo.height : 0)
          Row {
            anchors.verticalCenter: parent.verticalCenter; spacing: 10
            // Three marks that take turns while the agent works.
            Row {
              visible: row.going; spacing: 4; anchors.verticalCenter: parent.verticalCenter
              Repeater {
                model: 3
                Rectangle {
                  id: beat
                  required property int index
                  width: 5; height: 5; radius: 2.5; color: Look.accent; opacity: 0.25
                  SequentialAnimation on opacity {
                    running: row.going && page.on && page.visible; loops: Animation.Infinite
                    PauseAnimation { duration: beat.index * 180 }
                    NumberAnimation { to: 1; duration: 260 }
                    NumberAnimation { to: 0.25; duration: 420 }
                    PauseAnimation { duration: (2 - beat.index) * 180 + 200 }
                  }
                }
              }
            }
            Label { id: how; font.weight: Font.DemiBold; color: !row.fix ? Look.dim : row.fix.state === "fixed" ? Look.accent : row.fix.state === "failed" ? Look.warn : Look.text; text: row.fix ? page.app.t("cr.fix." + row.fix.state) : "" }
            Label {
              height: how.height; font.pixelSize: 12; color: Look.dim
              text: !row.fix ? "" : page.named(row.fix) ? page.app.t("cr.by").replace("%1", page.named(row.fix)).replace("%2", page.when(row.fix.at).toLowerCase()) : page.when(row.fix.at)
            }
          }
          Button { id: undo; anchors.right: parent.right; visible: !!row.fix && row.fix.state === "fixed" && row.files.length > 0; enabled: !asking.running; text: page.app.t("cr.undo"); onClicked: page.mechanic("", ["undo", row.fix.id]) }
        }
        Label { visible: !!row.fix && (row.fix.state === "failed" || row.fix.state === "unknown" && !row.fix.cause); width: parent.width; wrapMode: Text.Wrap; color: Look.dim; text: row.fix ? page.app.t("cr.fix." + row.fix.state + ".more") : "" }
        Said { visible: text !== "" && !row.going && row.fix.state !== "failed"; title: page.app.t(row.fix && (row.fix.certainty === "likely" || row.fix.state === "unknown") ? "cr.likely" : "cr.was"); text: row.fix && row.fix.cause || "" }
        Said { visible: text !== "" && !row.going; title: page.app.t(row.fix && row.fix.state === "undone" ? "cr.tried" : "cr.did"); text: row.fix && row.fix.did || "" }
        Said { visible: text !== ""; title: page.app.t("cr.applied"); text: row.fix && row.fix.state === "fixed" && row.step === "" && row.fix.command || ""; mono: true }

        Column {
          visible: row.files.length > 0 && !row.going; width: parent.width; spacing: 6
          Press {
            width: count.implicitWidth + 40; height: 26; radius: 8; x: -8; hover: Look.fillHover
            readonly property bool wide: page.open[row.fix && row.fix.id] === true
            onClicked: { var o = Object.assign({}, page.open); o[row.fix.id] = !wide; page.open = o }
            Label { id: count; x: 8; height: parent.height; font.pixelSize: 12; color: Look.dim; text: page.app.t(row.files.length === 1 ? "cr.file" : "cr.files").replace("%1", row.files.length) }
            Glyph { anchors.right: parent.right; anchors.rightMargin: 8; height: parent.height; text: "󰅀"; font.pixelSize: 14; color: Look.dim; rotation: fold.value; Spring { id: fold; target: page.open[row.fix && row.fix.id] === true ? 180 : 0; kind: Pace.move; rest: 0.5 } }
          }
          Column {
            visible: page.open[row.fix && row.fix.id] === true; width: parent.width; spacing: 3
            Repeater { model: row.files; Label { required property string modelData; width: parent.width; elide: Text.ElideMiddle; font.family: "monospace"; font.pixelSize: 11; color: Look.dim; text: modelData.replace(page.home + "/", "~/") } }
          }
        }

        // What needs the password of the computer waits for the person, with the command in sight.
        Column {
          visible: row.step !== ""; width: parent.width; spacing: 8
          Label { width: parent.width; wrapMode: Text.Wrap; text: page.app.t(row.fix && row.fix.can ? "cr.step" : "cr.hand") + (row.fix && row.fix.why ? ". " + row.fix.why : "") }
          Rectangle {
            width: parent.width; height: Math.max(order.height + 20, 44); radius: 12; color: Look.fill
            Label { id: order; x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - go.width - 34; wrapMode: Text.WrapAnywhere; font.family: "monospace"; font.pixelSize: 12; text: row.step }
            Button { id: go; anchors.right: parent.right; anchors.rightMargin: 5; anchors.verticalCenter: parent.verticalCenter; readonly property bool can: !!row.fix && row.fix.can === true; enabled: !can || !asking.running; text: page.app.t(can ? "cr.apply" : taken.running ? "cr.copied" : "cr.copy"); onClicked: { if (can) page.mechanic("", ["apply", row.fix.id]); else { Quickshell.clipboardText = row.step; taken.restart() } } Timer { id: taken; interval: 1600 } }
          }
        }
      }
    }
  }
}
