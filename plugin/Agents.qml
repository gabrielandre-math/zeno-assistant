import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."

// The coding agents Omarchy knows, one card for each account: how much is left, what it takes care of, and how to
// bring in another. Under them, what the system watches by itself. Everything here goes through Omarchy's own commands and its own terminal.
Column {
  id: page
  spacing: 6

  Words { id: words; directory: Qt.resolvedUrl("i18n") }
  function t(k) { return words.t("s.ag." + k) }
  readonly property var place: Qt.locale(words.formats.replace("-", "_"))
  readonly property string home: Quickshell.env("HOME")
  readonly property string kept: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"

  // ---- every agent: what Omarchy calls it, its mark, and how it signs in
  // A mark is one of the agents panel's drawings, or a letter of the Omarchy font where the panel has none.
  // The list is data, in agents.json, with how each one is called when it works alone.
  readonly property var book: { try { return JSON.parse(bookFile.text()) } catch (e) { return { agents: [], work: {} } } }
  FileView { id: bookFile; path: Qt.resolvedUrl("agents.json").toString().replace("file://", ""); blockLoading: true; printErrors: false }
  readonly property var known: book.agents
  readonly property var local: ({ id: "local", name: t("local"), art: "local", installed: true, state: "on" })
  function named(id) { return id === "local" ? local : all.find(function(a) { return a.id === id }) || null }

  property var facts: null
  property string raw: ""
  // "links": only the services the assistant is connected to, which have a page of their own.
  property string only: ""
  readonly property bool whole: only === ""
  signal wanted(string place)
  // What scrolls this page.
  property Reel wheel: null
  property string main: ""
  readonly property var all: known.map(function(k) {
    var f = facts || { have: [], art: {}, accounts: [], usage: [] }, a = Object.assign({ plan: "", limits: [], note: "", stale: 0 }, k)
    a.installed = f.have.indexOf(k.id) >= 0
    a.logo = f.art[k.id] || ""
    var u = f.usage.find(function(r) { return r.id === (k.login || k.art || k.id) }) || { status: "" }
    var lapsed = u.status === "Sign-in expired", waiting = u.status === "Waiting for auth"
    var own = f.accounts.find(function(p) { return p.provider === k.id })
    var signed = own ? own.accounts.filter(function(x) { return x.signedIn }) : []
    var on = own ? signed.length > 0 : a.installed && !lapsed && !waiting && (u.ready === true || u.signed === true)
    a.state = !a.installed ? "away" : on ? lapsed ? "lapsed" : "on" : lapsed ? "lapsed" : k.login ? "out" : "inside"
    if (on) {
      var used = signed.find(function(x) { return x.active }) || signed[0]
      a.again = used && !used.primary ? used.id : ":primary"
      a.plan = used ? used.plan : u.plan || ""
      if (a.plan === "Prepaid") a.plan = t("prepaid")
      a.limits = page.windows(used ? used.limits : u.limits)
      a.stale = u.stale && a.limits.length && Date.now() - u.seen > 1800000 ? u.seen : 0
      a.accounts = signed.map(function(x) {
        var plan = x.plan === "Prepaid" ? t("prepaid") : x.plan
        return Object.assign({}, a, { key: k.id + ":" + x.id, plan: plan, limits: page.windows(x.limits), stale: x.active ? a.stale : 0, again: x.primary ? ":primary" : x.id, inUse: x.active, title: x.label && x.label !== "Main" ? x.label : k.name, second: !x.primary })
      })
    }
    return a
  })
  readonly property var linked: all.filter(function(a) { return a.installed && (a.state === "on" || a.state === "lapsed") })
  readonly property var cards: linked.reduce(function(l, a) { return l.concat(a.accounts && a.accounts.length ? a.accounts : [Object.assign({ key: a.id, title: a.name, inUse: true, second: false }, a)]) }, [])
  readonly property var ready: linked.concat(all.filter(function(a) { return a.installed && linked.indexOf(a) < 0 }))
  readonly property var others: ready.slice(linked.length).concat(all.filter(function(a) { return !a.installed }))

  // ---- reading
  function look() { settle.restart() }
  Timer { id: settle; interval: 350; onTriggered: if (reading.running) restart(); else reading.running = true }
  Process {
    id: reading
    running: true
    // No address or name of anyone leaves this command.
    command: ["bash", "-c", `
      d=$1/omarchy/agents/usage; shift
      { for p; do ( a=\${p%%:*}; omarchy-default-agent --installed "$a" >/dev/null 2>&1 && echo "have $a"
          [ -n "\${p#*:}" ] && echo "art $a $(omarchy-agent-logo "\${p#*:}")" ) & done; wait; } |
      jq -Rn --arg main "$(omarchy-default-agent)" --argjson accounts "$(omarchy-agent-account-list --json 2>/dev/null || echo '[]')" \\
        --argjson usage "$(cat "$d"/*.json 2>/dev/null | jq -sc '[.[] | {id, ready, plan: .tierLabel, status: (.usageStatusText // ""), limits: (.limits // []), stale: .limitsStale, seen: (.limitsFetchedAt // 0), signed: ((.accountName // "") != "")}]')" '
        [inputs | split(" ")] as $l | {
          main: $main, usage: $usage,
          have: [$l[] | select(.[0] == "have") | .[1]],
          art: ([$l[] | select(.[0] == "art") | {(.[1]): .[2]}] | add // {}),
          accounts: [$accounts[] | {provider, accounts: [.accounts[] | {id, label, plan, primary, active, signedIn, limits}]}]
        }'`, "bash", page.kept].concat(page.known.map(function(k) { return k.id + ":" + (k.art || "") }))
    stdout: StdioCollector { onStreamFinished: { if (text === page.raw) return; try { var f = JSON.parse(text); page.raw = text; page.facts = f; page.main = f.main } catch (e) {} } }
  }
  // The numbers and the sign-ins live in this folder, which every update rewrites. The main agent is a file written in place, in a folder that says when it is born.
  FileView { path: page.kept + "/omarchy/agents/usage"; watchChanges: true; printErrors: false; preload: false; onFileChanged: page.look() }
  FileView { path: page.home + "/.config/omarchy/defaults"; watchChanges: true; printErrors: false; preload: false; onFileChanged: page.look() }
  FileView { path: page.home + "/.config/omarchy/defaults/agent"; watchChanges: true; printErrors: false; onFileChanged: { reload(); page.look() } }
  Follow { onChanged: page.look() }
  Component.onCompleted: Quickshell.execDetached(["omarchy-agent-usage-update", "--limits-only"])

  // ---- limits, in the words of the page. A window that has already renewed is empty again.
  function windows(list) {
    return (list || []).filter(function(l) { return Number(l.percent) >= 0 }).map(function(l) {
      var says = String(l.title || l.label || ""), low = says.toLowerCase(), hours = low.match(/(\d+)\s*-?\s*h(our)?s?\b/), at = new Date(String(l.resetsAt || "")).getTime()
      var kind = low.indexOf("month") >= 0 ? "month" : low.indexOf("week") >= 0 || low.indexOf("7-day") >= 0 ? "week" : ""
      var model = says.match(/^(.+) (Session|Weekly|Monthly)$/)
      var name = kind ? page.t(kind) : hours ? page.t("hours").replace("%1", hours[1]) : low.indexOf("session") >= 0 ? page.t("session") : says.replace(/\s*\(.*\)\s*/, "") || page.t("limit")
      var over = isFinite(at) && at <= Date.now()
      return { name: model ? page.t("model").replace("%1", model[1]).replace("%2", name.toLowerCase()) : name, used: over ? 0 : Math.min(1, Number(l.percent)), until: isFinite(at) && !over ? at : 0 }
    })
  }
  function moment(at) {
    var d = new Date(at), now = new Date(), hour = Qt.formatTime(d, "HH:mm"), days = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000)
    var day = days === 0 ? page.t("today") : days === 1 ? page.t("tomorrow") : days === -1 ? page.t("yesterday") : days > 1 && days < 7 ? d.toLocaleDateString(place, "dddd").replace("-feira", "") : d.toLocaleDateString(place, page.t("date"))
    return page.t("at").replace("%1", day).replace("%2", hour)
  }

  // ---- doing. The command runs in the terminal of Omarchy's menu, and says here when it is over.
  property string busy: ""
  readonly property string told: kept + "/zeno/agents"
  function terminal(id, command) {
    busy = id; before = terminals; patience.restart()
    Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", "{ " + command + "; }; code=$?; mkdir -p " + kept + "/zeno; date +%s%N > " + told + "; ( exit $code )"])
  }
  function over() { if (busy === "") return; busy = ""; page.look() }
  FileView { path: page.told; watchChanges: true; printErrors: false; onFileChanged: { reload(); page.over() } }
  readonly property int terminals: ToplevelManager.toplevels.values.filter(function(w) { return w.appId === "org.omarchy.terminal" }).length
  // Others of the same kind may be open already: ours is the one that came after.
  property int before: 0
  onTerminalsChanged: if (terminals > before) patience.stop(); else over()
  // A terminal that never came.
  Timer { id: patience; interval: 12000; onTriggered: page.over() }

  // A first sign-in also brings the program when it is missing. The one with accounts of their own renews the one in use.
  function join(a) {
    if (a.join) return terminal(a.id, a.join)
    terminal(a.id, "omarchy-agent-account-add " + (a.several && a.again ? "--reauth " + a.again + " " : "") + a.login)
  }
  function install(a) { terminal(a.id, a.install || "omarchy-install-ai-cli " + a.id) }
  function open(a) { Quickshell.execDetached(["omarchy-agent", "--agent", a.id, "--app-id=org.omarchy." + a.id]) }
  function lead(id) { if (id === main) return; main = id; Quickshell.execDetached(["omarchy-default-agent", "--select", id]) }

  // ---- what each account takes care of. The same rules live in the helper, which is who obeys them.
  readonly property var able: Object.keys(book.work)
  readonly property var alone: ["crashes", "update", "config", "services", "memory", "cpu", "disk", "heat", "boot"]
  readonly property var asked: ["ask", "screen", "text", "files"]
  readonly property var watched: ["memory", "cpu", "disk", "services", "heat", "config", "update", "boot"]
  function inUse(id) { var c = cards.find(function(c) { return c.id === id && c.inUse }); return c ? c.key : "" }
  function owner(duty) {
    var own = (Look.prefs.duties || {})[duty]
    if (own) return own
    if (Services.on) return "assistant"
    if (duty === "crashes") { var r = Look.prefs.repairAgent || "off"; return r === "off" ? "off" : inUse(r === "main" ? main : r) }
    return duty === "ask" ? inUse(main) : asked.indexOf(duty) >= 0 ? owner("ask") : "off"
  }
  function assign(duty, key) { var d = Object.assign({}, Look.prefs.duties); d[duty] = owner(duty) === key ? "off" : key; Look.choose("duties", d) }
  function called(key) { return (Look.prefs.onCall || []).indexOf(key) >= 0 }
  function callOnly(key, only) { Look.choose("onCall", (Look.prefs.onCall || []).filter(function(k) { return k !== key }).concat(only ? [key] : [])) }
  function watches(duty) { return (Look.prefs.watch || {})[duty] !== false }
  function watch(duty, yes) { var w = Object.assign({}, Look.prefs.watch); w[duty] = yes; Look.choose("watch", w) }
  // The account that looks into something, for the line under it.
  function whoFor(duty) { var k = owner(duty), c = cards.find(function(c) { return c.key === k }); return k === "assistant" ? { title: Services.conf.name || t("as.name"), name: "", plan: "" } : c && !called(k) ? c : null }
  // The notices come from the same service that opens programs again after a crash.
  property bool guarded: true
  FileView { path: page.home + "/.config/systemd/user/omarchy-crash-watch.service.d/zeno.conf"; printErrors: false; onLoaded: page.guarded = true; onLoadFailed: page.guarded = false }
  property var hushed: []
  FileView { path: page.kept + "/zeno/sentinel/muted.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { page.hushed = JSON.parse(text()) } catch (e) { page.hushed = [] } } }
  property var last: null
  FileView {
    path: page.kept + "/zeno/crashes.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var over = JSON.parse(text()).filter(function(c) { return c.fix && c.fix.state !== "queued" })
        page.last = over.sort(function(a, b) { return b.fix.at - a.fix.at })[0] || null
      } catch (e) {}
    }
  }

  component Board: Rectangle {
    default property alias body: inside.data
    width: parent ? parent.width : 0; height: inside.height + 28; radius: 12; color: Look.fill
    Column { id: inside; x: 16; y: 14; width: parent.width - 32; spacing: 12 }
  }

  // ---- the one the person talks to
  Assistant { visible: page.facts !== null; width: parent.width; page: page }

  // ---- signed in
  Pieces.Head { visible: page.whole; text: page.t("on") }
  Rectangle {
    visible: page.whole && page.facts !== null && !page.linked.length
    width: parent.width; height: 74; radius: 12; color: Look.fill
    Column {
      x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; spacing: 4
      Label { text: page.t("none"); font.weight: Font.DemiBold }
      Pieces.Plain { width: parent.width; text: page.t("none.note") }
    }
  }
  Repeater {
    model: page.whole ? page.cards.length : 0
    Rectangle {
      id: card
      required property int index
      readonly property var agent: page.cards[index] || page.known[0]
      readonly property string key: agent.key || ""
      readonly property bool waiting: page.busy === agent.id
      readonly property bool works: page.able.indexOf(agent.id) >= 0 && agent.state === "on"
      readonly property bool only: page.called(key)
      // It works for the assistant, which is who things are given to.
      readonly property bool hand: Services.on && Services.conf.hands.indexOf(key) >= 0
      width: page.width; height: body.height + 28; radius: 12; color: Look.fill
      Pieces.Logo { x: 16; y: 16; agent: card.agent }
      Pieces.Button {
        id: again
        anchors.right: parent.right; anchors.rightMargin: 12; y: 12
        visible: !!card.agent.login && !card.waiting; text: page.t("again")
        base: card.agent.state === "lapsed" ? Look.fillHover : "transparent"
        onClicked: page.join(card.agent)
      }
      Pieces.Plain { visible: card.waiting; anchors.right: parent.right; anchors.rightMargin: 16; y: 12; height: 34; font.pixelSize: 12; text: page.t("waiting") }
      Column {
        id: body
        x: 58; y: 14; width: parent.width - 58 - 16; spacing: 12
        Column {
          spacing: 2; width: parent.width - 150
          Row {
            spacing: 9
            Label { id: name; text: card.agent.title || card.agent.name; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { height: name.height; font.pixelSize: 12; color: Look.dim; text: card.agent.plan || "" }
          }
          Pieces.Plain {
            width: parent.width; color: card.agent.state === "lapsed" ? Look.warn : Look.dim
            text: {
              if (card.agent.state === "lapsed") return page.t("lapsed")
              var does = []
              if (page.main === card.agent.id && card.agent.inUse) does.push(page.t("does.main"))
              if (card.hand) does.push(page.t("does.hand").replace("%1", Services.conf.name || page.t("as.name")))
              if (card.agent.second) does.push(card.agent.name)
              if (!does.length) does.push(page.t("does.none"))
              return does.join(", ")
            }
          }
        }
        Column {
          visible: card.agent.limits.length > 0
          width: parent.width; spacing: 8
          Repeater {
            model: card.agent.limits.length
            Item {
              id: limit
              required property int index
              readonly property var says: card.agent.limits[index] || ({ name: "", used: 0, until: 0 })
              // In a narrow window the date goes under the bar.
              readonly property bool slim: width < 520
              readonly property int edge: slim ? 100 : 136
              width: parent.width; height: slim ? 32 : 16
              Label { width: limit.edge - 8; height: 16; font.pixelSize: 12; color: Look.dim; text: limit.says.name }
              Rectangle {
                id: track
                x: limit.edge; width: parent.width - x - (limit.slim ? 50 : 230); y: 5; height: 6; radius: 3; color: Look.fillHover
                Rectangle { visible: limit.says.used > 0; height: 6; radius: 3; width: Math.max(6, parent.width * grow.value); color: limit.says.used >= 0.9 ? Look.crit : limit.says.used >= 0.75 ? Look.warn : Look.accent }
                Spring { id: grow; target: limit.says.used; kind: Pace.unfold; rest: 0.002 }
              }
              Roll { x: track.x + track.width + 50 - implicitWidth; y: (16 - implicitHeight) / 2; size: 12; weight: Font.Normal; text: Math.round(limit.says.used * 100) + "%" }
              Pieces.Plain { x: limit.slim ? limit.edge : parent.width - width; y: limit.slim ? 16 : 0; width: limit.slim ? parent.width - x : 166; height: 16; horizontalAlignment: limit.slim ? Text.AlignLeft : Text.AlignRight; text: limit.says.until ? page.t("renews").replace("%1", page.moment(limit.says.until)) : "" }
            }
          }
          Pieces.Plain { visible: card.agent.stale > 0; text: page.t("stale").replace("%1", page.moment(card.agent.stale)) }
        }
        // What this account takes care of. Each thing belongs to one account: picking it here takes it from the other.
        Column {
          visible: card.works && !card.hand; width: parent.width; spacing: 10
          Rectangle { width: parent.width; height: 1; color: Look.line }
          Item {
            width: parent.width; height: 34
            Label { height: parent.height; text: page.t(card.only ? "called" : "alone") }
            Segments { id: way; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; options: [["alone", page.t("alone.short")], ["called", page.t("called.short")]]; value: card.only ? "called" : "alone"; onChosen: function(to) { page.callOnly(card.key, to === "called") } }
          }
          Pieces.Plain { visible: card.only; width: parent.width; wrapMode: Text.Wrap; text: page.t("called.note") }
          Grid { id: boxes; visible: !card.only; width: parent.width; columns: Math.max(2, Math.floor(width / 142)); columnSpacing: 4; rowSpacing: 2; Repeater { model: page.alone; Pieces.Tick { width: (boxes.width - (boxes.columns - 1) * 4) / boxes.columns; required property string modelData; text: page.t("duty." + modelData); on: page.owner(modelData) === card.key; onClicked: page.assign(modelData, card.key) } } }
          Pieces.Plain { text: page.t("asked") }
          Grid { id: calls; width: parent.width; columns: boxes.columns; columnSpacing: 4; rowSpacing: 2; Repeater { model: page.asked; Pieces.Tick { width: (calls.width - (calls.columns - 1) * 4) / calls.columns; required property string modelData; text: page.t("duty." + modelData); on: page.owner(modelData) === card.key; onClicked: page.assign(modelData, card.key) } } }
        }
      }
    }
  }

  Rectangle {
    visible: page.whole && page.linked.some(function(a) { return page.able.indexOf(a.id) >= 0 })
    width: parent.width; height: 60; radius: 12; color: Look.fill
    Column {
      x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - more.width - 44; spacing: 3
      Label { text: page.t("more") }
      Pieces.Plain { width: parent.width; text: page.t(page.busy.charAt(0) === "+" ? "waiting" : "more.note") }
    }
    Row {
      id: more
      anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
      Repeater { model: page.linked.filter(function(a) { return page.able.indexOf(a.id) >= 0 }); Pieces.Button { required property var modelData; enabled: page.busy === ""; opacity: enabled ? 1 : 0.5; text: modelData.name; onClicked: page.terminal("+" + modelData.id, page.home + "/.local/share/zeno/zeno-core team account " + modelData.id) } }
    }
  }

  Pieces.Plain { visible: page.whole && page.linked.some(function(a) { return page.able.indexOf(a.id) >= 0 }); width: parent.width; leftPadding: 4; topPadding: 2; wrapMode: Text.Wrap; text: page.t("sent") }

  // ---- what each one is for
  Pieces.Head { visible: page.whole && page.facts !== null; text: page.t("roles") }
  Board {
    visible: page.whole && page.facts !== null
    Column {
      width: parent.width; spacing: 3
      Label { text: page.t("main") }
      Pieces.Plain { width: parent.width; text: page.t("main.note") }
    }
    Flow {
      width: parent.width; spacing: 8; visible: page.ready.length > 0
      Pieces.Pick { visible: page.main === "local"; agent: page.local; on: true }
      Repeater { model: page.ready.length; Pieces.Pick { required property int index; agent: page.ready[index] || null; on: !!agent && page.main === agent.id; onClicked: page.lead(agent.id) } }
    }
    Pieces.Plain { visible: !page.ready.length; text: page.t("main.nobody") }
  }
  Pieces.Head { visible: page.whole && page.facts !== null; text: page.t("watch") }
  Board {
    visible: page.whole && page.facts !== null
    Pieces.Plain { width: parent.width; wrapMode: Text.Wrap; text: page.t(page.guarded ? "watch.note" : "watch.away") }
    Column {
      visible: page.guarded; width: parent.width
      Repeater {
        model: page.watched
        Item {
          id: guard
          required property string modelData
          required property int index
          readonly property var helper: page.whoFor(modelData)
          width: parent.width; height: 52
          Rectangle { visible: guard.index > 0; width: parent.width; height: 1; color: Look.line }
          Column {
            anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60; spacing: 2
            Label { text: page.t("duty." + guard.modelData) }
            Pieces.Plain { width: parent.width; text: page.t("watch." + guard.modelData) + (guard.helper && page.watches(guard.modelData) ? ", " + page.t("watch.by").replace("%1", guard.helper.title + (guard.helper.title === guard.helper.name && guard.helper.plan ? " " + guard.helper.plan : "")) : "") }
          }
          Pieces.Toggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; on: page.watches(guard.modelData); onClicked: page.watch(guard.modelData, !on) }
        }
      }
    }
    Flow {
      visible: page.hushed.length > 0; width: parent.width; spacing: 8
      Pieces.Plain { height: 30; text: page.t("hushed") }
      Repeater { model: page.hushed.length; Pieces.Button { required property int index; readonly property var one: page.hushed[index] || ({ name: "", duty: "", key: "" }); height: 30; text: page.t("listen").replace("%1", one.name); onClicked: Quickshell.execDetached([page.home + "/.local/share/zeno/zeno-core", "sentinel", "listen", one.duty, one.key]) } }
    }
    Rectangle { width: parent.width; height: 1; color: Look.line }
    Item {
      width: parent.width; height: Math.max(34, story.height)
      Column {
        id: story
        anchors.verticalCenter: parent.verticalCenter; width: parent.width - history.width - 16; spacing: 3
        Label { width: parent.width; text: page.last ? page.t(page.last.fix.state === "working" ? "last.now" : "last").replace("%1", page.last.title).replace("%2", page.moment(page.last.fix.at * 1000)) : page.t("last.none") }
        Pieces.Plain {
          visible: !!page.last; width: parent.width
          text: {
            if (!page.last) return ""
            var f = page.last.fix, how = words.t("t.cr.fix." + f.state)
            return f.state === "failed" || f.state === "working" || !f.cause ? how : how + ". " + f.cause
          }
        }
      }
      Pieces.Button { id: history; anchors.right: parent.right; anchors.rightMargin: -4; anchors.verticalCenter: parent.verticalCenter; text: page.t("history"); onClicked: Store.panelRequested("crashes", Screen.name) }
    }
  }

  // ---- the rest
  property bool unfolded: false
  readonly property bool wide: unfolded || (facts !== null && !linked.length)
  Press {
    visible: page.whole && page.facts !== null; width: parent.width; height: 40; radius: 12; hover: Look.fill
    onClicked: page.unfolded = !page.wide
    enabled: page.linked.length > 0
    Label { x: 4; height: parent.height; font.pixelSize: 12; color: Look.dim; text: page.t("others").replace("%1", page.others.length) }
    Glyph { visible: page.linked.length > 0; anchors.right: parent.right; anchors.rightMargin: 14; height: parent.height; text: "󰅀"; font.pixelSize: 16; color: Look.dim; rotation: fold.value; Spring { id: fold; target: page.wide ? 180 : 0; kind: Pace.move; rest: 0.5 } }
  }
  Rectangle {
    id: rest
    visible: height > 1
    width: parent.width; radius: 12; color: Look.fill; clip: true
    height: opening.value * shelf.height
    Spring { id: opening; target: page.whole && page.facts !== null && page.wide ? 1 : 0; kind: Pace.unfold; rest: 0.002 }
    Column {
      id: shelf
      width: parent.width
      Repeater {
        model: page.others.length
        Item {
          id: spare
          required property int index
          readonly property var agent: page.others[index] || page.known[0]
          readonly property bool waiting: page.busy === agent.id
          width: shelf.width; height: 56
          Rectangle { visible: spare.index > 0; x: 58; width: parent.width - x; height: 1; color: Look.line }
          Pieces.Logo { x: 17; width: 24; height: 24; anchors.verticalCenter: parent.verticalCenter; agent: spare.agent; opacity: spare.agent.installed ? 1 : 0.62 }
          Column {
            x: 58; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 58 - 150; spacing: 2
            Label { text: spare.agent.name }
            Pieces.Plain { width: parent.width; text: spare.waiting ? page.t("waiting") : page.t("is." + spare.agent.state + (spare.agent.state === "away" && spare.agent.login ? ".login" : "")) }
          }
          Pieces.Button {
            visible: !spare.waiting
            anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
            readonly property string does: spare.agent.login ? "connect" : spare.agent.installed ? "open" : "install"
            text: page.t(does)
            onClicked: does === "connect" ? page.join(spare.agent) : does === "open" ? page.open(spare.agent) : page.install(spare.agent)
          }
        }
      }
    }
  }
}
