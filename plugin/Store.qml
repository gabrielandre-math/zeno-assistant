pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

// What every piece shares: the words, the clock, where the bar is, and who asked for which panel on which screen.
Scope {
  id: store
  readonly property string home: Quickshell.env("HOME")
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/omarchy"

  Words { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(key) { return strings.t(key) }
  readonly property var locale: Qt.locale(strings.formats)
  readonly property date now: clock.date
  SystemClock { id: clock; precision: SystemClock.Minutes }
  function run(command) { Quickshell.execDetached(["bash", "-lc", command]) }

  // The installer writes its version here when all is in place. Before that the bar shows a button that opens it.
  property bool ready: false
  FileView { id: installed; path: store.home + "/.local/state/bosun/install/version"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: store.ready = text().trim() !== ""; onLoadFailed: store.ready = false }

  // ---- where the bar is, told by the widget in it
  property string edge: "top"
  property real band: 26
  property int standing: 0
  // The card of the desktop goes on one screen alone.
  readonly property string homeScreen: Quickshell.screens.length ? Quickshell.screens[0].name : ""

  // ---- panels: "assistant", "settings", "health" or "crashes", on the screen the person is at
  signal panelRequested(string panel, string screen)
  // The assistant has something to say.
  signal told(string id, string screen)
  signal switching(string what, string screen)
  // A window has just opened in sight on that screen.
  signal windowCame(string screen)
  readonly property string here: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : homeScreen
  function open(panel) { if (panel === "assistant") sit(marks[here]); panelRequested(panel === "assistant" && !Services.on ? "settings" : panel, here) }
  IpcHandler {
    target: "bosun"
    function open(panel: string): void { store.open(panel) }
    function health(): string { return store.standing > 0 ? "ok" : "" }
    function wake(): void { installed.reload() }
  }
  Connections {
    target: Hyprland
    function onRawEvent(e) {
      if (e.name === "openwindow") { var on = Hyprland.monitors.values.find(function(m) { return m.activeWorkspace && m.activeWorkspace.name === e.data.split(",")[1] }); if (on) store.windowCame(on.name) }
      if (e.name !== "custom" || e.data.indexOf("bosun:") !== 0) return
      var p = e.data.split(":")
      if (p[1] === "panel") store.open(p[2])
      else if (p[1] === "notice") store.told(p[2], store.here)
    }
  }

  // ---- the conversation grows out of what was touched: where that is on its screen, or nothing for the middle
  property rect seat: Qt.rect(0, 0, 0, 0)
  property Item seated: null
  property bool returning: false
  // Its mark in the bar of each screen.
  property var marks: ({})
  property var pourers: ({})
  function corner(w) {
    if (w.origin) return w.origin
    var a = w.anchors, s = w.screen
    return Qt.point(!a || a.left ? 0 : s.width - w.width, !a || a.top ? 0 : s.height - w.height)
  }
  function rectOf(item) {
    var w = item && item.visible && item.width > 1 ? item.QsWindow.window : null
    if (!w || !w.screen) return Qt.rect(0, 0, 0, 0)
    var p = item.mapToItem(null, 0, 0), o = corner(w)
    return Qt.rect(o.x + p.x, o.y + p.y, item.width, item.height)
  }
  function markOn(name) { var r = rectOf(marks[name]); return r.width ? { x: r.x + r.width / 2, y: r.y + r.height / 2, side: edge === "left" || edge === "right" } : null }
  function sit(item) { seat = rectOf(item); seated = seat.width > 0 ? item : null }
  // What it came out of may be gone by the time it closes: then it goes back into its mark.
  function settleSeat(screen) { if (!seated || !(seated.visible && seated.QsWindow.window && seated.QsWindow.window.visible)) sit(marks[screen]) }
  function talk(item) {
    var w = item ? item.QsWindow.window : null
    if (!w || !w.screen) { open("assistant"); return }
    sit(item); panelRequested(Services.on ? "assistant" : "settings", w.screen.name)
  }

  // ---- the numbers of the card. Read only while it is there.
  property real cpuTemp: 0
  property real memTotal: 1
  property real memUsed: 0
  property int watchers: 0
  readonly property var nextEvent: null
  FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true; blockAllReads: true; printErrors: false }
  FileView { id: tempFile; blockLoading: true; blockAllReads: true; printErrors: false }
  Process {
    running: true
    command: ["bash", "-c", "for h in /sys/class/hwmon/hwmon*; do case $(<$h/name) in coretemp|k10temp|zenpower) echo $h/temp1_input; break;; esac; done"]
    stdout: StdioCollector { onStreamFinished: { tempFile.path = text.trim(); store.measure() } }
  }
  Timer {
    interval: 10000; repeat: true; triggeredOnStart: true; running: store.watchers > 0
    onTriggered: store.measure()
  }
  function measure() {
    memFile.reload()
    var mem = String(memFile.text()), all = /MemTotal:\s+(\d+)/.exec(mem), free = /MemAvailable:\s+(\d+)/.exec(mem)
    if (all && free) { store.memTotal = Number(all[1]); store.memUsed = store.memTotal - Number(free[1]) }
    if (tempFile.path != "") { tempFile.reload(); store.cpuTemp = Number(tempFile.text()) / 1000 || 0 }
  }

  // ---- whether the person asked for silence
  property bool dnd: false
  FileView { path: store.stateDir + "/notifications/quiet.json"; watchChanges: true; printErrors: false; onFileChanged: reload(); onLoaded: { try { store.dnd = JSON.parse(text()).dnd === true } catch (e) { store.dnd = false } } }
}
