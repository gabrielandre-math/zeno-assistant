pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What the assistant can be connected to, and what its accounts are connected to now.
QtObject {
  id: services
  readonly property string state: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/zeno/assistant/"
  property var shelf: ({ links: [] })
  property var links: []
  property var notes: []
  readonly property FileView shelfFile: FileView { path: Qt.resolvedUrl("services.json").toString().replace("file://", ""); blockLoading: true; printErrors: false; onLoaded: { try { services.shelf = JSON.parse(text()) } catch (e) {} } }
  readonly property FileView linksFile: FileView { path: services.state + "links.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { services.links = JSON.parse(text()) } catch (e) {} } }
  readonly property FileView notesFile: FileView { path: services.state + "notes.md"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: services.notes = text().split("\n").filter(function(n) { return n.trim() !== "" }) }
  function of(id) {
    var known = shelf.links.find(function(s) { return s.id === id }); if (known) return known
    var l = links.find(function(l) { return l.id === id })
    // A connector that is a program of this computer brings its own mark.
    return l ? { id: id, name: l.name, draw: l.draw || "", logo: l.key === "local" && l.logo ? "file://" + l.at + "/" + l.logo : "", night: l.key === "local" && l.night ? "file://" + l.at + "/" + l.night : "" } : { id: id, name: id }
  }
  // What happens by itself because the person asked for it.
  property var routines: []
  readonly property FileView routinesFile: FileView { path: services.state + "routines.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { services.routines = JSON.parse(text()) || [] } catch (e) {} } }

  // ---- how the person set it up. The helper reads the same words.
  readonly property var conf: Object.assign({ on: false, name: "", hands: [], spend: "even", access: "ask", brief: -1, every: 0, links: {} }, Look.prefs.assistant)
  readonly property bool on: conf.on === true && conf.hands.length > 0
  function set(key, value) { var c = Object.assign({}, conf); c[key] = value; Look.choose("assistant", c) }
  readonly property string name: conf.name.trim() || Store.t("as.name")

  // ---- what was said, the newest first, wherever it is shown
  readonly property string kept: state.replace(/assistant\/$/, "")
  property var list: []
  property real since: 0
  // Until when the person has seen what came by itself.
  property real seen: 0
  property var dealt: []
  readonly property FileView listFile: FileView { path: services.kept + "team/list.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { services.list = JSON.parse(text()) } catch (e) {} } }
  readonly property FileView sinceFile: FileView { path: services.state + "since.txt"; watchChanges: true; printErrors: false; atomicWrites: true; onFileChanged: reload(); onLoaded: services.since = Number(text()) || 0 }
  readonly property FileView seenFile: FileView { path: services.state + "seen.txt"; watchChanges: true; printErrors: false; atomicWrites: true; onFileChanged: reload(); onLoaded: services.seen = Number(text()) || 0 }
  readonly property FileView dealtFile: FileView { path: services.state + "dealt.json"; watchChanges: true; printErrors: false; atomicWrites: true; onFileChanged: reload(); onLoaded: { try { services.dealt = JSON.parse(text()) } catch (e) {} } }
  readonly property FileView heardFile: FileView { path: services.state + "heard.txt"; printErrors: false; atomicWrites: true }
  // A file that did not exist when this began is not watched, so what was never read is asked for again.
  readonly property Timer early: Timer { interval: 4000; repeat: true; running: services.on && !(services.listFile.loaded && services.dealtFile.loaded && services.seenFile.loaded && services.linksFile.loaded); property int tries: 0; onTriggered: { [services.listFile, services.dealtFile, services.seenFile, services.linksFile].forEach(function(f) { if (!f.loaded) f.reload() }); if (++tries > 20) interval = 60000 } }
  function heard(id) { heardFile.setText(id) }
  function look() { seen = Math.floor(Date.now() / 1000); seenFile.setText(String(seen)) }
  function anew() { since = Math.floor(Date.now() / 1000); sinceFile.setText(String(since)) }

  function going(j) { return j.state === "working" || j.state === "queued" || j.state === "held" }
  readonly property var said: list.filter(function(j) { return j.voice || j.kind === "text" || j.kind === "screen" })
  readonly property int busy: list.filter(function(j) { return j.voice && j.state === "working" }).length
  readonly property int waiting: said.reduce(function(n, j) { return n + (j.acts || []).filter(function(a) { return !a.state }).length }, 0)
  readonly property int fresh: said.filter(function(j) { return j.auto && !services.going(j) && j.cause && j.at > services.seen }).length

  // ---- how the computer has been, from its record; asked for by whoever shows it, at most each nine minutes
  property var past: ({ score: -1, found: null, heat: [], apps: [], read: 0 })
  function recall(soon) { if (Date.now() - past.read > (soon ? 60000 : 540000) && !recalling.running) recalling.running = true }
  readonly property Process recalling: Process {
    command: [Quickshell.env("HOME") + "/.local/share/zeno/zeno-core", "sentinel", "history"]
    stdout: StdioCollector { onStreamFinished: { try { var d = JSON.parse(text); services.past = { score: d.score, found: d.found[0] || null, heat: d.day.map(function(o) { return o.heat ? o.heat[0] : 0 }).filter(Boolean), apps: d.apps || [], read: Date.now() } } catch (e) {} } }
  }

  // ---- the things it brought in the last day and nobody has dealt with
  function keyOf(i) { return ((i.title || "") + " " + (i.url || "")).trim() }
  function deal(i, yes) {
    var k = keyOf(i), d = dealt.filter(function(o) { return o !== k })
    dealt = (yes ? [k] : []).concat(d).slice(0, 200)
    dealtFile.setText(JSON.stringify(dealt))
  }
  readonly property var matters: {
    var met = {}, out = [], from = Store.now.getTime() / 1000 - 86400
    said.forEach(function(j) {
      if ((j.kind !== "brief" && j.kind !== "news") || !(j.at > from)) return
      ;(j.items || []).forEach(function(i) { var k = services.keyOf(i); if (met[k] || services.dealt.indexOf(k) >= 0) return; met[k] = true; out.push(i) })
    })
    return out.filter(function(i) { return i.urgent }).concat(out.filter(function(i) { return !i.urgent })).slice(0, 12)
  }
  // What it is at, in a word or two, for where there is little room.
  readonly property string task: {
    var j = list.find(function(x) { return x.voice && going(x) && !(x.auto && x.state === "queued") })
    if (!j) return ""
    var parts = (j.parts || []).filter(function(p) { return p.step !== "done" && p.step !== "failed" && p.what })
    return parts.length ? parts.map(function(p) { return p.what }).join(", ") : Store.t("as." + (j.state === "working" ? "step." + (j.step || "read") : j.state))
  }
  // The one that was touched outside: the conversation opens on it.
  property var chosen: null
  property bool talking: false
  // What was being written when the conversation closed.
  property string draft: ""
  // When the conversation was last put away: what came after it was not read there.
  property real left: Math.floor(Date.now() / 1000)
  readonly property var last: said.find(function(j) { return j.voice && !j.auto && j.kind !== "brief" && j.kind !== "news" && j.began > services.since }) || null
  // What it would say out loud now: { kind, text }. The sentence of the day holds until something in it was dealt with.
  readonly property var speech: {
    if (task && !talking) return { kind: "busy", text: task }
    var asks = said.reduce(function(l, j) { return l.concat((j.acts || []).filter(function(a) { return !a.state })) }, [])
    if (asks.length) return { kind: "asks", text: asks.length === 1 ? Store.t("as.say.asks.one").replace("%1", asks[0].what || "") : Store.t("as.waits").replace("%1", asks.length) }
    if (last && !going(last) && last.at > left && last.cause && !talking) return { kind: "answer", text: last.cause }
    var n = matters.length, from = Store.now.getTime() / 1000 - 57600
    var told = said.find(function(j) { return (j.kind === "brief" || j.kind === "news") && !services.going(j) && j.cause && j.at > from })
    if (told && (told.items || []).every(function(i) { return services.dealt.indexOf(services.keyOf(i)) < 0 })) return { kind: "told", text: told.cause, at: told.at }
    return { kind: "left", text: Store.t(n === 0 ? "as.say.clear" : n === 1 ? "as.say.left.one" : "as.say.left").replace("%1", n) }
  }
  // The order alone does not say what it is about.
  function about(i) { return i.ask + " (" + [i.title, i.url].filter(Boolean).join(", ") + ")" }

  // ---- asking for something
  property bool wrong: false
  property var turn: []
  signal sent()
  readonly property Process doing: Process {
    onExited: function(code) {
      services.wrong = code !== 0
      if (code === 0 && command[2] === "ask") services.sent()
      if (services.turn.length) { command = services.turn[0]; services.turn = services.turn.slice(1); running = true }
    }
  }
  function run(args) {
    var c = [Quickshell.env("HOME") + "/.local/share/zeno/zeno-core", "team"].concat(args)
    wrong = false
    if (doing.running) { turn = turn.concat([c]); return }
    doing.command = c; doing.running = true
  }
  // The connector opens its own window, where the person signs in.
  function enter(id) { Quickshell.execDetached([Quickshell.env("HOME") + "/.local/share/zeno/zeno-core", "team", "assistant", "connect", "local", id]) }
  function send(text, words, picture, files) {
    text = text.trim()
    if (!text && !picture) return
    var a = ["ask", "--kind", picture ? "screen" : words ? "text" : "ask", "--to", "assistant"]
    if (words) a.push("--text", kept + "team/selection.txt")
    if (picture) a.push("--picture", picture)
    if (files) a.push("--files", kept + "team/files.txt")
    run(a.concat(["--", text]))
  }

  // ---- talking instead of writing, through the dictation of the system
  property bool dictates: false
  property bool hearing: false
  function dictate() { if (!hearing) Store.sound("assistant-listens"); Quickshell.execDetached(["voxtype", "record", "toggle"]); listening.restart() }
  readonly property Process dictation: Process { running: true; command: ["bash", "-c", "command -v voxtype >/dev/null && systemctl --user -q is-active voxtype"]; onExited: function(code) { services.dictates = code === 0 } }
  readonly property Process state_: Process { id: ear; command: ["voxtype", "status"]; stdout: StdioCollector { onStreamFinished: services.hearing = /record/i.test(text) } }
  readonly property Timer listening: Timer { interval: 500; repeat: true; onTriggered: { if (!ear.running) ear.running = true; if (!services.talking && !services.hearing) stop() } }

  // Only addresses that can be read in full become links: nothing hides behind another name.
  function linked(s) {
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/https:\/\/[^\s"'<>()]+[^\s"'<>().,;:]/g, function(u) { return "<a href=\"" + u + "\">" + u + "</a>" }).replace(/\n/g, "<br>")
  }
  function when(at) { var d = new Date(at * 1000), now = new Date(); return (d.toDateString() === now.toDateString() ? "" : Qt.formatDate(d, Look.shortDay) + ", ") + Qt.formatTime(d, "HH:mm") }
}
