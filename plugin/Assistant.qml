import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "."

// The assistant: its name, the accounts that work for it, what it takes care of, and what it is connected to.
Column {
  id: root
  required property var page
  readonly property var conf: Services.conf
  readonly property string tool: page.home + "/.local/share/zeno/zeno-core"
  spacing: 6
  function t(k) { return page.t("as." + k) }

  // ---- the accounts. One of each company: work never moves to a second account of the same one when a limit ends.
  readonly property var could: page.cards.filter(function(c) { return page.able.indexOf(c.id) >= 0 && c.state === "on" })
  readonly property var hands: could.filter(function(c) { return conf.hands.indexOf(c.key) >= 0 })
  function called(c) { return c.title === c.name && c.plan ? c.name + " " + c.plan : c.title }
  // What was given by name to an account that now works for the assistant is the assistant's.
  function hire(keys) {
    var d = Object.assign({}, Look.prefs.duties)
    Object.keys(d).forEach(function(k) { if (keys.indexOf(d[k]) >= 0) delete d[k] })
    Look.choose("duties", d)
    Services.set("hands", keys)
    again.restart()
  }
  function pick(c) {
    if (conf.hands.indexOf(c.key) >= 0) return hire(conf.hands.filter(function(k) { return k !== c.key }))
    hire(conf.hands.filter(function(k) { return k.split(":")[0] !== c.id }).concat([c.key]))
  }
  function turn() {
    if (conf.on) return Services.set("on", false)
    var first = conf.hands.length ? conf.hands : could.filter(function(c, i) { return !page.called(c.key) && could.findIndex(function(o) { return o.id === c.id && !page.called(o.key) }) === i }).map(function(c) { return c.key })
    Services.set("on", true)
    hire(first)
  }

  // ---- what they are connected to
  Timer { id: again; interval: 500; onTriggered: if (conf.on) looking.running = true }
  Process { id: looking; command: [root.tool, "team", "assistant", "look"] }
  Connections { target: page; function onBusyChanged() { if (page.busy === "") again.restart() } }
  Component.onCompleted: if (conf.on) again.restart()
  // Back from the browser: what was signed in to there shows here.
  readonly property bool active: Window.active
  onActiveChanged: if (active && conf.on) again.restart()
  readonly property var links: Services.links.filter(function(l) { return conf.hands.indexOf(l.key) >= 0 || l.key === "local" })
  readonly property var open: links.filter(function(l) { return l.state === "on" })
  readonly property var shut: links.filter(function(l) { return l.state !== "on" })
  readonly property var spare: Services.shelf.links.filter(function(s) { return !links.some(function(l) { return l.id === s.id }) })
  function level(l) { return conf.links[l.key + " " + l.id] || "" }
  function allow(l, to) {
    var n = Object.assign({}, conf.links); if (to) n[l.key + " " + l.id] = to; else delete n[l.key + " " + l.id]; Services.set("links", n)
    // Asking to be told is worth nothing with both of the times off.
    if (to === "tell" && conf.brief < 0 && !conf.every) { Services.set("brief", 8); Services.set("every", 60) }
  }
  function owner(l) { if (l.key === "local") return ""; var c = could.find(function(c) { return c.key === l.key }); return c ? called(c) : "" }
  function when(r) {
    var days = r.days || [], names = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"], loc = Qt.locale(root.t("locale"))
    if (r.every > 0) return (r.until ? r.until + ", " : "") + (r.every % 60 ? root.t("each").replace("%1", r.every) : root.t("every").replace("%1", r.every / 60)).toLowerCase()
    if (r.once) return Qt.formatDate(new Date(r.once + "T12:00"), Look.shortDay) + ", " + r.at
    return (days.length ? days.map(function(d) { return loc.standaloneDayName((names.indexOf(d) + 1) % 7, Locale.ShortFormat).replace(".", "") }).join(", ") : root.t("daily")) + ", " + r.at
  }
  function connect(key, id) { adding = ""; if (key === "local") { Services.enter(id); return } page.terminal("link", "'" + tool + "' team assistant connect '" + key + "' '" + id.replace(/'/g, "") + "'") }
  property string adding: ""
  property bool shelfOpen: !page.whole
  // Every other service that was seen to answer.
  property var more: []
  readonly property var subjects: ["tasks", "mail", "calendar", "files", "notes", "design", "code", "databases", "sales", "money", "data", "law", "health", "science", "learning", "travel", "shopping"]
  property string subject: ""
  FileView { path: root.conf.on && !page.whole ? Qt.resolvedUrl("Kit/directory.json").toString().replace("file://", "") : ""; printErrors: false; onLoaded: { try { root.more = JSON.parse(text()).links } catch (e) {} } }
  // All there is to connect: first the ones everybody uses, then the others, from the most used to the least.
  readonly property var whole: spare.concat(more.filter(function(s) { return !links.some(function(l) { return l.id === s.id }) }))
  function many(n) { return n.toLocaleString(page.place, "f", 0) }
  function bare(s) { return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase() }

  component Line: Rectangle { width: parent ? parent.width : 0; height: 1; color: Look.line }
  component Setting: Item {
    id: setting
    property string title: ""
    property string note: ""
    default property alias body: right.data
    readonly property bool slim: width < right.width + 230
    width: parent ? parent.width : 0; height: slim ? says.height + right.height + 10 : Math.max(says.height, right.height)
    Column {
      id: says
      width: setting.slim ? parent.width : parent.width - right.width - 18; spacing: 2
      anchors.verticalCenter: setting.slim ? undefined : parent.verticalCenter
      Label { width: parent.width; text: setting.title }
      Pieces.Plain { visible: text !== ""; width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone; text: setting.note }
    }
    Item { id: right; width: childrenRect.width; height: childrenRect.height; anchors.right: setting.slim ? undefined : parent.right; y: setting.slim ? says.height + 10 : (setting.height - height) / 2 }
  }

  // The services have a page of their own; there this part only shows while the assistant is off.
  Pieces.Head { visible: root.page.whole || !root.conf.on; text: root.t("head") }
  Rectangle {
    visible: root.page.whole || !root.conf.on
    width: parent.width; height: about.height + 32; radius: 12; color: Look.fill
    Column {
      id: about
      x: 16; y: 16; width: parent.width - 32; spacing: 14
      Item {
        width: parent.width; height: Math.max(who.height, 28)
        Sigil { y: 3; size: 30; busy: Services.busy > 0 }
        Column {
          id: who
          x: 44; width: parent.width - 114; spacing: 3
          TextInput {
            id: name
            width: parent.width; color: Look.text; selectionColor: Look.accent; selectedTextColor: Look.accentText; font.family: Look.font; font.pixelSize: 15; font.weight: Font.DemiBold; clip: true; maximumLength: 28
            text: root.conf.name || root.t("name")
            onEditingFinished: { var n = text.trim().replace(/[<>"\\]/g, ""); if (n !== root.conf.name && n !== root.t("name")) Services.set("name", n); focus = false }
            EditMenu { anchors.fill: parent; edit: name }
            Rectangle { visible: name.activeFocus; y: parent.height + 1; width: Math.max(40, name.contentWidth); height: 1.5; color: Look.accent }
          }
          Pieces.Plain { width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone; text: root.t("note") }
        }
        Pieces.Toggle { anchors.right: parent.right; on: root.conf.on; enabled: root.could.length > 0; onClicked: root.turn() }
      }
      Pieces.Plain { visible: !root.could.length && page.facts !== null; text: root.t("nobody") }
      Column {
        visible: root.conf.on; width: parent.width; spacing: 14
        Line {}
        Column {
          width: parent.width; spacing: 9
          Label { text: root.t("hands") }
          Flow {
            width: parent.width; spacing: 8
            Repeater { model: root.could.length; Pieces.Pick { required property int index; readonly property var card: root.could[index] || null; agent: card; text: card ? root.called(card) : ""; on: !!card && root.conf.hands.indexOf(card.key) >= 0; onClicked: root.pick(card) } }
          }
          Pieces.Plain { width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone; color: root.hands.length ? Look.dim : Look.warn; text: root.t(root.hands.length ? "hands.note" : "hands.none") }
        }
        Setting { title: root.t("access"); note: root.t("access." + (root.conf.access === "full" ? "full" : "ask")); Segments { options: ["ask", "full"].map(function(k) { return [k, root.t("access." + k + ".short")] }); value: root.conf.access === "full" ? "full" : "ask"; onChosen: function(to) { Services.set("access", to) } } }
        Setting { title: root.t("spend"); note: root.t("spend." + root.conf.spend); Segments { options: ["less", "even", "more"].map(function(k) { return [k, root.t("spend." + k + ".short")] }); value: root.conf.spend; onChosen: function(to) { Services.set("spend", to) } } }
        Line {}
        Column {
          width: parent.width; spacing: 8
          Label { text: root.t("cares") }
          Grid { id: boxes; width: parent.width; columns: Math.max(2, Math.floor(width / 142)); columnSpacing: 4; rowSpacing: 2; Repeater { model: page.alone.concat(page.asked); Pieces.Tick { width: (boxes.width - (boxes.columns - 1) * 4) / boxes.columns; required property string modelData; text: page.t("duty." + modelData); on: page.owner(modelData) === "assistant"; onClicked: page.assign(modelData, "assistant") } } }
        }
        Line {}
        Setting { title: root.t("brief"); note: root.t("brief.note"); Segments { pad: 20; options: [[-1, root.t("never")]].concat([7, 8, 9, 10].map(function(h) { return [h, root.t("hour").replace("%1", h)] })); value: root.conf.brief; onChosen: function(to) { Services.set("brief", to) } } }
        Setting { title: root.t("news"); note: root.t("news.note"); Segments { pad: 20; options: [[0, root.t("never")]].concat([60, 180, 360].map(function(m) { return [m, root.t("every").replace("%1", m / 60)] })); value: root.conf.every; onChosen: function(to) { Services.set("every", to) } } }
        Setting { title: root.t("place.desk"); note: root.t("place.desk.note"); Pieces.Toggle { on: Look.prefs.deskAide !== false; onClicked: Look.choose("deskAide", !on) } }
        Setting { visible: Look.prefs.deskAide !== false; title: root.t("place.fold"); note: root.t("place.fold.note"); Pieces.Toggle { on: Look.prefs.aideFold !== false; onClicked: Look.choose("aideFold", !on) } }
        Setting { visible: Look.prefs.deskAide !== false; title: Store.t("corner"); note: Store.t("corner.note"); Segments { pad: 20; options: ["tl", "tr", "bl", "br"].map(function(k) { return [k, Store.t("corner." + k)] }); value: Look.prefs.corner || "tl"; onChosen: function(to) { Look.choose("corner", to) } } }
        Line { visible: Services.routines.length > 0 }
        Column {
          visible: Services.routines.length > 0; width: parent.width; spacing: 4
          Label { text: root.t("routines") }
          Repeater {
            model: Services.routines.length
            Item {
              id: habit
              required property int index
              readonly property var one: Services.routines[index] || ({ words: "", days: [], every: 0 })
              width: parent.width; height: 40
              Column { width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; spacing: 1; Label { width: parent.width; font.pixelSize: 13; text: habit.one.words } Pieces.Plain { width: parent.width; text: root.when(habit.one) } }
              Press { tip: "stop"; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 8; onClicked: Quickshell.execDetached([root.tool, "team", "assistant", "stop", habit.one.id]); Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } }
            }
          }
        }
        Line { visible: Services.notes.length > 0 }
        Column {
          visible: Services.notes.length > 0; width: parent.width; spacing: 4
          Label { text: root.t("notes") }
          Repeater {
            model: Services.notes.length
            Item {
              id: note
              required property int index
              width: parent.width; height: Math.max(28, words.height + 8)
              Label { id: words; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; wrapMode: Text.Wrap; elide: Text.ElideNone; font.pixelSize: 12; color: Look.dim; text: Services.notes[note.index] || "" }
              Press { tip: "forget"; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 8; onClicked: Quickshell.execDetached([root.tool, "team", "assistant", "forget", String(note.index)]); Glyph { anchors.centerIn: parent; text: "󰅖"; font.pixelSize: 12; color: Look.dim } }
            }
          }
        }
      }
    }
  }

  // ---- connections
  Press {
    visible: root.conf.on && root.page.whole; width: parent.width; height: 52; radius: 12; base: Look.fill; hover: Look.fillHover
    onClicked: root.page.wanted("links")
    Row { x: 16; height: parent.height; spacing: 8; Repeater { model: root.open.slice(0, 6); ServiceMark { required property var modelData; anchors.verticalCenter: parent.verticalCenter; size: 18; service: modelData.id } } Label { height: parent.height; leftPadding: root.open.length ? 6 : 0; text: root.t("links") } }
    Label { anchors.right: parent.right; anchors.rightMargin: 42; height: parent.height; color: Look.dim; text: root.open.length || "" }
    Glyph { anchors.right: parent.right; anchors.rightMargin: 16; height: parent.height; text: "󰅂"; font.pixelSize: 16; color: Look.dim }
  }
  Rectangle {
    visible: root.conf.on && !root.page.whole
    width: parent.width; height: all.height + 12; radius: 12; color: Look.fill
    Column {
      id: all
      y: 6; width: parent.width
      Pieces.Plain { visible: !root.links.length; x: 16; height: 44; text: root.t(looking.running ? "links.looking" : "links.none") }
      Repeater {
        model: root.open.concat(root.shut).length
        Item {
          id: link
          required property int index
          readonly property var one: root.open.concat(root.shut)[index] || ({ id: "", key: "", state: "" })
          readonly property bool on: one.state === "on"
          readonly property bool slim: width < 560
          width: all.width; height: slim ? 92 : 58
          Rectangle { visible: link.index > 0; x: 54; width: parent.width - x; height: 1; color: Look.line }
          ServiceMark { x: 17; y: 18; size: 22; service: link.one.id; opacity: link.on ? 1 : 0.6 }
          Column {
            x: 54; y: 13; width: parent.width - 54 - (link.slim ? 16 : right.width + 28); spacing: 2
            Label { width: parent.width; text: link.one.name || "" }
            Pieces.Plain { width: parent.width; text: link.one.key === "local" ? root.t("own") : root.t(link.on ? "with" : "login").replace("%1", root.owner(link.one)) }
          }
          Item {
            id: right
            width: link.on ? levels.width : enter.width; height: 36
            anchors.right: link.slim ? undefined : parent.right; anchors.rightMargin: 12; x: link.slim ? 54 : 0; y: link.slim ? 48 : 11
            Segments { id: levels; visible: link.on; size: 12; pad: 20; options: [["", root.t("level.off")], ["ask", root.t("level.ask")], ["tell", root.t("level.tell")]]; value: root.level(link.one); onChosen: function(to) { root.allow(link.one, to) } }
            Pieces.Button { id: enter; visible: !link.on; enabled: page.busy === ""; opacity: enabled ? 1 : 0.5; text: root.t("enter"); onClicked: root.connect(link.one.key, link.one.id) }
          }
        }
      }
      Rectangle { visible: root.links.length > 0; x: 54; width: parent.width - x; height: 1; color: Look.line }
      Press {
        width: parent.width; height: 48; radius: 12; hover: Look.fill
        onClicked: { root.shelfOpen = !root.shelfOpen; root.adding = "" }
        Label { x: 16; height: parent.height; text: root.t(page.busy === "link" ? "waiting" : "add") }
        Label { anchors.right: parent.right; anchors.rightMargin: 42; height: parent.height; color: Look.dim; text: root.more.length ? root.many(root.whole.length) : "" }
        Glyph { anchors.right: parent.right; anchors.rightMargin: 16; height: parent.height; text: "󰅀"; font.pixelSize: 16; color: Look.dim; rotation: fold.value; Spring { id: fold; target: root.shelfOpen ? 180 : 0; kind: Pace.move; rest: 0.5 } }
      }
      Item {
        width: parent.width; height: opening.value * (shelf.height + 14); clip: true; visible: height > 1
        Spring { id: opening; target: root.shelfOpen ? 1 : 0; kind: Pace.unfold; rest: 0.002; onRunningChanged: if (!running && root.shelfOpen) shelf.show() }
        Column {
          id: shelf
          x: 12; width: parent.width - 24; spacing: 10
          // Open, it is brought into sight whole.
          function show() { if (root.page.wheel) root.page.wheel.see(shelf.mapToItem(root.page.wheel.flick.contentItem, 0, 0).y - 58, shelf.height + 80) }
          Item {
            width: parent.width; height: 38
            Field { id: find; anchors.fill: parent; size: 13; hint: root.t("find"); onTextChanged: grid.home() }
            Label { anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height; font.pixelSize: 12; color: Look.dim; visible: !!find.text.trim() || root.subject !== ""; text: root.many(grid.fitting.length) }
          }
          Flow {
            width: parent.width; spacing: 6
            Repeater {
              model: root.subjects
              Press {
                id: topic
                required property string modelData
                readonly property bool on: root.subject === modelData
                width: word.implicitWidth + 22; height: 28; radius: 14; base: on ? Look.fillHover : "transparent"; hover: Look.fillHover
                onClicked: { root.subject = on ? "" : modelData; root.adding = ""; grid.home() }
                Rectangle { anchors.fill: parent; radius: 14; color: "transparent"; border.width: topic.on ? 1.5 : 1; border.color: topic.on ? Look.accent : Look.line }
                Label { id: word; anchors.centerIn: parent; font.pixelSize: 12; color: topic.on ? Look.text : Look.dim; text: root.t("of." + topic.modelData) }
              }
            }
          }
          GridView {
            id: grid
            readonly property var fitting: {
              var said = root.bare(find.text.trim()), about = root.subject
              if (!said && !about) return root.whole
              var list = root.whole.filter(function(s) { return (!said || root.bare(s.name + " " + s.id).indexOf(said) >= 0) && (!about || (s.of || []).indexOf(about) >= 0) })
              // What begins with the word comes before what only has it inside.
              return said ? list.filter(function(s) { return root.bare(s.name).indexOf(said) === 0 }).concat(list.filter(function(s) { return root.bare(s.name).indexOf(said) !== 0 })) : list
            }
            readonly property int columns: Math.max(2, Math.floor(width / 190))
            function home() { turn.stop(); contentY = 0 }
            Reel { id: turn; flick: grid; outer: root.page.wheel }
            C.ScrollBar.vertical: Rail {}
            // Half a line at the end says that there is more.
            width: parent.width + 6; height: Math.min(Math.ceil(fitting.length / columns) * cellHeight, cellHeight * 7.5); visible: fitting.length > 0; clip: true
            cellWidth: Math.floor(width / columns); cellHeight: 52; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 200
            model: fitting
            delegate: Item {
              id: cell
              required property var modelData
              width: grid.cellWidth; height: grid.cellHeight
              Press {
                id: one
                readonly property bool chosen: root.adding === cell.modelData.id
                width: parent.width - 6; height: 46; radius: 11; hover: Look.fillHover; base: chosen ? Look.fillHover : "transparent"
                Rectangle { anchors.fill: parent; radius: 11; color: "transparent"; border.width: one.chosen ? 1.5 : 1; border.color: one.chosen ? Look.accent : Look.line }
                onClicked: if (root.hands.length === 1) root.connect(root.hands[0].key, cell.modelData.id); else { root.adding = one.chosen ? "" : cell.modelData.id; if (root.adding) Qt.callLater(shelf.show) }
                ServiceMark { x: 13; anchors.verticalCenter: parent.verticalCenter; size: 20; service: cell.modelData.id; given: cell.modelData }
                Label { x: 43; width: parent.width - 52; height: parent.height; font.pixelSize: 12; text: cell.modelData.name }
              }
            }
          }
          Label { visible: !grid.fitting.length && !/^https:/.test(find.text.trim()); width: parent.width; height: 28; font.pixelSize: 12; color: Look.dim; text: root.t("none") }
          Row {
            visible: /^https:\/\/\S+\.\S+$/.test(find.text.trim()) && !grid.fitting.length; spacing: 8
            Label { height: 36; font.pixelSize: 12; color: Look.dim; text: root.t("which") }
            Repeater { model: root.hands; Pieces.Pick { required property var modelData; agent: modelData; text: root.called(modelData); on: false; onClicked: root.connect(modelData.key, find.text.trim()) } }
          }
          Flow {
            visible: root.adding !== ""; width: parent.width; spacing: 8
            Label { height: 36; font.pixelSize: 12; color: Look.dim; text: root.t("which") }
            Repeater { model: root.hands; Pieces.Pick { required property var modelData; agent: modelData; text: root.called(modelData); on: false; enabled: page.busy === ""; onClicked: root.connect(modelData.key, root.adding) } }
          }
        }
      }
    }
  }
  Pieces.Plain { visible: root.conf.on && !root.page.whole; width: parent.width; leftPadding: 4; topPadding: 2; wrapMode: Text.Wrap; elide: Text.ElideNone; text: root.t("links.note") }
}
